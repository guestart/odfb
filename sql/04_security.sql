-- ============================================================================
-- 主题 04：Design for Security（为安全而设计）
-- 文档要点：安全策略与隐私保护；审计与问责；账户/口令/角色/权限生命周期；
--           在多种计算模型中安全地提供应用服务。
-- 场景：客服只能看本区订单、分析师看不到 PII、敏感列动态脱敏、访问全程可审计
-- ============================================================================
SET SERVEROUTPUT ON
SET LINESIZE 180

PROMPT === A. 最小权限与角色分层（创建用户需 CREATE USER 权限）===
-- DBA 一次性授权示例（若当前账号无 CREATE USER，可只执行角色与 GRANT/REVOKE 部分）
-- CREATE USER demo_clerk   IDENTIFIED BY "Clerk#2026";
-- CREATE USER demo_analyst IDENTIFIED BY "Analyst#2026";
-- GRANT CONNECT TO demo_clerk, demo_analyst;

CREATE ROLE demo_read_role;
CREATE ROLE demo_pii_role;
GRANT SELECT ON demo_products    TO demo_read_role;
GRANT SELECT ON demo_orders      TO demo_read_role;
GRANT SELECT ON demo_user_scope  TO demo_read_role;  -- VPD 谓词子查询需要
-- 列级最小权限：Oracle 的 SELECT 对象权限只能按整表/视图授予（列清单仅适用于
-- INSERT / UPDATE / REFERENCES），因此用「列投影视图 + 仅授予视图 SELECT」实现：
-- 客服角色看不到 PII 列，PII 角色只拿到敏感列（及关联键 cust_id）。
CREATE OR REPLACE VIEW demo_customers_read_v AS
SELECT cust_id, cust_name, email, tier, region, payload
FROM   demo_customers;

CREATE OR REPLACE VIEW demo_customers_pii_v AS
SELECT cust_id, id_card, phone
FROM   demo_customers;

GRANT SELECT ON demo_customers_read_v TO demo_read_role;
GRANT SELECT ON demo_customers_pii_v  TO demo_pii_role;

-- 账户生命周期：授予 -> 收紧 -> 到期/锁定
-- GRANT demo_read_role TO demo_clerk;
-- GRANT demo_pii_role  TO demo_analyst;
-- ALTER USER demo_clerk PASSWORD LIFE TIME UNLIMITED;  -- 仅示例，生产请使用配置文件
-- ALTER USER demo_clerk ACCOUNT LOCK;                   -- 离职/停用
-- ALTER USER demo_clerk ACCOUNT UNLOCK;

SELECT role, privilege, table_name, column_name
FROM   role_tab_privs
WHERE  role LIKE 'DEMO_%'
ORDER  BY role, table_name, column_name;

PROMPT === B. 注入防护：字符串拼接 vs 绑定变量（安全与扩展性的交汇点）===
CREATE OR REPLACE PROCEDURE demo_insecure_lookup (p_email IN VARCHAR2) AS
  v_sql VARCHAR2(1000);
  v_cnt NUMBER;
