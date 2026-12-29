-- ============================================================================
-- Oracle AI Database 26ai 设计目标 Demo 套件 —— 00 公共环境与种子数据
-- 统一业务场景：电商零售订单（客户 / 商品 / 订单 / 销售明细 / 价格历史）
-- 运行方式（本机 Docker Oracle 19c；管理员 PowerShell，在项目根目录执行）：
--   1) 将 sql 目录中的脚本复制进容器：
--        docker cp sql/. condescending_thompson:/home/oracle/sql
--   2) 连接容器内本地 PDB（SYSDBA）：
--        docker exec -it condescending_thompson sqlplus sys/oracle@ORCLPDB1 as sysdba
--   3) 在 SQL*Plus 中执行：
--        SQL> SET SERVEROUTPUT ON
--        SQL> @/home/oracle/sql/00_setup.sql
-- 说明：所有脚本默认在「当前连接用户」的 schema 下创建对象。
--
-- 执行计划验证方式：所有脚本不再使用 EXPLAIN PLAN（估算计划写入 PLAN_TABLE），
-- 而是「真实执行 SQL + 从内存游标缓存读取真实执行计划」：
--   SELECT /*+ GATHER_PLAN_STATISTICS */ ... ;   -- 真实执行并采集逐行统计
--   SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
--            NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- DISPLAY_CURSOR 从共享池中的 V$SQL_PLAN / V$SQL_PLAN_STATISTICS_ALL 读取，
-- NULL,NULL 表示当前会话刚执行的最后一条 SQL；ALLSTATS LAST 显示实际 A-Rows /
-- A-Time / Buffers（需要 SELECT_CATALOG_ROLE 或 V$SQL_* / V$SESSION 读权限）。
-- ============================================================================

PROMPT === -1. 会话级统计：让真实执行的每条 SQL 都收集逐行运行时统计 ===
-- STATISTICS_LEVEL=ALL 等价于给会话内所有 SQL 加 GATHER_PLAN_STATISTICS；
-- 仅用于演示/诊断（有额外开销），演示结束后可执行 ALTER SESSION SET statistics_level = TYPICAL;
ALTER SESSION SET statistics_level = ALL;

PROMPT === 0. 可选：创建独立的演示用户（需要 DBA / CREATE USER 权限）===

CREATE USER demo26 IDENTIFIED BY "Demo#2026#19c" DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;
-- 系统权限 / 角色与对象权限（EXECUTE ON ...）必须分开授予
GRANT CONNECT, RESOURCE, CREATE VIEW, CREATE MATERIALIZED VIEW, CREATE ANY CONTEXT, CREATE LIBRARY,
      CREATE ROLE, ALTER SESSION, FLASHBACK ANY TABLE,
      AUDIT_VIEWER, SELECT_CATALOG_ROLE TO demo26;
GRANT EXECUTE ON DBMS_RLS TO demo26;
GRANT EXECUTE ON DBMS_REDACT TO demo26;
GRANT EXECUTE ON DBMS_ERRLOG TO demo26;
GRANT EXECUTE ON DBMS_MONITOR TO demo26;
GRANT EXECUTE ON DBMS_HM TO demo26;
GRANT EXECUTE ON DBMS_FLASHBACK TO demo26;
GRANT EXECUTE ON DBMS_FLASHBACK_ARCHIVE TO demo26;
GRANT EXECUTE ON DBMS_SESSION TO demo26;
GRANT EXECUTE ON CTXSYS.CTX_DDL TO demo26;
-- 统一审计策略权限：26ai 用 CREATE AUDIT POLICY 系统权限；19c 无此权限，回退为 AUDIT_ADMIN 角色
BEGIN
  EXECUTE IMMEDIATE 'GRANT CREATE AUDIT POLICY TO demo26';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -990 THEN
    EXECUTE IMMEDIATE 'GRANT AUDIT_ADMIN TO demo26';
  ELSE
    RAISE;
  END IF;
END;
/
-- 切换到演示用户：连接容器内本地 PDB（容器 tnsnames.ora 中的 ORCLPDB1 别名）
CONN demo26/"Demo#2026#19c"@ORCLPDB1

