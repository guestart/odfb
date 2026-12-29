-- ============================================================================
-- 主题 03：Design for Extensibility（为可扩展性而设计）
-- 文档要点：以最小改动容纳未来增长；四大机制：
--           Data Cartridges / External Procedures / 用户自定义函数与聚合函数 /
--           对象关系特性（ADT）。并区分「可扩展性」与「前向兼容」。
-- ============================================================================
SET SERVEROUTPUT ON
SET LINESIZE 160

PROMPT === A. 概念对照：前向兼容 (Forward Compatible) vs 可扩展 (Extensible) ===
-- 文档例子：早期版本只处理文本，新版本同时处理文本和图形
--   * 前向兼容：旧版能接收含图形的新数据，忽略图形、只处理文本（无需升级）
--   * 可扩展  ：旧版可以通过升级，变得也能处理图形（改动小即扩展性好）
--
-- 落到本场景：v1 订单 JSON 只认识 $.sku；v2 新增 $.bundle / $.gift
SELECT cust_id,
       JSON_VALUE(payload, '$.sku' RETURNING VARCHAR2(30))   AS sku,
       JSON_VALUE(payload, '$.bundle' RETURNING VARCHAR2(30)) AS bundle_v2_ignored_by_v1
FROM   demo_customers
WHERE  MOD(cust_id, 5) = 0 AND ROWNUM <= 5;
-- 上面这条 v1 查询完全不报错、结果正确 => 前向兼容

-- 可扩展：新增业务字段/规则时，不重写既有表与 SQL
ALTER TABLE demo_customers ADD (loyalty_points NUMBER DEFAULT 0 NOT NULL);
CREATE INDEX demo_ix_cust_loyalty ON demo_customers(loyalty_points);
-- 既有查询无需改动即可继续运行 => 可扩展

PROMPT === B. 对象关系特性：ADT 规格(spec)与实现(body)分离 ===
-- 直接使用编译器为属性隐式生成的 (amount, currency) 构造器；若再声明同签名的自定义构造器，
-- 调用 demo_money_t(x, y) 时会产生 PLS-00307 歧义。
CREATE OR REPLACE TYPE demo_money_t AS OBJECT (
  amount     NUMBER(12,2),
  currency   VARCHAR2(3),
  MEMBER FUNCTION convert_to(p_target VARCHAR2) RETURN demo_money_t,
  MEMBER FUNCTION format RETURN VARCHAR2
);
/

CREATE OR REPLACE TYPE BODY demo_money_t IS
  MEMBER FUNCTION convert_to(p_target VARCHAR2) RETURN demo_money_t IS
    v_rate NUMBER;
  BEGIN
    IF self.currency = p_target THEN
      v_rate := 1;
    ELSIF self.currency = 'USD' AND p_target = 'CNY' THEN
      v_rate := 7.20;                       -- v1 汇率
    ELSIF self.currency = 'CNY' AND p_target = 'USD' THEN
      v_rate := 1 / 7.20;
    ELSE
      RAISE_APPLICATION_ERROR(-20031, 'Unsupported currency conversion');
    END IF;
    RETURN demo_money_t(ROUND(self.amount * v_rate, 2), p_target);
  END;

  MEMBER FUNCTION format RETURN VARCHAR2 IS
  BEGIN
    RETURN self.currency || ' ' || TO_CHAR(self.amount, 'FM999G999G990D00');
  END;
END;
/
SHOW ERRORS

CREATE TABLE demo_products_ext (
  prod_id    NUMBER(6) PRIMARY KEY,
  prod_name  VARCHAR2(80) NOT NULL,
  list_price demo_money_t
);
INSERT INTO demo_products_ext (prod_id, prod_name, list_price)
SELECT prod_id, prod_name, demo_money_t(list_price, 'USD') FROM demo_products;
COMMIT;

-- 调用方 SQL（保持不变）：SQL 中列对象方法用「表别名 + 方法名()」调用
SELECT p.prod_id, p.list_price.format() AS usd_price,
       p.list_price.convert_to('CNY').format() AS cny_money
FROM   demo_products_ext p
WHERE  p.prod_id <= 5;

PROMPT -- 扩展 1：只替换 TYPE BODY（v1 汇率 7.20 -> v2 汇率 7.05），spec 与所有调用方不变
CREATE OR REPLACE TYPE BODY demo_money_t IS
  MEMBER FUNCTION convert_to(p_target VARCHAR2) RETURN demo_money_t IS
    v_rate NUMBER;
  BEGIN
    IF self.currency = p_target THEN
      v_rate := 1;
    ELSIF self.currency = 'USD' AND p_target = 'CNY' THEN
      v_rate := 7.05;                       -- v2 新汇率，仅实现变化
    ELSIF self.currency = 'CNY' AND p_target = 'USD' THEN
      v_rate := 1 / 7.05;
    ELSE
      RAISE_APPLICATION_ERROR(-20031, 'Unsupported currency conversion');
    END IF;
    RETURN demo_money_t(ROUND(self.amount * v_rate, 2), p_target);
  END;

  MEMBER FUNCTION format RETURN VARCHAR2 IS
  BEGIN
    RETURN self.currency || ' ' || TO_CHAR(self.amount, 'FM999G999G990D00');
  END;
