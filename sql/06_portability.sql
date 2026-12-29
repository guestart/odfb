-- ============================================================================
-- 主题 06：Design for Portability（为可移植性而设计）
-- 文档要点：PL/SQL 并非为跨数据库厂商移植而设计，但在所有支持 Oracle 的 OS 上
--           行为一致、可被几乎所有语言调用；把数据逻辑封装进存储过程后，
--           表示层(UI)与应用逻辑可独立于数据逻辑迁移。
-- 场景：同一套订单逻辑，被 Python 前端、Java 前端、SQL*Plus 共同调用
-- ============================================================================
SET SERVEROUTPUT ON
SET LINESIZE 160

PROMPT === A. 可移植性边界：稳定 API 包把厂商相关的数据逻辑藏起来 ===
CREATE OR REPLACE PACKAGE demo_order_api AS
  -- 对外契约（稳定不变）：只用通用标量 / CLOB / REF CURSOR，不暴露 Oracle 专有类型
  FUNCTION create_order(p_cust_id IN NUMBER, p_prod_id IN NUMBER, p_qty IN NUMBER)
    RETURN NUMBER;
  FUNCTION get_order_json(p_order_id IN NUMBER) RETURN CLOB;
  PROCEDURE cancel_order(p_order_id IN NUMBER);
  FUNCTION list_customer_orders(p_cust_id IN NUMBER) RETURN SYS_REFCURSOR;
END demo_order_api;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY demo_order_api AS
  FUNCTION create_order(p_cust_id IN NUMBER, p_prod_id IN NUMBER, p_qty IN NUMBER)
    RETURN NUMBER IS
    v_avail  NUMBER;
    v_price  NUMBER;
    v_region VARCHAR2(20);
    v_id     NUMBER;
  BEGIN
    -- 以下均为 Oracle 特定实现：FOR UPDATE / SYSDATE / SEQUENCE
    -- 它们被完全封装在包体内，UI 与调用方无需感知
    SELECT qty_available INTO v_avail FROM demo_inventory
     WHERE prod_id = p_prod_id FOR UPDATE;
    IF v_avail < p_qty THEN
      RAISE_APPLICATION_ERROR(-20061, 'Insufficient stock');
    END IF;

    SELECT region INTO v_region FROM demo_customers WHERE cust_id = p_cust_id;
    SELECT list_price INTO v_price FROM demo_products WHERE prod_id = p_prod_id;
    v_id := demo_order_seq.NEXTVAL;

    INSERT INTO demo_orders (order_id, cust_id, order_date, status, channel, amount, region)
    VALUES (v_id, p_cust_id, SYSDATE, 'NEW', 'WEB', ROUND(v_price * p_qty, 2), v_region);
    INSERT INTO demo_order_items (order_id, prod_id, qty, unit_price)
    VALUES (v_id, p_prod_id, p_qty, v_price);
    UPDATE demo_inventory SET qty_available = qty_available - p_qty
     WHERE prod_id = p_prod_id;
    RETURN v_id;
  END;

  FUNCTION get_order_json(p_order_id IN NUMBER) RETURN CLOB IS
    v_json CLOB;
  BEGIN
    SELECT JSON_OBJECT(
             'orderId' VALUE o.order_id,
             'status'  VALUE o.status,
             'amount'  VALUE o.amount,
             'date'    VALUE TO_CHAR(o.order_date, 'YYYY-MM-DD'),
             'items'   VALUE (SELECT JSON_ARRAYAGG(
                                      JSON_OBJECT('prodId' VALUE i.prod_id,
                                                  'qty'    VALUE i.qty,
                                                  'price'  VALUE i.unit_price))
                                FROM demo_order_items i WHERE i.order_id = o.order_id)
           )
      INTO v_json
      FROM demo_orders o WHERE o.order_id = p_order_id;
    RETURN v_json;
  END;

  PROCEDURE cancel_order(p_order_id IN NUMBER) IS
    v_status VARCHAR2(15);
  BEGIN
    SELECT status INTO v_status FROM demo_orders
     WHERE order_id = p_order_id FOR UPDATE;
    IF v_status NOT IN ('NEW', 'PAID') THEN
      RAISE_APPLICATION_ERROR(-20062, 'Order cannot be cancelled: ' || v_status);
    END IF;

    FOR r IN (SELECT prod_id, qty FROM demo_order_items WHERE order_id = p_order_id) LOOP
      UPDATE demo_inventory SET qty_available = qty_available + r.qty
       WHERE prod_id = r.prod_id;
    END LOOP;
    UPDATE demo_orders SET status = 'CANCELLED' WHERE order_id = p_order_id;
  END;

  FUNCTION list_customer_orders(p_cust_id IN NUMBER) RETURN SYS_REFCURSOR IS
    rc SYS_REFCURSOR;
  BEGIN
    OPEN rc FOR
      SELECT order_id, order_date, status, amount
      FROM   demo_orders
      WHERE  cust_id = p_cust_id
      ORDER  BY order_date DESC
      FETCH FIRST 20 ROWS ONLY;     -- ANSI SQL:2008 标准语法
    RETURN rc;
  END;
