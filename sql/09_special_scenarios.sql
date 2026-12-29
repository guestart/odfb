-- ============================================================================
-- 主题 09：Features for Special Scenarios（特殊场景特性）
-- 文档四大特性：SQL Analytic Functions / Materialized Views / Partitioning /
--               Temporal Validity Support
-- 场景：超大规模销售数据下的「最新状态、预汇总、分区生命周期、有效时间」
-- ============================================================================
SET SERVEROUTPUT ON
SET TIMING ON
SET LINESIZE 180

PROMPT === A. SQL 解析函数：文档原例「每个商品的最新价格」===
-- 反例：相关子查询逐行求 MAX(upd_time)，n 行可能执行 n 次子查询
-- 真实执行 + 从内存游标读取真实计划（A-Rows / Starts / Buffers）
SELECT /*+ GATHER_PLAN_STATISTICS */ t1.prod_id, t1.price, t1.upd_time
FROM   demo_price_history t1
WHERE  t1.upd_time = (SELECT MAX(t2.upd_time)
                      FROM demo_price_history t2
                      WHERE t2.prod_id = t1.prod_id);
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- 关注子查询步骤的 Starts（接近 300 次）

BEGIN
  demo_bench_count('BAD  : 相关子查询 MAX(upd_time)',
    'SELECT COUNT(*) FROM demo_price_history t1 WHERE t1.upd_time = (SELECT MAX(t2.upd_time) FROM demo_price_history t2 WHERE t2.prod_id = t1.prod_id)', 10);
END;
/

-- 正例：单次扫描 + 窗口聚合 MAX() OVER (PARTITION BY ...)
SELECT /*+ GATHER_PLAN_STATISTICS */ prod_id, price, upd_time FROM (
  SELECT t.*, MAX(upd_time) OVER (PARTITION BY prod_id) AS max_time
  FROM   demo_price_history t
) WHERE upd_time = max_time;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- 关注 DEMO_PRICE_HISTORY 扫描 Starts=1

BEGIN
  demo_bench_count('GOOD : MAX() OVER (PARTITION BY)',
    'SELECT COUNT(*) FROM (SELECT t.*, MAX(upd_time) OVER (PARTITION BY prod_id) m FROM demo_price_history t) WHERE upd_time = m', 10);
END;
/

-- 更多解析函数：ROW_NUMBER 取最新、LAG 算环比、RANK/NTILE 做分层
SELECT prod_id, price, prev_price,
       ROUND(price - prev_price, 2) AS price_delta,
       price_rank, quartile
FROM (
  SELECT prod_id, price,
         LAG(price) OVER (PARTITION BY prod_id ORDER BY upd_time) AS prev_price,
         RANK() OVER (ORDER BY price DESC) AS price_rank,
         NTILE(4) OVER (ORDER BY price) AS quartile,
         ROW_NUMBER() OVER (PARTITION BY prod_id ORDER BY upd_time DESC) AS rn
  FROM   demo_price_history
) WHERE rn = 1 AND prod_id <= 5
ORDER BY prod_id;

PROMPT === B. 物化视图 + 查询重写：透明的「数据仓库索引」===

PROMPT -- 基线：未建 MV 时直接对 20 万行明细聚合
BEGIN
  demo_bench_count('BEFORE MV : 明细表 GROUP BY',
    'SELECT COUNT(*) FROM (SELECT TRUNC(sale_date,''MM'') m, region, channel, COUNT(*) c, SUM(qty) q, SUM(amount) a FROM demo_sales GROUP BY TRUNC(sale_date,''MM''), region, channel)', 5);
END;
/

-- FAST REFRESH 需要基表 MV 日志：记录 ROWID、SEQUENCE 及所有被引用列
CREATE MATERIALIZED VIEW LOG ON demo_sales
  WITH ROWID, SEQUENCE (sale_date, prod_id, channel, qty, amount, region)
  INCLUDING NEW VALUES;

CREATE MATERIALIZED VIEW demo_sales_mv
BUILD IMMEDIATE
REFRESH FAST ON DEMAND
ENABLE QUERY REWRITE
AS
SELECT TRUNC(sale_date, 'MM') AS month_start,
       region, channel,
       COUNT(*)     AS cnt,
       SUM(qty)     AS sum_qty,
       SUM(amount)  AS sum_amount
FROM   demo_sales
GROUP  BY TRUNC(sale_date, 'MM'), region, channel;

BEGIN
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_SALES_MV');
END;
/
ALTER SESSION SET query_rewrite_enabled = TRUE;

