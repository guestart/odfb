-- ============================================================================
-- 清理脚本：移除本 Demo 套件在当前 schema 下创建的全部对象
-- 运行：SQL> @99_cleanup.sql
-- 注意：不会删除 00_setup.sql 顶部注释中由 DBA 创建的用户、角色授权、
--       服务、Flashback Archive、Directory、Library 等系统级对象。
-- ============================================================================
SET SERVEROUTPUT ON

DECLARE
  PROCEDURE drop_quiet(p_sql IN VARCHAR2, p_label IN VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    DBMS_OUTPUT.PUT_LINE('DROPPED  : ' || p_label);
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE NOT IN (-942, -4043, -2289, -408, -955, -20001) THEN
      DBMS_OUTPUT.PUT_LINE('SKIPPED  : ' || p_label || ' (' || SQLERRM || ')');
    END IF;
  END;
BEGIN
  BEGIN EXECUTE IMMEDIATE 'BEGIN DBMS_RLS.DROP_POLICY(USER, ''DEMO_ORDERS'', ''DEMO_VPD_REGION''); END;'
    ; EXCEPTION WHEN OTHERS THEN NULL; END;
  BEGIN EXECUTE IMMEDIATE 'BEGIN DBMS_REDACT.DROP_POLICY(USER, ''DEMO_CUSTOMERS'', ''DEMO_REDACT_ID''); END;'
    ; EXCEPTION WHEN OTHERS THEN NULL; END;
  BEGIN EXECUTE IMMEDIATE 'BEGIN DBMS_ERRLOG.DROP_ERROR_LOG(''DEMO_INVENTORY''); END;'
    ; EXCEPTION WHEN OTHERS THEN NULL; END;

  drop_quiet('DROP MATERIALIZED VIEW demo_sales_mv PURGE', 'MATERIALIZED VIEW demo_sales_mv');
  FOR r IN (SELECT log_table FROM user_mview_logs WHERE master = 'DEMO_SALES') LOOP
    drop_quiet('DROP TABLE ' || DBMS_ASSERT.SIMPLE_SQL_NAME(r.log_table) || ' PURGE',
               'MV LOG ' || r.log_table);
  END LOOP;

  FOR pass IN 1 .. 4 LOOP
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
                      WHEN r.typ = 'TYPE'  THEN ' FORCE' END,
                 r.typ || ' ' || r.nm);
    END LOOP;
  END LOOP;

  FOR r IN (SELECT role FROM user_roles WHERE role LIKE 'DEMO_%') LOOP
    drop_quiet('DROP ROLE ' || DBMS_ASSERT.SIMPLE_SQL_NAME(r.role), 'ROLE ' || r.role);
  END LOOP;
END;
/

SELECT COUNT(*) AS remaining_demo_objects FROM user_objects WHERE object_name LIKE 'DEMO_%';