END demo_order_api;
/
SHOW ERRORS

DECLARE
  v_id   NUMBER;
  v_json CLOB;
BEGIN
  v_id := demo_order_api.create_order(7, 1, 3);
  v_json := demo_order_api.get_order_json(v_id);
  DBMS_OUTPUT.PUT_LINE('created order ' || v_id || ' => ' || v_json);
  demo_order_api.cancel_order(v_id);
  DBMS_OUTPUT.PUT_LINE('cancelled => ' || demo_order_api.get_order_json(v_id));
END;
/
COMMIT;

PROMPT === B. 跨操作系统 / 跨语言一致性验证 ===
-- PL/SQL 在 Linux / Windows / macOS / AIX 上由同一数据库内核执行，行为一致
SELECT banner FROM v$version WHERE ROWNUM <= 2;
SELECT value AS compatible_parameter FROM v$parameter WHERE name = 'compatible';
-- 几乎所有语言都能调用同一 API：
--   * Python  (python-oracledb thin)：见 clients/python_client.py
--   * Java    (JDBC CallableStatement)：见 clients/JavaClient.java
--   * Node.js / Go / .NET / C：同样调用 demo_order_api 包

PROMPT === C. 标准 SQL vs 厂商专有 SQL：把可迁移性留在边界层 ===
-- 标准 SQL（各数据库更易迁移）
SELECT COALESCE(NULL, 'DEFAULT') AS std_default,
       EXTRACT(YEAR FROM SYSDATE) AS std_year
FROM   dual
FETCH FIRST 1 ROW ONLY;

-- Oracle 专有等效写法（留在存储过程内部，享受最优实现）
SELECT NVL(NULL, 'DEFAULT') AS ora_default,
       TO_CHAR(SYSDATE, 'YYYY') AS ora_year
FROM   dual
WHERE  ROWNUM <= 1;

PROMPT === D. 文件系统路径也可移植：用 DIRECTORY 对象而非硬编码路径 ===
-- DBA 执行一次（不同 OS 改目录路径即可，应用代码不变）：
--   CREATE OR REPLACE DIRECTORY demo_export_dir AS '/u01/app/oracle/exports';  -- Linux
--   CREATE OR REPLACE DIRECTORY demo_export_dir AS 'C:\oracle\exports';        -- Windows
-- 应用代码跨平台一致：
--   DECLARE f UTL_FILE.FILE_TYPE;
--   BEGIN f := UTL_FILE.FOPEN('DEMO_EXPORT_DIR', 'orders.csv', 'W'); ... END;
SELECT directory_name, directory_path FROM all_directories WHERE ROWNUM <= 10;

PROMPT === 可移植性设计清单 ===
PROMPT 1. 明确区分「可移植的 UI/应用逻辑」与「针对本库优化的数据逻辑」；
PROMPT 2. 用稳定的存储过程/API 包隔离厂商特性，对外输出标量、JSON、游标；
PROMPT 3. 边界层优先使用 ANSI SQL（FETCH FIRST / COALESCE / EXTRACT）；
PROMPT 4. 文件路径用 DIRECTORY 对象，字符/时间处理用 NLS 参数而非 OS 依赖；
PROMPT 5. 如实评估：PL/SQL 可跨 OS 与语言移植，但不保证跨数据库厂商直接移植。