BEGIN
  v_sql := 'SELECT COUNT(*) FROM demo_customers WHERE email = ''' || p_email || '''';
  EXECUTE IMMEDIATE v_sql INTO v_cnt;
  DBMS_OUTPUT.PUT_LINE('拼接 SQL : ' || v_sql);
  DBMS_OUTPUT.PUT_LINE('返回行数 : ' || v_cnt);
END;
/
SHOW ERRORS

CREATE OR REPLACE PROCEDURE demo_secure_lookup (p_email IN VARCHAR2) AS
  v_cnt NUMBER;
BEGIN
  EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM demo_customers WHERE email = :b_email'
    INTO v_cnt USING p_email;
  DBMS_OUTPUT.PUT_LINE('绑定变量 : 匹配行数 = ' || v_cnt || '（输入被当作纯数据）');
END;
/
SHOW ERRORS

-- 预期 1 行
BEGIN demo_insecure_lookup('cust00001@shop26.example'); END;
/
-- 预期 2000 行：注入成功！
BEGIN demo_insecure_lookup('x'' OR ''1''=''1'); END;
/
-- 预期 1 行
BEGIN demo_secure_lookup('cust00001@shop26.example'); END;
/
-- 预期 0 行：注入被阻断
BEGIN demo_secure_lookup('x'' OR ''1''=''1'); END;
/

PROMPT === C. 行级安全（VPD / Fine-Grained Access Control）===
-- 映射登录用户 -> 可见区域（实际系统可来自 HR/LDAP/统一身份平台）
SELECT * FROM demo_user_scope;

CREATE OR REPLACE FUNCTION demo_vpd_orders (
  p_schema IN VARCHAR2, p_object IN VARCHAR2
) RETURN VARCHAR2 AS
BEGIN
  -- Oracle 会把该谓词自动追加到 demo_orders 的 SELECT/UPDATE/DELETE 之后
  RETURN 'region = NVL((SELECT region FROM demo_user_scope '
      || 'WHERE username = SYS_CONTEXT(''USERENV'',''SESSION_USER'')), ''__NONE__'')';
END;
/
SHOW ERRORS

-- 需要 EXECUTE ON DBMS_RLS 权限；动态调用以兼容 ADB/受限账号
BEGIN
  EXECUTE IMMEDIATE q'[
    BEGIN
      DBMS_RLS.ADD_POLICY(
        object_schema   => USER,
        object_name     => 'DEMO_ORDERS',
        policy_name     => 'DEMO_VPD_REGION',
        function_schema => USER,
        policy_function => 'DEMO_VPD_ORDERS',
        statement_types => 'SELECT, UPDATE, DELETE',
        update_check    => TRUE
      );
    END;]';
  DBMS_OUTPUT.PUT_LINE('VPD 策略已启用');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('SKIPPED: VPD/DBMS_RLS 不可用(' || SQLERRM || ')，请使用下方安全视图回退');
END;
/

-- 不同用户执行「完全相同」的 SQL，看到不同数据：
--   CONN demo_clerk/"Clerk#2026"@...
--   SELECT COUNT(*) FROM demo_orders;    --> 约 5000 行（仅 EAST）
--   CONN demo_analyst/"Analyst#2026"@...
--   SELECT COUNT(*) FROM demo_orders;    --> 约 5000 行（仅 WEST）
--   CONN demo26/"Demo#2026"@...
--   SELECT COUNT(*) FROM demo_orders;    --> 0 行（未登记用户默认不可见）
SELECT region, COUNT(*) FROM demo_orders GROUP BY region;  -- 当前用户视图

-- 无 DBMS_RLS 权限时的纯 schema 级替代：安全视图 + SYS_CONTEXT
CREATE OR REPLACE VIEW demo_orders_secure AS
SELECT o.* FROM demo_orders o
WHERE o.region = NVL((SELECT s.region FROM demo_user_scope s
                      WHERE s.username = SYS_CONTEXT('USERENV','SESSION_USER')), '__NONE__');
-- 把 SELECT ON demo_orders_secure 授予应用角色，回收基表权限即可

PROMPT === D. 列级动态脱敏（Data Redaction）===
-- 需要 EXECUTE ON DBMS_REDACT + ADMINISTER REDACTION POLICY；动态调用兼容 ADB
BEGIN
  EXECUTE IMMEDIATE q'[
    BEGIN
      DBMS_REDACT.ADD_POLICY(
        object_schema   => USER,
        object_name     => 'DEMO_CUSTOMERS',
        policy_name     => 'DEMO_REDACT_ID',
        column_name     => 'ID_CARD',
        function_type   => DBMS_REDACT.FULL,    -- 字符列返回单个空格
        expression      => 'SYS_CONTEXT(''USERENV'',''SESSION_USER'') <> ''DEMO26'''
      );
    END;]';
  DBMS_OUTPUT.PUT_LINE('Data Redaction 策略已启用');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('SKIPPED: Data Redaction/DBMS_REDACT 不可用(' || SQLERRM ||
                       ')，请使用下方脱敏视图回退');
END;
/
-- 以 demo_clerk 连接执行：
--   SELECT cust_id, '[' || id_card || ']' FROM demo_customers WHERE ROWNUM <= 3;
--   --> [ ]  （真实数据未改变，仅返回时脱敏）
-- 拥有 EXEMPT REDACTION POLICY 或政策表达式为 FALSE 的用户看到明文

-- 无 DBMS_REDACT 权限时的替代：脱敏视图 + 只授予视图权限
CREATE OR REPLACE VIEW demo_customers_masked AS
SELECT cust_id, cust_name, email, tier, region,
       CASE WHEN SYS_CONTEXT('USERENV','SESSION_USER') = 'DEMO26'
            THEN id_card ELSE '********' || SUBSTR(id_card, -4) END AS id_card,
       CASE WHEN SYS_CONTEXT('USERENV','SESSION_USER') = 'DEMO26'
            THEN phone   ELSE '138****' || SUBSTR(phone, -4) END AS phone,
       payload
FROM   demo_customers;

