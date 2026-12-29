-- ============================================================================
-- 主题 05：Design for Availability（为可用性而设计）
-- 文档要点：可靠性 (Reliability)、可恢复性 (Recoverability)、
--           及时错误检测 (Timely error detection)、连续运行 (Continuous operation)
-- 场景：下单事务防超卖 + 误删/误改秒级恢复 + 计划内切换不中断业务
-- ============================================================================
SET SERVEROUTPUT ON
SET LINESIZE 160

PROMPT === A. 可靠性：事务设计（ FOR UPDATE 锁 + SAVEPOINT + 精确异常回滚）===
CREATE OR REPLACE PROCEDURE demo_create_order (
  p_cust_id  IN NUMBER,
  p_prod_id  IN NUMBER,
  p_qty      IN NUMBER,
  p_order_id OUT NUMBER
) AS
  v_avail NUMBER;
  v_price NUMBER;
  v_amt   NUMBER;
BEGIN
  -- 行级锁串行化同一 SKU 的库存扣减，避免并发超卖
  SELECT qty_available INTO v_avail
  FROM   demo_inventory WHERE prod_id = p_prod_id FOR UPDATE;

  IF v_avail < p_qty THEN
    RAISE_APPLICATION_ERROR(-20051, 'Insufficient stock for prod_id=' || p_prod_id);
  END IF;

  SELECT list_price INTO v_price FROM demo_products WHERE prod_id = p_prod_id;
  v_amt := ROUND(v_price * p_qty, 2);

  SAVEPOINT before_order;
  p_order_id := demo_order_seq.NEXTVAL;

  INSERT INTO demo_orders (order_id, cust_id, order_date, status, channel, amount, region)
  SELECT p_order_id, p_cust_id, SYSDATE, 'NEW', 'WEB', v_amt, region
  FROM   demo_customers WHERE cust_id = p_cust_id;

  INSERT INTO demo_order_items (order_id, prod_id, qty, unit_price)
  VALUES (p_order_id, p_prod_id, p_qty, v_price);

  UPDATE demo_inventory SET qty_available = qty_available - p_qty
  WHERE  prod_id = p_prod_id;

EXCEPTION
  WHEN OTHERS THEN
    IF p_order_id IS NOT NULL THEN
      ROLLBACK TO SAVEPOINT before_order;   -- 只回滚本次业务，不破坏调用方先前工作
    END IF;
    RAISE;
END;
/
SHOW ERRORS

DECLARE
  v_id NUMBER;
BEGIN
  demo_create_order(1, 1, 2, v_id);
  DBMS_OUTPUT.PUT_LINE('成功下单 order_id = ' || v_id);
  BEGIN
    demo_create_order(1, 1, 999999, v_id);   -- 库存不足：抛异常并回滚
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('预期失败：' || SQLERRM);
  END;
END;
/
SELECT qty_available FROM demo_inventory WHERE prod_id = 1;
COMMIT;

PROMPT === B. 可恢复性：Flashback Query 检测误操作 + Flashback Table 一键恢复 ===
ALTER TABLE demo_orders ENABLE ROW MOVEMENT;

-- 需要 EXECUTE ON DBMS_FLASHBACK；无权限时请 DBA 提供 V$DATABASE.CURRENT_SCN
SET SERVEROUTPUT ON
DECLARE
  v_scn        NUMBER;
  v_before_cnt NUMBER;
  v_after_cnt  NUMBER;
  v_asof_cnt   NUMBER;
  v_versions   NUMBER;
  v_after_restore NUMBER;
BEGIN
  v_scn := DBMS_FLASHBACK.GET_SYSTEM_CHANGE_NUMBER;   -- 事故前 SCN
  SELECT COUNT(*) INTO v_before_cnt FROM demo_orders WHERE status = 'PAID';

  -- 模拟误操作：把昨天的已支付订单全部改成 CANCELLED 并提交
  UPDATE demo_orders SET status = 'CANCELLED'
   WHERE status = 'PAID' AND order_date >= TRUNC(SYSDATE) - 1;
  COMMIT;

  SELECT COUNT(*) INTO v_after_cnt FROM demo_orders WHERE status = 'PAID';
  DBMS_OUTPUT.PUT_LINE('PAID 订单数：事故前=' || v_before_cnt || '，误操作后=' || v_after_cnt);

  -- ① 及时错误检测：AS OF SCN 对照事故前数据，量化影响范围
  SELECT COUNT(*) INTO v_asof_cnt FROM demo_orders AS OF SCN v_scn WHERE status = 'PAID';
  DBMS_OUTPUT.PUT_LINE('AS OF SCN ' || v_scn || ' 看到 PAID 订单数=' || v_asof_cnt);

  -- ② VERSIONS BETWEEN SCN：查看单行在事故区间内的所有版本
  SELECT COUNT(*) INTO v_versions
  FROM   demo_orders VERSIONS BETWEEN SCN v_scn AND MAXVALUE
  WHERE  order_id = 1;
  DBMS_OUTPUT.PUT_LINE('order_id=1 在事故区间的版本数=' || v_versions);

  -- ③ 秒级恢复整表（DDL 在 PL/SQL 中需 EXECUTE IMMEDIATE）
  EXECUTE IMMEDIATE 'FLASHBACK TABLE demo_orders TO SCN ' || v_scn;
  SELECT COUNT(*) INTO v_after_restore FROM demo_orders WHERE status = 'PAID';
  DBMS_OUTPUT.PUT_LINE('FLASHBACK TABLE 完成，PAID 订单数恢复为=' || v_after_restore);
