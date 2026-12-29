-- ============================================================================
-- 主题 03 附加：External Procedures（外部过程）调用规范 vs 实现体分离
-- 前置条件（DBA 执行）：
--   1. 在数据库服务器 OS 上编译 C 共享库（见 README.md），oracle 用户可读可执行
--   2. GRANT CREATE LIBRARY TO demo26;
--   3. listener.ora 中保留 extproc 服务（Oracle 默认安装通常已配置）
-- 注意：CREATE LIBRARY 的路径必须是数据库服务器上的绝对 OS 路径，
--       不支持 $ORACLE_HOME 环境变量，请把下面的路径改成你真实的 $ORACLE_HOME。
-- 运行：@install.sql
-- ============================================================================
SET SERVEROUTPUT ON

CREATE OR REPLACE LIBRARY demo_ext_lib AS
  '/u01/app/oracle/product/26.0.0/dbhome_1/lib/demo_extproc.so';
/
SHOW ERRORS

CREATE OR REPLACE PROCEDURE demo_price_calc_ext (
  p_amount IN  NUMBER,
  p_tier   IN  NUMBER,
  p_result OUT NUMBER
) AS EXTERNAL
  NAME "demo_price_calc"
  LIBRARY demo_ext_lib
  LANGUAGE C
  WITH CONTEXT
  PARAMETERS (
    CONTEXT,
    p_amount DOUBLE,
    p_tier   INT,
    p_result DOUBLE OUT
  );
/
SHOW ERRORS

DECLARE
  v_out NUMBER;
BEGIN
  demo_price_calc_ext(1000, 3, v_out);
  DBMS_OUTPUT.PUT_LINE('VIP(1000)  => ' || v_out || '  (v1 预期 800)');
  demo_price_calc_ext(1000, 2, v_out);
  DBMS_OUTPUT.PUT_LINE('GOLD(1000) => ' || v_out || '  (预期 900)');
END;
/

-- 升级演示：把 demo_extproc.c 中 VIP 折扣由 0.20 改为 0.25，重新编译 .so，再执行：
--   DECLARE v_out NUMBER; BEGIN demo_price_calc_ext(1000, 3, v_out);
--     DBMS_OUTPUT.PUT_LINE(v_out); END;
-- 输出变为 750，而上述调用规范与所有调用方代码一字未改。