PROMPT === 1. 清理同名旧对象（可重复执行，容错）===
DECLARE
  PROCEDURE drop_quiet(p_sql IN VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
  EXCEPTION WHEN OTHERS THEN NULL;  -- 对象不存在时忽略
  END;
BEGIN
  -- 动态调用避免 ADB/受限账号缺少 DBMS_RLS/DBMS_REDACT 执行权限时编译报错
  BEGIN EXECUTE IMMEDIATE
    'BEGIN DBMS_RLS.DROP_POLICY(USER, ''DEMO_ORDERS'', ''DEMO_VPD_REGION''); END;'
    ; EXCEPTION WHEN OTHERS THEN NULL; END;
  BEGIN EXECUTE IMMEDIATE
    'BEGIN DBMS_REDACT.DROP_POLICY(USER, ''DEMO_CUSTOMERS'', ''DEMO_REDACT_ID''); END;'
    ; EXCEPTION WHEN OTHERS THEN NULL; END;
  drop_quiet('DROP MATERIALIZED VIEW demo_sales_mv PURGE');
  FOR r IN (SELECT log_table FROM user_mview_logs WHERE master = 'DEMO_SALES') LOOP
    drop_quiet('DROP TABLE ' || DBMS_ASSERT.SIMPLE_SQL_NAME(r.log_table) || ' PURGE');
  END LOOP;

  -- 多轮清理，确保外键子表先于父表删除
  FOR pass IN 1 .. 3 LOOP
    FOR r IN (
      SELECT 'TABLE' AS typ, table_name AS nm FROM user_tables
      WHERE table_name LIKE 'DEMO_%' OR table_name LIKE 'ERR$_DEMO_%'
      UNION ALL
      SELECT 'VIEW', view_name FROM user_views WHERE view_name LIKE 'DEMO_%'
      UNION ALL
      SELECT 'TYPE', type_name FROM user_types WHERE type_name LIKE 'DEMO_%'
      UNION ALL
      SELECT 'SEQUENCE', sequence_name FROM user_sequences WHERE sequence_name LIKE 'DEMO_%'
      UNION ALL
      SELECT 'PROCEDURE', object_name FROM user_procedures
      WHERE object_name LIKE 'DEMO_%' AND object_type IN ('PROCEDURE','FUNCTION','PACKAGE')
    ) LOOP
      drop_quiet('DROP ' || r.typ || ' ' || DBMS_ASSERT.SIMPLE_SQL_NAME(r.nm) ||
                 CASE WHEN r.typ = 'TABLE' THEN ' PURGE'
                      WHEN r.typ = 'TYPE'  THEN ' FORCE' END);
    END LOOP;
  END LOOP;
END;
/

PROMPT === 2. OLTP 规范化核心表（3NF，少量索引）===

CREATE SEQUENCE demo_order_seq START WITH 100001 CACHE 100;

CREATE TABLE demo_customers (
  cust_id      NUMBER(10) PRIMARY KEY,
  cust_name    VARCHAR2(60)  NOT NULL,
  email        VARCHAR2(120) NOT NULL,
  tier         VARCHAR2(10)  NOT NULL
               CONSTRAINT demo_cust_tier_ck CHECK (tier IN ('BRONZE','SILVER','GOLD','VIP')),
  region       VARCHAR2(20)  NOT NULL,
  id_card      VARCHAR2(20),                     -- 敏感 PII：用于脱敏演示
  phone        VARCHAR2(20),                     -- 敏感 PII
  payload      VARCHAR2(1000)
               CONSTRAINT demo_cust_json_ck CHECK (payload IS JSON) -- 26ai JSON 列
);

CREATE TABLE demo_products (
  prod_id      NUMBER(6) PRIMARY KEY,
  prod_name    VARCHAR2(80) NOT NULL,
  category     VARCHAR2(30) NOT NULL,
  list_price   NUMBER(10,2) NOT NULL,
  prod_desc    VARCHAR2(2000)
);

CREATE TABLE demo_inventory (
  prod_id       NUMBER(6) PRIMARY KEY REFERENCES demo_products(prod_id),
  qty_available NUMBER(8) NOT NULL
                CONSTRAINT demo_inv_qty_ck CHECK (qty_available >= 0)
);

CREATE TABLE demo_orders (
  order_id     NUMBER(12) PRIMARY KEY,
  cust_id      NUMBER(10) NOT NULL REFERENCES demo_customers(cust_id),
  order_date   DATE NOT NULL,
  status       VARCHAR2(15) NOT NULL
               CONSTRAINT demo_ord_status_ck CHECK (status IN ('NEW','PAID','SHIPPED','CANCELLED')),
  channel      VARCHAR2(10) NOT NULL,
  amount       NUMBER(12,2) NOT NULL,
  region       VARCHAR2(20) NOT NULL
);

CREATE TABLE demo_order_items (
  order_id     NUMBER(12) NOT NULL REFERENCES demo_orders(order_id),
  prod_id      NUMBER(6)  NOT NULL REFERENCES demo_products(prod_id),
  qty          NUMBER(5)  NOT NULL CHECK (qty > 0),
  unit_price   NUMBER(10,2) NOT NULL,
  CONSTRAINT demo_order_items_pk PRIMARY KEY (order_id, prod_id)
);

PROMPT === 3. 大表 / 分区表 / 价格历史表（用于性能、扩展性、特殊场景）===

CREATE TABLE demo_sales (
  sale_id      NUMBER(12) PRIMARY KEY,
  sale_date    DATE NOT NULL,
  cust_id      NUMBER(10) NOT NULL,
  prod_id      NUMBER(6)  NOT NULL,
  channel      VARCHAR2(10) NOT NULL,
  qty          NUMBER(5)  NOT NULL,
  amount       NUMBER(12,2) NOT NULL,
  region       VARCHAR2(20) NOT NULL
);

-- 按月的 INTERVAL 分区：随数据增长自动新增分区（Design for Scalability）
CREATE TABLE demo_sales_part (
  sale_id      NUMBER(12) NOT NULL,
  sale_date    DATE NOT NULL,
  cust_id      NUMBER(10) NOT NULL,
  prod_id      NUMBER(6)  NOT NULL,
  channel      VARCHAR2(10) NOT NULL,
  qty          NUMBER(5)  NOT NULL,
  amount       NUMBER(12,2) NOT NULL,
  region       VARCHAR2(20) NOT NULL,
  CONSTRAINT demo_sales_part_pk PRIMARY KEY (sale_id, sale_date)
)
PARTITION BY RANGE (sale_date)
INTERVAL (NUMTOYMINTERVAL(1, 'MONTH'))
(PARTITION p_init VALUES LESS THAN (DATE '2025-01-01'));

CREATE TABLE demo_price_history (
  prod_id      NUMBER(6) NOT NULL,
  price        NUMBER(10,2) NOT NULL,
  upd_time     TIMESTAMP NOT NULL,
  CONSTRAINT demo_price_hist_pk PRIMARY KEY (prod_id, upd_time)
);

-- 时间有效性（Temporal Validity Support）演示表
CREATE TABLE demo_price_temporal (
  prod_id      NUMBER(6) NOT NULL,
  price        NUMBER(10,2) NOT NULL,
  valid_start  TIMESTAMP NOT NULL,
  valid_end    TIMESTAMP,
  PERIOD FOR valid_time (valid_start, valid_end)
);

-- 可扩展对象类型表在 03_extensibility.sql 中创建

PROMPT === 4. 确定性种子数据（每次运行结果一致，便于对比指标）===

INSERT INTO demo_customers (cust_id, cust_name, email, tier, region, id_card, phone, payload)
SELECT level,
       'Customer_' || LPAD(level, 5, '0'),
       'cust' || LPAD(level, 5, '0') || '@shop26.example',
       CASE MOD(level, 4) WHEN 0 THEN 'BRONZE' WHEN 1 THEN 'SILVER'
                          WHEN 2 THEN 'GOLD'   ELSE 'VIP' END,
       CASE MOD(level, 4) WHEN 0 THEN 'EAST' WHEN 1 THEN 'SOUTH'
                          WHEN 2 THEN 'WEST'  ELSE 'NORTH' END,
       '1101011990' || LPAD(MOD(level * 7919, 100000), 5, '0') || '1234',
       '138' || LPAD(MOD(level * 104729, 100000000), 8, '0'),
       -- v1 应用只认识 $.sku；部分 v2 记录多了 $.bundle / $.gift 字段（前向兼容演示）
       CASE WHEN MOD(level, 5) = 0
            THEN '{"sku":"SKU-' || LPAD(level,5,'0') || '","bundle":"HOME-SET","gift":true}'
            ELSE '{"sku":"SKU-' || LPAD(level,5,'0') || '"}' END
FROM dual CONNECT BY LEVEL <= 2000;

INSERT INTO demo_products (prod_id, prod_name, category, list_price, prod_desc)
SELECT level,
       CASE MOD(level, 5)
         WHEN 0 THEN 'Waterproof Hiking Backpack ' || level
         WHEN 1 THEN 'Wireless Noise-Canceling Headphone ' || level
         WHEN 2 THEN 'Stainless Steel Travel Bottle ' || level
         WHEN 3 THEN 'Lightweight Running Shoe ' || level
         ELSE 'Organic Cotton T-Shirt ' || level END,
       CASE MOD(level, 5) WHEN 0 THEN 'BAGS' WHEN 1 THEN 'AUDIO'
                          WHEN 2 THEN 'HOME' WHEN 3 THEN 'SHOES' ELSE 'APPAREL' END,
       ROUND(20 + MOD(level * 37, 480) + 0.99, 2),
       CASE MOD(level, 5)
         WHEN 0 THEN 'Durable waterproof backpack with ergonomic straps, ideal for outdoor hiking and travel.'
         WHEN 1 THEN 'Wireless bluetooth headphone with active noise canceling and 30-hour battery life.'
         WHEN 2 THEN 'Insulated stainless steel travel bottle, leak-proof and BPA free for daily hydration.'
         WHEN 3 THEN 'Breathable lightweight running shoe with responsive foam cushioning for marathon training.'
         ELSE 'Soft organic cotton t-shirt, eco-friendly fabric with comfortable casual fit.' END
FROM dual CONNECT BY LEVEL <= 50;

INSERT INTO demo_inventory (prod_id, qty_available)
SELECT level, 500 + MOD(level * 13, 1000) FROM dual CONNECT BY LEVEL <= 50;

INSERT INTO demo_orders (order_id, cust_id, order_date, status, channel, amount, region)
SELECT level,
       MOD(level, 2000) + 1,
       TRUNC(SYSDATE) - MOD(level, 365),
       CASE MOD(level, 4) WHEN 0 THEN 'NEW' WHEN 1 THEN 'PAID'
                          WHEN 2 THEN 'SHIPPED' ELSE 'CANCELLED' END,
       CASE MOD(level, 3) WHEN 0 THEN 'WEB' WHEN 1 THEN 'APP' ELSE 'STORE' END,
       ROUND(30 + MOD(level * 17, 2000) + 0.49, 2),
       CASE MOD(MOD(level, 2000) + 1, 4) WHEN 0 THEN 'EAST' WHEN 1 THEN 'SOUTH'
                                          WHEN 2 THEN 'WEST'  ELSE 'NORTH' END
FROM dual CONNECT BY LEVEL <= 20000;

INSERT INTO demo_order_items (order_id, prod_id, qty, unit_price)
SELECT o.order_id,
       MOD(o.order_id + 1, 50) + 1,
       1 + MOD(o.order_id, 4),
       p.list_price
FROM demo_orders o JOIN demo_products p ON p.prod_id = MOD(o.order_id + 1, 50) + 1
UNION ALL
SELECT o.order_id,
       MOD(o.order_id + 27, 50) + 1,
       1 + MOD(o.order_id, 3),
       p.list_price
FROM demo_orders o JOIN demo_products p ON p.prod_id = MOD(o.order_id + 27, 50) + 1;

-- 20 万行事实数据：sale_date 覆盖约两年（约 24 个月分区）
INSERT /*+ APPEND */ INTO demo_sales (sale_id, sale_date, cust_id, prod_id, channel, qty, amount, region)
SELECT level,
       TRUNC(SYSDATE) - MOD(level, 730),
       MOD(level, 2000) + 1,
       MOD(level, 50) + 1,
       CASE MOD(level, 3) WHEN 0 THEN 'WEB' WHEN 1 THEN 'APP' ELSE 'STORE' END,
       1 + MOD(level, 5),
       ROUND((1 + MOD(level, 5)) * (20 + MOD(level * 37, 480)), 2),
       CASE MOD(level, 4) WHEN 0 THEN 'EAST' WHEN 1 THEN 'SOUTH'
                          WHEN 2 THEN 'WEST'  ELSE 'NORTH' END
FROM dual CONNECT BY LEVEL <= 200000;
COMMIT;

INSERT /*+ APPEND */ INTO demo_sales_part (sale_id, sale_date, cust_id, prod_id, channel, qty, amount, region)
SELECT sale_id, sale_date, cust_id, prod_id, channel, qty, amount, region FROM demo_sales;
COMMIT;

-- 每个商品 6 个历史价格版本（用于解析函数 Demo）
INSERT INTO demo_price_history (prod_id, price, upd_time)
SELECT p.prod_id,
       ROUND(p.list_price * (1 + 0.05 * (v.rn - 3)), 2),
       TIMESTAMP '2025-01-01 00:00:00' + NUMTODSINTERVAL((v.rn - 1) * 45, 'DAY')
FROM demo_products p
CROSS JOIN (SELECT LEVEL rn FROM dual CONNECT BY LEVEL <= 6) v;

-- 价格时间有效性：商品 101 的 3 个有效区间
INSERT INTO demo_price_temporal (prod_id, price, valid_start, valid_end)
VALUES (101, 99.00,  TIMESTAMP '2025-01-01 00:00:00', TIMESTAMP '2025-06-30 23:59:59');
INSERT INTO demo_price_temporal (prod_id, price, valid_start, valid_end)
VALUES (101, 109.00, TIMESTAMP '2025-07-01 00:00:00', TIMESTAMP '2025-12-31 23:59:59');
INSERT INTO demo_price_temporal (prod_id, price, valid_start, valid_end)
VALUES (101, 119.00, TIMESTAMP '2026-01-01 00:00:00', NULL);

-- 安全 / 诊断辅助表
CREATE TABLE demo_user_scope (username VARCHAR2(128) PRIMARY KEY, region VARCHAR2(20) NOT NULL);
INSERT INTO demo_user_scope VALUES ('DEMO_CLERK', 'EAST');
INSERT INTO demo_user_scope VALUES ('DEMO_ANALYST', 'WEST');

CREATE TABLE demo_health_log (
  log_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  check_name   VARCHAR2(60) NOT NULL,
  severity     VARCHAR2(10) NOT NULL,
  finding      VARCHAR2(4000),
  checked_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE TABLE demo_perf_baseline (
  metric_name  VARCHAR2(80) PRIMARY KEY,
  bad_value    VARCHAR2(40),
  good_value   VARCHAR2(40),
  target       VARCHAR2(40),
  note         VARCHAR2(200)
);

CREATE TABLE demo_env_compare (
  env_type     VARCHAR2(20) PRIMARY KEY,
  index_count  NUMBER,
  table_count  NUMBER,
  normal_form  VARCHAR2(20),
  avg_ms       NUMBER,
  note         VARCHAR2(200)
);

COMMIT;

PROMPT === 5. 通用基准测试过程（消除首次解析/缓存干扰，重复 N 次取平均）===
CREATE OR REPLACE PROCEDURE demo_bench_count (
  p_label IN VARCHAR2,
  p_sql   IN VARCHAR2,
  p_iter  IN PLS_INTEGER DEFAULT 20
) AS
  v_t0  PLS_INTEGER;
  v_t1  PLS_INTEGER;
  v_cnt NUMBER;
BEGIN
  EXECUTE IMMEDIATE p_sql INTO v_cnt;  -- warm-up: 解析与 buffer cache 预热
  v_t0 := DBMS_UTILITY.GET_TIME;       -- 单位：1/100 秒
  FOR i IN 1 .. p_iter LOOP
    EXECUTE IMMEDIATE p_sql INTO v_cnt;
  END LOOP;
  v_t1 := DBMS_UTILITY.GET_TIME;
  DBMS_OUTPUT.PUT_LINE(RPAD(p_label, 48) || ' rows=' || RPAD(v_cnt, 8) ||
    ' avg=' || TO_CHAR(ROUND((v_t1 - v_t0) / 100.0 / p_iter, 3), '9990.000') || ' ms/call');
END;
/
SHOW ERRORS

PROMPT === 6. 统计信息与验证 ===
BEGIN
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_CUSTOMERS');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_PRODUCTS');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_INVENTORY');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_ORDERS');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_ORDER_ITEMS');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_SALES');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_SALES_PART', granularity => 'ALL');
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'DEMO_PRICE_HISTORY');
END;
/

