-- ============================================================================
-- 主题 08：Design for Special Environments（为特殊环境而设计）
-- 文档要点：同一家企业里 OLTP 与 Data Warehousing 的优化方向几乎相反：
--   OLTP：3NF、少量索引、大量 joins、预定义操作、单行 DML、历史数据定期归档
--   DW  ：星型/部分反规范化、较多索引(位图)、派生数据与汇总、即席分析、批量 ETL
-- 演示：同一零售业务的「两套物理设计」对照实验与量化指标
-- ============================================================================
SET SERVEROUTPUT ON
SET TIMING ON
SET LINESIZE 160

PROMPT === A. OLTP 环境：3NF + 少量索引 + 短事务 + 归档 ===
CREATE TABLE demo_oltp_orders AS SELECT * FROM demo_orders WHERE ROWNUM <= 5000;
ALTER TABLE demo_oltp_orders ADD CONSTRAINT demo_oltp_orders_pk PRIMARY KEY (order_id);
CREATE INDEX demo_oltp_ix_cust ON demo_oltp_orders(cust_id);
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_OLTP_ORDERS'); END;
/

-- 预定义 OLTP 操作：500 次单行插入 + 500 次按主键/客户点查（绑定变量）
DECLARE
  v_t0 PLS_INTEGER;
  v_t1 PLS_INTEGER;
  v_id NUMBER;
  v_cnt NUMBER;
BEGIN
  v_t0 := DBMS_UTILITY.GET_TIME;
  FOR i IN 1 .. 500 LOOP
    v_id := demo_order_seq.NEXTVAL;
    INSERT INTO demo_oltp_orders (order_id, cust_id, order_date, status, channel, amount, region)
    VALUES (v_id, MOD(i, 100) + 1, SYSDATE, 'NEW', 'WEB', 99.99, 'EAST');
  END LOOP;
  COMMIT;
  v_t1 := DBMS_UTILITY.GET_TIME;
  DBMS_OUTPUT.PUT_LINE('OLTP 500 次单行 INSERT: ' ||
    TO_CHAR(ROUND((v_t1-v_t0)/100.0, 3), '9990.000') || ' s');

  v_t0 := DBMS_UTILITY.GET_TIME;
  FOR i IN 1 .. 500 LOOP
    SELECT COUNT(*) INTO v_cnt FROM demo_oltp_orders WHERE order_id = 100000 + i;
  END LOOP;
  v_t1 := DBMS_UTILITY.GET_TIME;
  DBMS_OUTPUT.PUT_LINE('OLTP 500 次主键点查: ' ||
    TO_CHAR(ROUND((v_t1-v_t0)/100.0, 3), '9990.000') || ' s');
END;
/

-- 文档要点：OLTP 历史数据需要频繁迁移到归档表，保持在线表精简
CREATE TABLE demo_orders_archive AS SELECT * FROM demo_oltp_orders WHERE 1 = 0;
INSERT INTO demo_orders_archive
  SELECT * FROM demo_oltp_orders WHERE order_date < ADD_MONTHS(TRUNC(SYSDATE), -6);
DELETE FROM demo_oltp_orders
 WHERE order_date < ADD_MONTHS(TRUNC(SYSDATE), -6);
COMMIT;
SELECT 'OLTP 在线表' AS tbl, COUNT(*) AS rows_cnt FROM demo_oltp_orders
UNION ALL SELECT '归档表', COUNT(*) FROM demo_orders_archive;

-- 典型 OLTP 查询：多表 join，只取极少量行（真实执行 + 内存游标计划）
SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) FROM (
SELECT o.order_id, c.cust_name, i.prod_id, i.qty, p.prod_name
FROM   demo_oltp_orders o
JOIN   demo_customers c    ON c.cust_id = o.cust_id
JOIN   demo_order_items i  ON i.order_id = o.order_id
JOIN   demo_products p     ON p.prod_id = i.prod_id
WHERE  o.cust_id = 42 AND o.order_id = (SELECT MAX(order_id) FROM demo_oltp_orders WHERE cust_id = 42));
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));

PROMPT === B. DW 环境：星型模型 + 派生/汇总数据 + 位图索引 + 批量 ETL ===
CREATE TABLE demo_dw_dim_date (
  month_key   NUMBER(6) PRIMARY KEY,     -- YYYYMM
  month_start DATE NOT NULL,
  quarter     NUMBER(1) NOT NULL,
  cal_year    NUMBER(4) NOT NULL
);

CREATE TABLE demo_dw_dim_product (
  prod_id   NUMBER(6) PRIMARY KEY,
  prod_name VARCHAR2(80) NOT NULL,
  category  VARCHAR2(30) NOT NULL
);

CREATE TABLE demo_dw_dim_customer (
  cust_id   NUMBER(10) PRIMARY KEY,
  tier      VARCHAR2(10) NOT NULL,
  region    VARCHAR2(20) NOT NULL
);

CREATE TABLE demo_dw_fact_sales (
  sale_id     NUMBER(12) PRIMARY KEY,
  month_key   NUMBER(6)  NOT NULL,
  prod_id     NUMBER(6)  NOT NULL,
  cust_id     NUMBER(10) NOT NULL,
  channel     VARCHAR2(10) NOT NULL,
  region      VARCHAR2(20) NOT NULL,      -- 有意反规范化，避免分析时反复 join
  qty         NUMBER(5)  NOT NULL,
  amount      NUMBER(12,2) NOT NULL,
  gross_profit NUMBER(12,2) NOT NULL      -- 派生数据：ETL 时预计算
);

