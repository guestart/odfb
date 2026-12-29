-- ============================================================================
-- 主题 02：Design for Scalability（为可扩展性而设计）
-- 文档要点：负载（数据量 / 用户数）增长时依然表现良好；手段包括
--           基准策略、绑定变量、共享服务器连接、集群、分区、并行操作。
-- 业务问题：订单查询从 100 并发增长到 10,000 并发，销售明细从 20 万增长到 2 亿行
-- ============================================================================
SET SERVEROUTPUT ON
SET TIMING ON
SET LINESIZE 160

PROMPT === A. 反例：拼接字面量 SQL —— 硬解析风暴耗尽共享池与 CPU ===
BEGIN
  DBMS_APPLICATION_INFO.SET_MODULE('DEMO_SCALABILITY', 'LITERAL_SQL');
END;
/
DECLARE
  v_cnt NUMBER;
  v_t0  PLS_INTEGER;
  v_t1  PLS_INTEGER;
BEGIN
  v_t0 := DBMS_UTILITY.GET_TIME;
  FOR i IN 1 .. 300 LOOP
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM demo_orders WHERE cust_id = ' || i INTO v_cnt;
  END LOOP;
  v_t1 := DBMS_UTILITY.GET_TIME;
  DBMS_OUTPUT.PUT_LINE('BAD  : 300 次字面量查询耗时 ' ||
    TO_CHAR(ROUND((v_t1 - v_t0)/100.0, 3), '9990.000') || ' s，产生 300 条不同 SQL');
END;
/

PROMPT === B. 正例：绑定变量 —— 一次解析、多次执行（软解析）===
BEGIN
  DBMS_APPLICATION_INFO.SET_MODULE('DEMO_SCALABILITY', 'BIND_VARIABLE');
END;
/
DECLARE
  v_cnt NUMBER;
  v_t0  PLS_INTEGER;
  v_t1  PLS_INTEGER;
BEGIN
  v_t0 := DBMS_UTILITY.GET_TIME;
  FOR i IN 1 .. 300 LOOP
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM demo_orders WHERE cust_id = :b_cust' INTO v_cnt USING i;
  END LOOP;
  v_t1 := DBMS_UTILITY.GET_TIME;
  DBMS_OUTPUT.PUT_LINE('GOOD : 300 次绑定变量查询耗时 ' ||
    TO_CHAR(ROUND((v_t1 - v_t0)/100.0, 3), '9990.000') || ' s，仅 1 条共享 SQL');
END;
/

PROMPT === C. 共享池验证（需要 SELECT_CATALOG_ROLE / V_$SQL 读权限）===
-- 预期：LITERAL_SQL 约 300 个 SQL_ID；BIND_VARIABLE 仅 1 个 SQL_ID
BEGIN
  FOR r IN (
    SELECT action, COUNT(DISTINCT sql_id) AS distinct_sql_ids,
           SUM(executions) AS total_executions
    FROM   v$sql
    WHERE  module = 'DEMO_SCALABILITY'
      AND  parsing_schema_name = USER
    GROUP  BY action ORDER BY action
  ) LOOP
    DBMS_OUTPUT.PUT_LINE('ACTION=' || r.action || '  SQL_ID数=' ||
                         r.distinct_sql_ids || '  执行次数=' || r.total_executions);
  END LOOP;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('SKIPPED: 无 V$SQL 访问权限(' || SQLERRM ||
                       ')，请对比上方两种写法的实测耗时差异');
END;
/

-- 若无 v$sql 权限，可用 v$sesstat 观察本会话硬解析（可选）：
-- SELECT name, value FROM v$sesstat s JOIN v$statname n ON n.statistic#=s.statistic#
--  WHERE s.sid = SYS_CONTEXT('USERENV','SID') AND name LIKE 'parse count%';

BEGIN
  DBMS_APPLICATION_INFO.SET_MODULE(NULL, NULL);
END;
/

PROMPT === D. 分区扩展：INTERVAL 分区让数据增长无需手工建分区 ===
-- demo_sales_part 已在 00_setup.sql 中以月为间隔创建，插入 20 万行后自动生成约 24 个分区
SELECT COUNT(*) AS partition_cnt,
       MIN(partition_name) AS first_part, MAX(partition_name) AS last_part
FROM   user_tab_partitions WHERE table_name = 'DEMO_SALES_PART';