-- 用户仍查询原始明细表 demo_sales，优化器真实执行时透明重写到 demo_sales_mv
SELECT /*+ GATHER_PLAN_STATISTICS */
       TRUNC(sale_date, 'MM') AS month_start, region, channel,
       COUNT(*), SUM(qty), SUM(amount)
FROM   demo_sales
GROUP  BY TRUNC(sale_date, 'MM'), region, channel;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- 预期：真实计划中出现 MATERIALIZED VIEW DEMO_SALES_MV 访问，而非全扫 DEMO_SALES
-- 同时 A-Rows 与 Buffers 远低于「BEFORE MV」基线

BEGIN
  demo_bench_count('AFTER MV  : 透明查询重写命中 MV',
    'SELECT COUNT(*) FROM (SELECT TRUNC(sale_date,''MM'') m, region, channel, COUNT(*) c, SUM(qty) q, SUM(amount) a FROM demo_sales GROUP BY TRUNC(sale_date,''MM''), region, channel)', 20);
END;
/

-- 增量刷新：只把 MV 日志中的变化应用到 MV（无需重算 20 万行）
INSERT INTO demo_sales VALUES (999998, TRUNC(SYSDATE), 1, 1, 'WEB', 2, 199.00, 'EAST');
COMMIT;
EXEC DBMS_MVIEW.REFRESH('DEMO_SALES_MV', METHOD => 'F');
SELECT month_start, region, channel, cnt, sum_qty, sum_amount
FROM   demo_sales_mv
WHERE  month_start = TRUNC(SYSDATE, 'MM') AND region = 'EAST' AND channel = 'WEB';
-- 因为 query rewrite 是透明的，增删 MV 不需要修改任何应用 SQL

PROMPT === C. 分区：分区裁剪、本地索引与瞬时历史清理 ===
-- 分区裁剪证据（真实执行，只访问单个月份分区）
SELECT /*+ GATHER_PLAN_STATISTICS */ SUM(amount) FROM demo_sales_part
 WHERE sale_date >= TRUNC(SYSDATE, 'MM')
   AND sale_date <  ADD_MONTHS(TRUNC(SYSDATE, 'MM'), 1);
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST +PARTITION'));
-- 预期：PARTITION RANGE SINGLE，PSTART = PSTOP

-- 本地分区索引：每个分区独立维护，DROP 分区无需重建整个索引
CREATE INDEX demo_ix_salespart_prod_local ON demo_sales_part(prod_id) LOCAL;

-- 直接访问指定分区（PARTITION FOR）
-- 19c 的 PARTITION FOR 只接受分区键字面量（不接受 TRUNC(SYSDATE,'MM') 等表达式），
-- 因此用动态 SQL 生成当月首日的 DATE 字面量。
DECLARE
  v_cnt NUMBER;