SELECT 'customers' AS tbl, COUNT(*) AS rows_cnt FROM demo_customers
UNION ALL SELECT 'products',   COUNT(*) FROM demo_products
UNION ALL SELECT 'orders',     COUNT(*) FROM demo_orders
UNION ALL SELECT 'order_items',COUNT(*) FROM demo_order_items
UNION ALL SELECT 'sales',      COUNT(*) FROM demo_sales
UNION ALL SELECT 'sales_part', COUNT(*) FROM demo_sales_part
UNION ALL SELECT 'price_hist', COUNT(*) FROM demo_price_history
UNION ALL SELECT 'today_orders', COUNT(*) FROM demo_orders WHERE order_date >= TRUNC(SYSDATE);

SELECT COUNT(*) AS auto_created_partitions FROM user_tab_partitions WHERE table_name = 'DEMO_SALES_PART';

PROMPT === 7. 从内存游标缓存定位任意已执行 SQL 的 SQL_ID（可选）===
-- SELECT sql_id, child_number, executions,
--        ROUND(elapsed_time/1000000,3) AS elapsed_s, sql_text
-- FROM   v$sql
-- WHERE  parsing_schema_name = USER
--   AND  sql_text LIKE '%GATHER_PLAN_STATISTICS%'
-- ORDER  BY last_active_time DESC FETCH FIRST 10 ROWS ONLY;
-- 拿到 sql_id 后可随时回看真实计划：
-- SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&sql_id', NULL,
--          'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));

PROMPT === 环境准备完成。接下来按顺序运行 01 ~ 09 脚本。===