PROMPT === E. 统一审计与问责（19c / 26ai 均为 Unified Audit）===
-- 说明：传统 AUDIT_TRAIL / DBA_AUDIT_TRAIL 已废弃，必须使用统一审计策略。
-- 需要 AUDIT POLICY / AUDIT_VIEWER 权限；Autonomous Database 上
-- UNIFIED_AUDIT_TRAIL 的直接访问可能受服务策略限制，故此处做容错处理。
DECLARE
  v_cnt NUMBER;
BEGIN
  EXECUTE IMMEDIATE 'CREATE AUDIT POLICY demo_pii_audit ACTIONS SELECT ON demo_customers, UPDATE ON demo_customers';
  EXECUTE IMMEDIATE 'AUDIT POLICY demo_pii_audit';

  SELECT COUNT(*) INTO v_cnt FROM demo_customers WHERE ROWNUM <= 3;  -- 可控审计事件

  FOR r IN (
    SELECT event_timestamp, dbusername, action_name, object_name, return_code
    FROM   unified_audit_trail
    WHERE  object_name = 'DEMO_CUSTOMERS'
      AND  event_timestamp > SYSTIMESTAMP - INTERVAL '10' MINUTE
    ORDER  BY event_timestamp DESC FETCH FIRST 10 ROWS ONLY
  ) LOOP
    DBMS_OUTPUT.PUT_LINE('AUDIT: ' || TO_CHAR(r.event_timestamp, 'YYYY-MM-DD HH24:MI:SS') ||
      ' user=' || r.dbusername || ' action=' || r.action_name || ' rc=' || r.return_code);
  END LOOP;

  EXECUTE IMMEDIATE 'NOAUDIT POLICY demo_pii_audit';
  EXECUTE IMMEDIATE 'DROP AUDIT POLICY demo_pii_audit';
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('SKIPPED: 统一审计不可用/无权限(' || SQLERRM || ')');
  DBMS_OUTPUT.PUT_LINE('         ADB 受限时可使用 OCI Audit / DBTOOLS$MCP_LOG 或由管理员查询审计视图');
  BEGIN EXECUTE IMMEDIATE 'NOAUDIT POLICY demo_pii_audit'; EXCEPTION WHEN OTHERS THEN NULL; END;
  BEGIN EXECUTE IMMEDIATE 'DROP AUDIT POLICY demo_pii_audit'; EXCEPTION WHEN OTHERS THEN NULL; END;
END;
/

PROMPT === F. 静态数据加密（DBA 级，透明数据加密 TDE）===
-- 前提：已配置 keystore/wallet（ADMINISTER KEY MANAGEMENT）
-- CREATE TABLESPACE demo_secure_ts
--   DATAFILE '/u01/app/oracle/oradata/ORCL/pdb1/demo_secure.dbf' SIZE 100M
--   ENCRYPTION USING 'AES256' DEFAULT STORAGE (ENCRYPT);
-- SELECT tablespace_name, encrypted FROM v$encrypted_tablespaces;
-- CREATE TABLE demo_customers (...) TABLESPACE demo_secure_ts;
-- 另：网络传输加密在 sqlnet.ora 中配置 SQLNET.ENCRYPTION_SERVER = REQUIRED

PROMPT === G. 清理本 demo 的策略（避免影响后续主题）===
BEGIN
  BEGIN EXECUTE IMMEDIATE
    'BEGIN DBMS_RLS.DROP_POLICY(USER, ''DEMO_ORDERS'', ''DEMO_VPD_REGION''); END;'
    ; EXCEPTION WHEN OTHERS THEN NULL; END;
  BEGIN EXECUTE IMMEDIATE
    'BEGIN DBMS_REDACT.DROP_POLICY(USER, ''DEMO_CUSTOMERS'', ''DEMO_REDACT_ID''); END;'
    ; EXCEPTION WHEN OTHERS THEN NULL; END;
END;
/
-- 删除策略的 DDL 会使依赖 DEMO_CUSTOMERS 的视图暂时失效，立即重新编译以保持 schema 健康
ALTER VIEW demo_customers_masked COMPILE;
ALTER VIEW demo_customers_read_v COMPILE;
ALTER VIEW demo_customers_pii_v  COMPILE;

PROMPT === 安全设计清单 ===
PROMPT 1. 角色分层 + 最小权限，账户有创建/变更/终止的完整生命周期；
PROMPT 2. 所有动态 SQL 使用绑定变量，杜绝注入；
PROMPT 3. 行级（VPD/安全视图）+ 列级（Redaction/脱敏视图）双层防护；
PROMPT 4. 统一审计策略覆盖 PII 读写并留存问责证据；
PROMPT 5. 静态 TDE + 传输加密，密钥与数据分离管理。
