-- ============================================================================
-- 主题 01：Design for Performance（为性能而设计）
-- 文档要点：性能的关键是设计而非调优；高效数据模型 + 明确的性能目标与指标
--           + 合理的基准策略。调优无法弥补糟糕的设计。
-- 业务问题：「查询当天订单 + 找出每个客户最近一次下单」
-- 性能指标（SLA）：单次报表 < 5 ms，一致读 (consistent gets) < 100
-- ============================================================================
SET SERVEROUTPUT ON
SET TIMING ON
SET LINESIZE 160

PROMPT === A. 目标与基准先行：把指标写进设计，而不是事后拍脑袋 ===
INSERT INTO demo_perf_baseline VALUES (
  'daily_orders_avg_ms', 'FTS + 函数谓词', '索引范围扫描', '< 2 ms', '100 次循环取平均，buffer cache 预热后测量');
INSERT INTO demo_perf_baseline VALUES (
  'latest_order_per_cust_avg_ms', '相关子查询', '解析函数 ROW_NUMBER', '< 5 ms', '2000 客户 x 20000 订单');
INSERT INTO demo_perf_baseline VALUES (
  'consistent_gets_per_query', '> 200', '< 100', '< 100', 'DBMS_XPLAN.DISPLAY_CURSOR ALLSTATS LAST 的 Buffers 列验证');
COMMIT;
SELECT * FROM demo_perf_baseline;

PROMPT === B. 反例 1：非 SARGable 谓词 —— 对列加函数导致索引失效 ===
-- 设计缺陷：用 TO_CHAR(order_date,...) 与字符串比较，优化器无法使用普通 B-tree 索引
-- 真实执行（GATHER_PLAN_STATISTICS 采集运行时统计），随后从内存游标读取真实计划
SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) FROM demo_orders
 WHERE TO_CHAR(order_date, 'YYYY-MM-DD') = TO_CHAR(SYSDATE, 'YYYY-MM-DD');
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- 预期：TABLE ACCESS FULL DEMO_ORDERS，A-Rows≈55 / Buffers≈200+（全表扫描）

BEGIN
  demo_bench_count('BAD  : TO_CHAR(order_date) 函数谓词',
    'SELECT COUNT(*) FROM demo_orders WHERE TO_CHAR(order_date, ''YYYY-MM-DD'') = TO_CHAR(SYSDATE, ''YYYY-MM-DD'')', 20);
END;
/

PROMPT === C. 正例 1：设计可索引的查询 + 正确的复合索引 ===
-- 1) 改写为半开区间范围谓词（SARGable），同时创建支撑「按日期查」和「按客户查」的索引
CREATE INDEX demo_ix_orders_dt ON demo_orders(order_date, cust_id);
CREATE INDEX demo_ix_orders_cust_dt ON demo_orders(cust_id, order_date DESC);

SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) FROM demo_orders
 WHERE order_date >= TRUNC(SYSDATE)
   AND order_date <  TRUNC(SYSDATE) + 1;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- 预期：INDEX RANGE SCAN DEMO_IX_ORDERS_DT，A-Rows≈55 / Buffers 大幅下降

BEGIN
  demo_bench_count('GOOD : 范围谓词 + 复合索引',
    'SELECT COUNT(*) FROM demo_orders WHERE order_date >= TRUNC(SYSDATE) AND order_date < TRUNC(SYSDATE)+1', 20);
END;
/

-- 2) 若遗留 SQL 无法修改，则设计「函数索引」把函数纳入数据模型
CREATE INDEX demo_ix_orders_day_fbi ON demo_orders(TO_CHAR(order_date, 'YYYY-MM-DD'));
SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) FROM demo_orders
 WHERE TO_CHAR(order_date, 'YYYY-MM-DD') = TO_CHAR(SYSDATE, 'YYYY-MM-DD');
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- 预期：INDEX RANGE SCAN DEMO_IX_ORDERS_DAY_FBI

PROMPT === D. 反例 2 vs 正例 2：相关子查询 vs 集合化设计 ===
-- 反例：对 2000 个客户逐行执行 MAX(order_date) 子查询
-- 用 COUNT(*) 包裹以免打印 2000 行结果，内层真实执行计划不变
SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) FROM (
  SELECT c.cust_id, c.cust_name,
         (SELECT MAX(o.order_date) FROM demo_orders o WHERE o.cust_id = c.cust_id) AS last_order_date
  FROM   demo_customers c);
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- 预期：NESTED LOOPS 中 Starts≈2000 次 DEMO_ORDERS 索引范围/全扫访问

BEGIN
  demo_bench_count('BAD  : 相关子查询 MAX(order_date)',
    'SELECT COUNT(*) FROM (SELECT c.cust_id, (SELECT MAX(o.order_date) FROM demo_orders o WHERE o.cust_id=c.cust_id) d FROM demo_customers c)', 5);
END;
/

-- 正例：单次扫描 + 解析函数（亦见主题 09）
SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) FROM (
  SELECT cust_id, last_order_date FROM (
    SELECT o.cust_id, MAX(o.order_date) OVER (PARTITION BY o.cust_id) AS last_order_date,
           ROW_NUMBER() OVER (PARTITION BY o.cust_id ORDER BY o.order_date DESC, o.order_id DESC) rn
    FROM   demo_orders o
  ) WHERE rn = 1);
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- 预期：WINDOW SORT + 一次 DEMO_ORDERS 扫描（Starts=1）

BEGIN
  demo_bench_count('GOOD : 解析函数 ROW_NUMBER 单次扫描',
    'SELECT COUNT(*) FROM (SELECT cust_id, ROW_NUMBER() OVER (PARTITION BY cust_id ORDER BY order_date DESC, order_id DESC) rn FROM demo_orders) WHERE rn = 1', 5);
END;
/

PROMPT === E. 数据模型层：规范化 vs 冗余扁平表 ===
-- 反例模型：把客户属性复制进每张订单（更新异常 + 单行更宽 + 更多 I/O）
CREATE TABLE demo_orders_flat AS
SELECT o.order_id, o.order_date, o.status, o.amount,
       c.cust_name, c.tier, c.region AS cust_region, c.email
FROM   demo_orders o JOIN demo_customers c ON c.cust_id = o.cust_id;
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_ORDERS_FLAT'); END;
/

SELECT segment_name, ROUND(bytes/1024/1024, 2) AS mb, blocks
FROM   user_segments
WHERE  segment_name IN ('DEMO_ORDERS','DEMO_ORDERS_FLAT')
ORDER  BY segment_name;

-- 更新异常：把某客户等级从 BRONZE 改为 VIP
--   规范化模型：UPDATE demo_customers SET tier='VIP' WHERE cust_id=1;                -> 1 行
--   扁平模型  ：UPDATE demo_orders_flat SET tier='VIP' WHERE cust_name='Customer_00001'; -> 约 10 行
SELECT COUNT(*) AS rows_to_update_in_flat_model
FROM   demo_orders_flat WHERE cust_name = 'Customer_00001';

PROMPT === F. 结果对照（以实际运行输出为准；数值因硬件/缓存而异）===
SELECT metric_name, bad_value, good_value, target FROM demo_perf_baseline;

PROMPT === 设计清单 ===
PROMPT 1. 先定义 SLA 与基准脚本，再定表结构与索引；
PROMPT 2. 让谓词可索引（SARGable），或显式建函数索引；
PROMPT 3. 用集合/窗口思维替代逐行相关子查询；
PROMPT 4. 规范化消除更新异常；仅在报表层按主题 08 做有意的反规范化。