END;
/
-- 注意：FLASHBACK TABLE 不能跨越 DDL；依赖 UNDO_RETENTION，生产需结合 Flashback Data Archive。

PROMPT === C. 长期历史保留（Flashback Data Archive / Total Recall，DBA 级）===
-- CREATE FLASHBACK ARCHIVE demo_fba TABLESPACE users RETENTION 5 YEAR;
-- GRANT FLASHBACK ARCHIVE ON demo_fba TO demo26;
-- ALTER TABLE demo_orders FLASHBACK ARCHIVE demo_fba;
-- SELECT * FROM demo_orders AS OF TIMESTAMP SYSTIMESTAMP - INTERVAL '3' YEAR;
-- SELECT table_name, archive_name FROM user_flashback_archived_tables;
-- 与主题 09 的 Temporal Validity（业务有效时间）互补：FBA 管「数据库事务时间」。

PROMPT === D. 连续运行：Application Continuity / Transaction Guard（DBA + 客户端）===
-- 版本差异（本段为注释形式的 DBA 配置示例，不影响脚本执行）：
--   * Oracle 19c  ：FAILOVER_TYPE='TRANSACTION' + SESSION_STATE_CONSISTENCY='DYNAMIC'
--                   （19c 不支持 FAILOVER_TYPE='AUTO' / SESSION_STATE_CONSISTENCY='AUTO'）
--   * Oracle 26ai ：推荐 FAILOVER_TYPE='AUTO' + SESSION_STATE_CONSISTENCY='AUTO'
--                   或 TRANSACTION + DYNAMIC；STATIC 在 26ai 已不再支持
--
-- 【19c 写法】
-- BEGIN
--   DBMS_SERVICE.CREATE_SERVICE(
--     service_name              => 'DEMO_AC_SVC',
--     network_name              => 'DEMO_AC_SVC',
--     failover_method           => 'BASIC',
--     failover_type             => 'TRANSACTION',
--     session_state_consistency => 'DYNAMIC',
--     commit_outcome            => TRUE,
--     failover_retries          => 30,
--     failover_delay            => 10,
--     replay_initiation_timeout => 900
--   );
--   DBMS_SERVICE.START_SERVICE('DEMO_AC_SVC');
-- END;
-- /
--
-- 【26ai 写法（将上面 failover_type / session_state_consistency 两行替换为）】
--     failover_type             => 'AUTO',
--     session_state_consistency => 'AUTO',
--
-- 客户端（19c/26ai JDBC 驱动连接启用 AC 的服务）：
--   jdbc:oracle:thin:@//scan-host:1521/DEMO_AC_SVC
-- 效果：RAC 节点重启 / 计划内滚动升级时，在途事务被透明重放，
--       用户只感觉到「一次稍慢的响应」，而不是 ORA-03113 中断。
-- 生产还需：FAN/ONS、UCP 连接池、事务边界(request boundaries)与无状态设计。

PROMPT === E. 及时错误检测：应用级健康巡检（当前 schema 可直接运行）===
CREATE OR REPLACE PROCEDURE demo_healthcheck AS
  v_invalid  NUMBER;
  v_disabled NUMBER;
  v_unusable NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_invalid  FROM user_objects     WHERE status = 'INVALID';
  SELECT COUNT(*) INTO v_disabled FROM user_constraints WHERE status = 'DISABLED';
  SELECT COUNT(*) INTO v_unusable FROM user_indexes     WHERE status = 'UNUSABLE';

  INSERT INTO demo_health_log(check_name, severity, finding)
  VALUES ('INVALID_OBJECTS', CASE WHEN v_invalid = 0 THEN 'OK' ELSE 'CRITICAL' END,
          'invalid objects = ' || v_invalid);
  INSERT INTO demo_health_log(check_name, severity, finding)
  VALUES ('DISABLED_CONSTRAINTS', CASE WHEN v_disabled = 0 THEN 'OK' ELSE 'WARN' END,
          'disabled constraints = ' || v_disabled);
  INSERT INTO demo_health_log(check_name, severity, finding)
  VALUES ('UNUSABLE_INDEXES', CASE WHEN v_unusable = 0 THEN 'OK' ELSE 'WARN' END,
          'unusable indexes = ' || v_unusable);
  COMMIT;
END;
/
SHOW ERRORS

EXEC demo_healthcheck;
SELECT check_name, severity, finding FROM demo_health_log ORDER BY log_id;

-- 数据库级主动健康检查（DBA：EXECUTE ON DBMS_HM）
-- EXEC DBMS_HM.RUN_CHECK('Data Block Integrity Check', 'DEMO_HM_RUN', timeout => 60);
-- SET LONG 100000
-- SELECT DBMS_HM.GET_RUN_REPORT('DEMO_HM_RUN') FROM dual;

PROMPT === 高可用设计清单 ===
PROMPT 1. 事务用行锁+保存点保证一致性，失败只回滚最小粒度；
PROMPT 2. Flashback Query 快速定位误操作，Flashback Table 秒级恢复，FBA 满足长期合规；
PROMPT 3. 巡检任务主动发现无效对象/禁用约束/不可用索引；
PROMPT 4. 用 AC/TAC + Transaction Guard 掩盖计划内与计划外中断；
PROMPT 5. 关键业务配合 RAC / Data Guard 做站点级容灾（RPO/RTO 写进设计目标）。