END;
/
SHOW ERRORS

SELECT p.prod_id,
       p.list_price.convert_to('CNY').format() AS cny_after_upgrade
FROM   demo_products_ext p
WHERE  p.prod_id <= 5;

PROMPT -- 扩展 2：用 ALTER TYPE ... ADD MEMBER FUNCTION 为 ADT 增加新方法
PROMPT -- 旧方法签名、既有表列与所有调用方 SQL 均不受影响
ALTER TYPE demo_money_t
  ADD MEMBER FUNCTION with_tax(p_rate NUMBER) RETURN demo_money_t
  CASCADE;

CREATE OR REPLACE TYPE BODY demo_money_t IS
  MEMBER FUNCTION convert_to(p_target VARCHAR2) RETURN demo_money_t IS
    v_rate NUMBER;
  BEGIN
    IF self.currency = p_target THEN v_rate := 1;
    ELSIF self.currency = 'USD' AND p_target = 'CNY' THEN v_rate := 7.05;
    ELSIF self.currency = 'CNY' AND p_target = 'USD' THEN v_rate := 1 / 7.05;
    ELSE RAISE_APPLICATION_ERROR(-20031, 'Unsupported currency conversion');
    END IF;
    RETURN demo_money_t(ROUND(self.amount * v_rate, 2), p_target);
  END;
  MEMBER FUNCTION format RETURN VARCHAR2 IS
  BEGIN
    RETURN self.currency || ' ' || TO_CHAR(self.amount, 'FM999G999G990D00');
  END;
  MEMBER FUNCTION with_tax(p_rate NUMBER) RETURN demo_money_t IS
  BEGIN
    RETURN demo_money_t(ROUND(self.amount * (1 + p_rate), 2), self.currency);
  END;
END;
/
SHOW ERRORS

-- ADD MEMBER ... CASCADE 后，显式升级依赖该类型的表，使数据与元数据同步到最新类型版本
ALTER TABLE demo_products_ext UPGRADE INCLUDING DATA;

SELECT p.prod_id, p.list_price.format() AS usd,
       p.list_price.with_tax(0.13).format() AS usd_with_tax
FROM   demo_products_ext p WHERE p.prod_id <= 5;

PROMPT === C. 用户自定义 SQL 函数（UDF）：只改实现，不改调用方 SQL ===
CREATE OR REPLACE FUNCTION demo_discount (p_tier IN VARCHAR2, p_amount IN NUMBER)
RETURN NUMBER DETERMINISTIC
IS
BEGIN
  -- v1：仅 SILVER / GOLD 有折扣
  RETURN CASE p_tier
           WHEN 'GOLD'   THEN ROUND(p_amount * 0.90, 2)
           WHEN 'SILVER' THEN ROUND(p_amount * 0.95, 2)
           ELSE p_amount
         END;
END;
/
SHOW ERRORS

SELECT c.tier, COUNT(*), ROUND(SUM(demo_discount(c.tier, o.amount)), 2) AS v1_payable
FROM   (SELECT cust_id, amount FROM demo_orders WHERE ROWNUM <= 200) o
JOIN   demo_customers c ON c.cust_id = o.cust_id
GROUP  BY c.tier ORDER BY c.tier;

-- 升级：新增 VIP 20% 折扣；函数签名不变，所有既有 SQL 自动获得新规则
CREATE OR REPLACE FUNCTION demo_discount (p_tier IN VARCHAR2, p_amount IN NUMBER)
RETURN NUMBER DETERMINISTIC
IS
BEGIN
  RETURN CASE p_tier
           WHEN 'VIP'    THEN ROUND(p_amount * 0.80, 2)   -- v2 新增
           WHEN 'GOLD'   THEN ROUND(p_amount * 0.90, 2)
           WHEN 'SILVER' THEN ROUND(p_amount * 0.95, 2)
           ELSE p_amount
         END;
END;
/
SHOW ERRORS

SELECT c.tier, COUNT(*), ROUND(SUM(demo_discount(c.tier, o.amount)), 2) AS v2_payable
FROM   (SELECT cust_id, amount FROM demo_orders WHERE ROWNUM <= 200) o
JOIN   demo_customers c ON c.cust_id = o.cust_id
GROUP  BY c.tier ORDER BY c.tier;

PROMPT === D. 用户自定义聚合函数（ODCIAggregate 接口）：扩展 SQL 聚合能力 ===
CREATE OR REPLACE TYPE demo_num_tab AS TABLE OF NUMBER;
/

