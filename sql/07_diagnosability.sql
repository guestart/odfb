-- ============================================================================
-- 主题 07：Design for Diagnosability（为可诊断性而设计）
-- 文档要点：故障可诊断性基础设施用于预防/检测/诊断/解决问题；
--           ADR（自动诊断资料库）位于数据库之外，物理库不可用时仍可访问
--           alert log、trace、Health Monitor 报告。
-- 场景：应用埋点 -> SQL Trace -> ADR/TKPROF -> DML 错误日志 -> 健康巡检打包
-- ============================================================================
SET SERVEROUTPUT ON
SET LINESIZE 180

PROMPT === A. 应用埋点：把慢 SQL 归属到具体模块与动作 ===
CREATE OR REPLACE PROCEDURE demo_report_slow(p_region IN VARCHAR2) AS
  v_cnt NUMBER;
BEGIN
  DBMS_APPLICATION_INFO.SET_CLIENT_INFO('demo-web-01');
  DBMS_APPLICATION_INFO.SET_MODULE('DEMO_REPORT', 'DAILY_SALES_BY_REGION');
  SELECT COUNT(*) INTO v_cnt FROM demo_sales_part WHERE region = p_region;
  DBMS_APPLICATION_INFO.SET_ACTION('DONE');
  DBMS_OUTPUT.PUT_LINE('rows=' || v_cnt || ' for region=' || p_region);
END;
/
SHOW ERRORS

EXEC demo_report_slow('EAST');

-- 运维可立即定位「哪个模块/动作正在跑什么 SQL」（需 V_$SESSION / V_$SQL 读权限）
BEGIN
  FOR r IN (SELECT sid, username, module, action, client_info, status
              FROM v$session WHERE module LIKE 'DEMO_%') LOOP
    DBMS_OUTPUT.PUT_LINE('SESSION: sid=' || r.sid || ' module=' || r.module ||
                         ' action=' || r.action || ' client=' || r.client_info);
  END LOOP;
  FOR r IN (SELECT sql_id, module, action, executions,
                   ROUND(elapsed_time/1000000, 3) AS elapsed_s
              FROM v$sql WHERE module = 'DEMO_REPORT'
             ORDER BY last_active_time DESC FETCH FIRST 5 ROWS ONLY) LOOP
    DBMS_OUTPUT.PUT_LINE('SQL: sql_id=' || r.sql_id || ' action=' || r.action ||
                         ' execs=' || r.executions || ' elapsed_s=' || r.elapsed_s);
  END LOOP;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('SKIPPED: 无 V$SESSION/V$SQL 访问权限(' || SQLERRM || ')');
END;
/

PROMPT === B. 有标号的 SQL Trace + ADR（自己会话即可，无需 DBA）===
ALTER SESSION SET TRACEFILE_IDENTIFIER = 'DEMO26_SLOW_REPORT';
BEGIN
  DBMS_SESSION.SESSION_TRACE_ENABLE(waits => TRUE, binds => TRUE,
                                    plan_stat => 'ALL_EXECUTIONS');
END;
/
EXEC demo_report_slow('WEST');
EXEC demo_report_slow('NORTH');
BEGIN
  DBMS_SESSION.SESSION_TRACE_DISABLE();
END;
/

-- ADR 在数据库之外，即使实例宕机也能从 OS 读取 trace / alert log
-- Autonomous Database 无 OS 访问，v$diag_info / ADRCI / TKPROF 不可用（见下方注释）
BEGIN
  FOR r IN (SELECT name, value FROM v$diag_info
             WHERE name IN ('Diag Trace', 'Default Trace File')) LOOP
    DBMS_OUTPUT.PUT_LINE('ADR ' || r.name || ' = ' || r.value);
  END LOOP;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('SKIPPED: ADR/Trace 文件不可访问(' || SQLERRM ||
                       ')，ADB 托管环境不开放 OS 与 ADRCI；可使用 DBMS_MONITOR + OCI 日志');
END;
/
-- 若缺少 v$diag_info 权限，在数据库服务器 OS 上执行：
--   adrci home=<ORACLE_BASE>/diag/rdbms/<DB_NAME>/<INSTANCE_NAME>
--   ADRCI> show tracefile DEMO26_SLOW_REPORT
--   ADRCI> show alert -tail 50
--   tkprof <tracefile>.trc demo26_report.prf sys=no waits=yes sort=exeela,fchela
--   ADRCI> ips pack incident        -- 打包诊断证据提交 Oracle Support