-- 分区裁剪（Partition Pruning）：真实执行后从内存游标读取计划
SELECT /*+ GATHER_PLAN_STATISTICS */ SUM(amount) FROM demo_sales_part
 WHERE sale_date >= TRUNC(SYSDATE, 'MM') AND sale_date < ADD_MONTHS(TRUNC(SYSDATE, 'MM'), 1);
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST +PARTITION'));
-- 预期：PARTITION RANGE SINGLE，PSTART/PSTOP 指向同一个分区

-- 反例：未做日期范围限定 → 扫描全部分区
SELECT /*+ GATHER_PLAN_STATISTICS */ SUM(amount) FROM demo_sales_part WHERE channel = 'WEB';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST +PARTITION'));
-- 预期：PARTITION RANGE ALL，PSTART=1 / PSTOP=KEY(OR LAST)，A-Rows/Buffers 明显更高

BEGIN
  demo_bench_count('PART Pruning : 限定月份(1 分区)',
    'SELECT COUNT(*) FROM demo_sales_part WHERE sale_date >= TRUNC(SYSDATE,''MM'') AND sale_date < ADD_MONTHS(TRUNC(SYSDATE,''MM''),1)', 20);
  demo_bench_count('NO Pruning   : 全部分区扫描',
    'SELECT COUNT(*) FROM demo_sales_part WHERE channel = ''WEB''', 10);
END;
/

PROMPT === E. 并行扩展：把大扫描拆成多个并行执行单元 ===
SELECT /*+ GATHER_PLAN_STATISTICS PARALLEL(4) */ region, SUM(amount), COUNT(*)
FROM   demo_sales_part
GROUP  BY region;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- 预期：PX COORDINATOR / PX SEND QC / PX BLOCK ITERATOR，含并行服务器实际统计

BEGIN
  demo_bench_count('PARALLEL(4) : 全表聚合',
    'SELECT COUNT(*) FROM (SELECT /*+ PARALLEL(4) */ region, SUM(amount) FROM demo_sales_part GROUP BY region)', 10);
  demo_bench_count('SERIAL      : 全表聚合',
    'SELECT COUNT(*) FROM (SELECT region, SUM(amount) FROM demo_sales_part GROUP BY region)', 10);
END;
/
-- 说明：20 万行规模下并行收益有限；数据量增至千万/亿行时并行度才成为主要扩展杠杆。
--       并行查询属于 Enterprise Edition 能力，且 OLTP 短事务不应盲目开并行。

PROMPT === F. 连接与共享服务器扩展（DBA 权限，按需在测试库执行）===
-- 1) 共享服务器：用少量服务器进程服务大量会话，降低 PGA/进程开销
--    SHOW PARAMETER shared_servers
--    ALTER SYSTEM SET shared_servers = 10 SCOPE = BOTH;
--    SELECT server, COUNT(*) FROM v$session WHERE username = 'DEMO26' GROUP BY server;
--    预期：出现 SERVER = 'SHARED' 的会话
--
-- 2) 数据库驻留连接池 DRCP（无状态应用 / 高连接数）
--    BEGIN DBMS_CONNECTION_POOL.CONFIGURE_POOL(pool_name => 'SYS_DEFAULT_CONNECTION_POOL',
--            minsize => 4, maxsize => 200, num_cbrok => 10); END;
--    BEGIN DBMS_CONNECTION_POOL.START_POOL(); END;
--
-- 3) RAC 集群：按服务做负载均衡，业务服务而非默认服务连接
--    srvctl add service -db orcl -service DEMO_OLTP_SVC \
--      -preferred orcl1,orcl2 -clbgoal SHORT -rlbgoal SERVICE_TIME
--    SELECT service_name, failover_method, failover_type FROM dba_services;

PROMPT === 扩展清单 ===
PROMPT 1. 所有应用 SQL 使用绑定变量（共享池可线性扩展）；
PROMPT 2. 按自然生命周期分区（INTERVAL 自动扩容 + 分区裁剪 + 分区级维护）；
PROMPT 3. 大扫描用并行操作，短事务保持串行；
PROMPT 4. 高连接数用共享服务器 / DRCP，多节点用 RAC 服务与负载均衡；
PROMPT 5. 用与生产数据量成比例的基准测试验证扩展曲线，而非只看单行耗时。