CREATE OR REPLACE TYPE demo_median_impl AS OBJECT (
  vals demo_num_tab,
  STATIC FUNCTION ODCIAggregateInitialize(sctx IN OUT demo_median_impl) RETURN NUMBER,
  MEMBER FUNCTION ODCIAggregateIterate(self IN OUT demo_median_impl, value IN NUMBER) RETURN NUMBER,
  MEMBER FUNCTION ODCIAggregateMerge(self IN OUT demo_median_impl, ctx2 IN demo_median_impl) RETURN NUMBER,
  MEMBER FUNCTION ODCIAggregateTerminate(self IN demo_median_impl,
                                         returnValue OUT NUMBER, flags IN NUMBER) RETURN NUMBER
);
/

CREATE OR REPLACE TYPE BODY demo_median_impl IS
  STATIC FUNCTION ODCIAggregateInitialize(sctx IN OUT demo_median_impl) RETURN NUMBER IS
  BEGIN
    sctx := demo_median_impl(demo_num_tab());
    RETURN ODCIConst.Success;
  END;

  MEMBER FUNCTION ODCIAggregateIterate(self IN OUT demo_median_impl, value IN NUMBER) RETURN NUMBER IS
  BEGIN
    IF value IS NOT NULL THEN
      self.vals.EXTEND;
      self.vals(self.vals.LAST) := value;
    END IF;
    RETURN ODCIConst.Success;
  END;

  MEMBER FUNCTION ODCIAggregateMerge(self IN OUT demo_median_impl, ctx2 IN demo_median_impl)
    RETURN NUMBER IS
  BEGIN
    IF ctx2.vals IS NOT NULL THEN
      FOR i IN 1 .. ctx2.vals.COUNT LOOP
        self.vals.EXTEND;
        self.vals(self.vals.LAST) := ctx2.vals(i);
      END LOOP;
    END IF;
    RETURN ODCIConst.Success;
  END;

  MEMBER FUNCTION ODCIAggregateTerminate(self IN demo_median_impl,
      returnValue OUT NUMBER, flags IN NUMBER) RETURN NUMBER IS
    l_vals demo_num_tab := self.vals;
  BEGIN
    IF l_vals IS NULL OR l_vals.COUNT = 0 THEN
      returnValue := NULL;
    ELSE
      SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY COLUMN_VALUE)
        INTO returnValue FROM TABLE(l_vals);
    END IF;
    RETURN ODCIConst.Success;
  END;
END;
/
SHOW ERRORS

CREATE OR REPLACE FUNCTION demo_median(p_value IN NUMBER) RETURN NUMBER
PARALLEL_ENABLE AGGREGATE USING demo_median_impl;
/
SHOW ERRORS

-- 像内置聚合函数一样使用，也可作为解析函数（ODCIAggregate 框架的威力）
SELECT region, COUNT(*) AS n, ROUND(AVG(amount), 2) AS avg_amt,
       ROUND(demo_median(amount), 2) AS median_amt
FROM   (SELECT region, amount FROM demo_sales WHERE ROWNUM <= 5000)
GROUP  BY region ORDER BY region;

PROMPT === E. Data Cartridges：Oracle Text 域索引插件（CTXSYS.CONTEXT）===
-- Oracle Text 是随数据库交付的「数据盒式扩展」：自定义索引类型 + 查询优化器集成
-- 需要 Oracle Text 组件与 CTXSYS.CONTEXT 执行权限
CREATE INDEX demo_ix_products_desc
  ON demo_products(prod_desc)
  INDEXTYPE IS CTXSYS.CONTEXT;
-- DML 后同步索引：EXEC CTXSYS.CTX_DDL.SYNC_INDEX('DEMO_IX_PRODUCTS_DESC');

SELECT prod_id, prod_name, ROUND(SCORE(1), 2) AS relevance
FROM   demo_products
WHERE  CONTAINS(prod_desc, 'waterproof AND hiking', 1) > 0
ORDER  BY SCORE(1) DESC;

SELECT /*+ GATHER_PLAN_STATISTICS */ prod_id
FROM   demo_products WHERE CONTAINS(prod_desc, 'waterproof AND hiking') > 0;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
  NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- 预期：DOMAIN INDEX DEMO_IX_PRODUCTS_DESC（真实执行中优化器识别自定义索引）

PROMPT === F. External Procedures：见 03_extproc_optional/README.md ===
PROMPT 外部过程把「调用规范(call spec)」与「实现体(C 共享库)」彻底分离：
PROMPT 升级算法只需重新编译 .so 并替换库文件，SQL 调用方零改动。

PROMPT === 可扩展清单 ===
PROMPT 1. 尽早预留扩展点（ADT、UDF、域索引、外部过程），即使首版未全部启用；
PROMPT 2. 保持调用规范（签名/契约）稳定，只在实现体中演进；
PROMPT 3. 区分前向兼容（旧版忽略新数据）与可扩展性（旧版可低成本升级）。