PROMPT === C. DML 错误日志：批量加载不中断，且留下结构化错误证据 ===
BEGIN
  DBMS_ERRLOG.CREATE_ERROR_LOG(
    dml_table_name     => 'DEMO_INVENTORY',
    err_log_table_name => 'ERR$_DEMO_INVENTORY',
    skip_unsupported   => TRUE
  );
END;
/

-- 两行都违规（999 无对应商品 -> FK；101 已存在 -> PK；-5 -> CHECK 之一）
-- 不加 LOG ERRORS 时整条 INSERT 会直接 ORA-00001 回滚；加了之后错误被逐行记录
INSERT /*+ APPEND */ INTO demo_inventory (prod_id, qty_available)
SELECT 999, 10 FROM dual UNION ALL
SELECT 101, -5 FROM dual
LOG ERRORS INTO err$_demo_inventory ('DEMO_IMPORT_2026') REJECT LIMIT UNLIMITED;
COMMIT;

SELECT ora_err_number$, ora_err_tag$, prod_id, qty_available,
       SUBSTR(ora_err_mesg$, 1, 90) AS err_msg
FROM   err$_demo_inventory
ORDER  BY ora_err_number$;
-- 预期：2 条记录（ORA-02291 外键违规 / ORA-00001 或 ORA-02290 约束违规），TAG='DEMO_IMPORT_2026'

PROMPT === D. 主动巡检与诊断包（应用级，当前 schema 可运行）===
CREATE OR REPLACE PROCEDURE demo_collect_diagnostics AS
  v_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_cnt FROM err$_demo_inventory;

  INSERT INTO demo_health_log(check_name, severity, finding)
  SELECT 'DIAG_INVALID_OBJECTS',
         CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'CRITICAL' END,
         'invalid objects=' || COUNT(*)
  FROM   user_objects WHERE status = 'INVALID';

  INSERT INTO demo_health_log(check_name, severity, finding)
  SELECT 'DIAG_DML_ERRORS_LAST_HOUR',
         CASE WHEN v_cnt = 0 THEN 'OK' ELSE 'WARN' END,
         'logged DML errors=' || v_cnt || ', error codes=' ||
         (SELECT LISTAGG(err_no, ',') WITHIN GROUP (ORDER BY err_no)
            FROM (SELECT DISTINCT ora_err_number$ AS err_no FROM err$_demo_inventory))
  FROM   dual;

  INSERT INTO demo_health_log(check_name, severity, finding)
  SELECT 'DIAG_MODULE_INFO',
         'INFO',
         'module=' || NVL(SYS_CONTEXT('USERENV','MODULE'), 'NONE') ||
         ', action=' || NVL(SYS_CONTEXT('USERENV','ACTION'), 'NONE')
  FROM   dual;

  COMMIT;
END;
/
SHOW ERRORS

EXEC demo_collect_diagnostics;
SELECT check_name, severity, finding
FROM   demo_health_log
ORDER  BY log_id DESC
FETCH FIRST 6 ROWS ONLY;

PROMPT === E. 数据库级诊断（DBA：Health Monitor / ADRCI）===
-- EXEC DBMS_HM.RUN_CHECK('DB Structure Integrity Check', 'DEMO_HM_RUN', timeout => 120);
-- SET LONG 100000
-- SELECT DBMS_HM.GET_RUN_REPORT('DEMO_HM_RUN') FROM DUAL;
-- SELECT name, check_name, status, num_incident FROM v$hm_run ORDER BY run_id DESC;
--
-- ADRCI 常用命令（数据库服务器 OS，库关闭时也可用）：
--   adrci
--   ADRCI> show homes
--   ADRCI> set homepath diag/rdbms/orcl/orcl
--   ADRCI> show alert -tail 100
--   ADRCI> show incident
--   ADRCI> show tracefile -rt
--   ADRCI> ips pack incident <incident_id> in /tmp/demo_diag

PROMPT === 可诊断性设计清单 ===
PROMPT 1. 每个业务入口设置 MODULE / ACTION / CLIENT_INFO；
PROMPT 2. 关键慢路径可加 TRACEFILE_IDENTIFIER 开启含 waits+binds 的 SQL Trace；
PROMPT 3. 批量 DML 使用 LOG ERRORS，把「坏数据」变成可查询的诊断证据；
PROMPT 4. 定时巡检无效对象、约束、索引与错误日志，主动发现问题；
PROMPT 5. 理解 ADR 位于库外：宕机时仍能取 alert log / trace / HM 报告给 Oracle Support。