BEGIN
  EXECUTE IMMEDIATE
    'SELECT COUNT(*) FROM demo_sales_part PARTITION FOR (DATE ''' ||
    TO_CHAR(TRUNC(SYSDATE, 'MM'), 'YYYY-MM-DD') || ''')'
    INTO v_cnt;
  DBMS_OUTPUT.PUT_LINE('rows_in_this_month = ' || v_cnt);
END;
/

-- 瞬时数据生命周期管理：DROP 最旧的 p_init 分区（秒级，等价于大批量 DELETE）
SELECT partition_name, num_rows FROM user_tab_partitions
 WHERE table_name = 'DEMO_SALES_PART' ORDER BY partition_position
 FETCH FIRST 5 ROWS ONLY;

ALTER TABLE demo_sales_part DROP PARTITION p_init UPDATE INDEXES;
-- 应用 SQL 无需任何改动（SELECT / DML 语法完全不变）

PROMPT === D. Temporal Validity Support：业务「有效时间」维度 ===
-- demo_price_temporal 已在 00_setup.sql 中声明 PERIOD FOR valid_time (valid_start, valid_end)
-- 注意：有效时间(业务认为何时有效) ≠ 事务时间(数据库何时写入，见主题 05 Flashback)

PROMPT -- AS OF PERIOD FOR：查询指定业务日期的有效价格
SELECT '2025-03-01' AS as_of_date, price FROM demo_price_temporal
  AS OF PERIOD FOR valid_time TO_TIMESTAMP('2025-03-01 00:00:00', 'YYYY-MM-DD HH24:MI:SS')
 WHERE prod_id = 101
UNION ALL
SELECT '2025-09-01', price FROM demo_price_temporal
  AS OF PERIOD FOR valid_time TO_TIMESTAMP('2025-09-01 00:00:00', 'YYYY-MM-DD HH24:MI:SS')
 WHERE prod_id = 101
UNION ALL
SELECT '2026-06-01', price FROM demo_price_temporal
  AS OF PERIOD FOR valid_time TO_TIMESTAMP('2026-06-01 00:00:00', 'YYYY-MM-DD HH24:MI:SS')
 WHERE prod_id = 101;
-- 预期：99 / 109 / 119

PROMPT -- VERSIONS PERIOD FOR ... BETWEEN：查看一个时间区间内的所有版本
SELECT price, valid_start, valid_end FROM demo_price_temporal
  VERSIONS PERIOD FOR valid_time
  BETWEEN TO_TIMESTAMP('2025-01-01 00:00:00', 'YYYY-MM-DD HH24:MI:SS')
      AND TO_TIMESTAMP('2026-01-01 00:00:00', 'YYYY-MM-DD HH24:MI:SS')
 WHERE prod_id = 101
 ORDER BY valid_start;

PROMPT -- 数据变更范式（文档 Example 1-2）：关旧区间 + 开新区间，绝不覆盖历史
UPDATE demo_price_temporal
   SET valid_end = TIMESTAMP '2026-12-31 23:59:59'
 WHERE prod_id = 101 AND price = 119.00 AND valid_end IS NULL;
INSERT INTO demo_price_temporal VALUES
  (101, 129.00, TIMESTAMP '2027-01-01 00:00:00', NULL);
COMMIT;

SELECT price FROM demo_price_temporal
  AS OF PERIOD FOR valid_time TO_TIMESTAMP('2026-06-01 00:00:00', 'YYYY-MM-DD HH24:MI:SS')
 WHERE prod_id = 101;   -- 仍是 119，历史不受影响
SELECT price FROM demo_price_temporal
  AS OF PERIOD FOR valid_time TO_TIMESTAMP('2027-06-01 00:00:00', 'YYYY-MM-DD HH24:MI:SS')
 WHERE prod_id = 101;   -- 129，未来调价已生效

PROMPT -- 会话级可见性：ALL / CURRENT / ASOF（动态调用以兼容 ADB 权限限制）
DECLARE
  v_cnt   NUMBER;
  v_price NUMBER;
BEGIN
  EXECUTE IMMEDIATE 'BEGIN DBMS_FLASHBACK_ARCHIVE.ENABLE_AT_VALID_TIME(''ALL''); END;';
  SELECT COUNT(*) INTO v_cnt FROM demo_price_temporal WHERE prod_id = 101;
  DBMS_OUTPUT.PUT_LINE('ALL 可见版本数=' || v_cnt || ' (预期 4)');

  EXECUTE IMMEDIATE 'BEGIN DBMS_FLASHBACK_ARCHIVE.ENABLE_AT_VALID_TIME(''CURRENT''); END;';
  SELECT price INTO v_price FROM demo_price_temporal WHERE prod_id = 101;
  DBMS_OUTPUT.PUT_LINE('CURRENT 有效价格=' || v_price || ' (预期 119)');

  EXECUTE IMMEDIATE q'[BEGIN DBMS_FLASHBACK_ARCHIVE.ENABLE_AT_VALID_TIME(
    'ASOF', TO_TIMESTAMP('2025-09-01 00:00:00', 'YYYY-MM-DD HH24:MI:SS')); END;]';
  SELECT price INTO v_price FROM demo_price_temporal WHERE prod_id = 101;
  DBMS_OUTPUT.PUT_LINE('ASOF 2025-09-01 有效价格=' || v_price || ' (预期 109)');

  EXECUTE IMMEDIATE 'BEGIN DBMS_FLASHBACK_ARCHIVE.DISABLE_ASOF_VALID_TIME; END;';
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('SKIPPED: 会话级 ENABLE_AT_VALID_TIME 不可用(' || SQLERRM ||
                       ')；上方 AS OF / VERSIONS PERIOD FOR 查询仍可直接使用');
  BEGIN EXECUTE IMMEDIATE 'BEGIN DBMS_FLASHBACK_ARCHIVE.DISABLE_ASOF_VALID_TIME; END;'
    ; EXCEPTION WHEN OTHERS THEN NULL; END;
END;
/

PROMPT === 特殊场景选型清单 ===
PROMPT 1. 行级「最新/排名/环比」-> SQL 解析函数，替代相关子查询；
PROMPT 2. 固定报表聚合、需对应用透明提速 -> 物化视图 + 查询重写 + FAST 刷新；
PROMPT 3. 超大表按时间增长与清理 -> 分区（裁剪 / 本地索引 / DROP 分区）；
PROMPT 4. 保险生效期、价目表、员工任职期 -> Temporal Validity（有效时间维度）；
PROMPT 5. 有效时间管「业务语义」，Flashback/FBA 管「数据库事务历史」，两者互补。