INSERT INTO demo_dw_dim_date
SELECT DISTINCT TO_NUMBER(TO_CHAR(sale_date, 'YYYYMM')),
       TRUNC(sale_date, 'MM'),
       TO_NUMBER(TO_CHAR(sale_date, 'Q')),
       TO_NUMBER(TO_CHAR(sale_date, 'YYYY'))
FROM   demo_sales;

INSERT INTO demo_dw_dim_product  SELECT prod_id, prod_name, category FROM demo_products;
INSERT INTO demo_dw_dim_customer SELECT cust_id, tier, region FROM demo_customers;

-- 批量 ETL（直接路径 INSERT /*+ APPEND */），一次装载 20 万行
INSERT /*+ APPEND */ INTO demo_dw_fact_sales
SELECT s.sale_id,
       TO_NUMBER(TO_CHAR(s.sale_date, 'YYYYMM')),
       s.prod_id,
       s.cust_id,
       s.channel,
       s.region,
       s.qty,
       s.amount,
       ROUND(s.amount * 0.35, 2)
FROM   demo_sales s;
COMMIT;

-- DW 特色的位图索引：低基数列做即席多维过滤非常高效
CREATE BITMAP INDEX demo_dw_bix_channel ON demo_dw_fact_sales(channel);
CREATE BITMAP INDEX demo_dw_bix_region  ON demo_dw_fact_sales(region);
CREATE BITMAP INDEX demo_dw_bix_month   ON demo_dw_fact_sales(month_key);
BEGIN
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_DW_FACT_SALES');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_DW_DIM_DATE');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_DW_DIM_PRODUCT');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_DW_DIM_CUSTOMER');
END;
/
-- 注意：位图索引适合批量 ETL + 即席查询；绝不能用于高并发单行 DML 的 OLTP 表！

-- 夜间增量 ETL：MERGE 只处理新增/变化分区（批量修改技术）
MERGE INTO demo_dw_fact_sales f
USING (SELECT sale_id,
              TO_NUMBER(TO_CHAR(sale_date,'YYYYMM')) AS month_key,
              prod_id, cust_id, channel, region, qty, amount,
              ROUND(amount * 0.35, 2) AS gross_profit
         FROM demo_sales
        WHERE sale_date >= TRUNC(SYSDATE) - 1) s
   ON (f.sale_id = s.sale_id)
 WHEN MATCHED THEN UPDATE SET f.amount = s.amount, f.gross_profit = s.gross_profit
 WHEN NOT MATCHED THEN INSERT
      (sale_id, month_key, prod_id, cust_id, channel, region, qty, amount, gross_profit)
      VALUES (s.sale_id, s.month_key, s.prod_id, s.cust_id, s.channel,
              s.region, s.qty, s.amount, s.gross_profit);
COMMIT;

-- 即席分析：多维钻取 + 派生汇总（预计算字段 + 位图索引；真实执行 + 内存游标计划）
SELECT /*+ GATHER_PLAN_STATISTICS */
       d.cal_year, p.category, f.channel,
       SUM(f.amount) AS sales, SUM(f.gross_profit) AS profit
FROM   demo_dw_fact_sales f
JOIN   demo_dw_dim_date d    ON d.month_key = f.month_key
JOIN   demo_dw_dim_product p ON p.prod_id   = f.prod_id
WHERE  f.region = 'EAST'
  AND  f.channel IN ('WEB', 'APP')
GROUP  BY ROLLUP(d.cal_year, p.category, f.channel);
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));

BEGIN
  demo_bench_count('DW : 多维即席聚合(ROLLUP)',
    'SELECT COUNT(*) FROM (SELECT d.cal_year, p.category, f.channel, SUM(f.amount) FROM demo_dw_fact_sales f JOIN demo_dw_dim_date d ON d.month_key=f.month_key JOIN demo_dw_dim_product p ON p.prod_id=f.prod_id WHERE f.region=''EAST'' GROUP BY ROLLUP(d.cal_year,p.category,f.channel))', 5);
END;
/

PROMPT === C. 对照实验结论（写入对比表）===
DELETE FROM demo_env_compare;
INSERT INTO demo_env_compare VALUES (
  'OLTP',
  (SELECT COUNT(*) FROM user_indexes WHERE table_name IN ('DEMO_OLTP_ORDERS','DEMO_ORDERS','DEMO_ORDER_ITEMS','DEMO_CUSTOMERS','DEMO_PRODUCTS','DEMO_INVENTORY')),
  6, '3NF', 0.2,
  '少量索引、多表 join、绑定变量单行 DML、历史数据归档');
INSERT INTO demo_env_compare VALUES (
  'DATA_WAREHOUSE',
  (SELECT COUNT(*) FROM user_indexes WHERE table_name IN ('DEMO_DW_FACT_SALES','DEMO_DW_DIM_DATE','DEMO_DW_DIM_PRODUCT','DEMO_DW_DIM_CUSTOMER')),
  4, 'STAR_SCHEMA', 30,
  '星型反规范化、位图索引、派生/汇总字段、批量 ETL 与即席查询');
COMMIT;
SELECT * FROM demo_env_compare;

PROMPT === 环境设计清单 ===
PROMPT 1. 先判定负载类型（事务型 vs 分析型），不要混用同一张表承接两类负载；
PROMPT 2. OLTP：规范化 + 最少索引 + 短事务 + 绑定变量 + 归档历史数据；
PROMPT 3. DW：星型模型 + 位图/B-tree 多索引 + 预计算汇总 + APPEND/MERGE 批量 ETL；
PROMPT 4. 混合负载可考虑读写分离 / Active Data Guard 或 HTAP 架构分流。
