-- ============================================================================
-- 01..09 spool runner for the local Docker Oracle 19c container (SQLcl).
--
-- Normally invoked by tools/run_docker_19c.ps1 in silent mode (the runner
-- connects to demo26 itself and NLS_LANG is set by the PS1):
--   NLS_LANG=AMERICAN_AMERICA.AL32UTF8 \
--     /opt/oracle/product/19c/dbhome_1/bin/sql -S /nolog \
--     @/home/oracle/sql/run_01_09_spool.sql
--
-- SQL*Plus can also execute this file, but SQLcl 21.4 is preferred because
-- SQL*Plus truncates some long UTF-8 lines, turns some Chinese text into '?',
-- and does not accept `SELECT ...; -- trailing comment` lines used in 09.
--
-- Source scripts sql/01_performance.sql .. sql/09_special_scenarios.sql are
-- NOT modified by the runner. tools/run_docker_19c.ps1 generates temporary wrapped copies
-- under /home/oracle/sql/_wrapped_01_09/ that only add:
--   SET SERVEROUTPUT OFF   before each GATHER_PLAN_STATISTICS target SELECT
--   SET SERVEROUTPUT ON    after the paired DBMS_XPLAN.DISPLAY_CURSOR
-- This prevents DBMS_OUTPUT polling from overwriting the last SQL cursor
-- before DISPLAY_CURSOR(NULL, NULL, ...) reads the real plan.
--
-- Each script's complete SQLcl output is written to:
--   /home/oracle/results/<script name>.log
-- ============================================================================

SET ECHO OFF
SET FEEDBACK ON
SET HEADING ON
SET PAGESIZE 5000
SET LINESIZE 200
SET LONG 1000000
SET LONGCHUNKSIZE 1000000
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET DEFINE OFF
SET TIMING OFF
WHENEVER SQLERROR CONTINUE
WHENEVER OSERROR CONTINUE

CONN demo26/"Demo#2026#19c"@ORCLPDB1

SET SERVEROUTPUT ON SIZE UNLIMITED
ALTER SESSION SET statistics_level = ALL;

HOST mkdir -p /home/oracle/results
HOST rm -f /home/oracle/results/01_performance.log /home/oracle/results/02_scalability.log /home/oracle/results/03_extensibility.log /home/oracle/results/04_security.log /home/oracle/results/05_availability.log /home/oracle/results/06_portability.log /home/oracle/results/07_diagnosability.log /home/oracle/results/08_special_environments.log /home/oracle/results/09_special_scenarios.log

PROMPT [run_01_09] 01_performance.sql
SPOOL /home/oracle/results/01_performance.log
@/home/oracle/sql/_wrapped_01_09/01_performance.sql
SPOOL OFF
SET TIMING OFF
SET ECHO OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

PROMPT [run_01_09] 02_scalability.sql
SPOOL /home/oracle/results/02_scalability.log
@/home/oracle/sql/_wrapped_01_09/02_scalability.sql
SPOOL OFF
SET TIMING OFF
SET ECHO OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

PROMPT [run_01_09] 03_extensibility.sql
SPOOL /home/oracle/results/03_extensibility.log
@/home/oracle/sql/_wrapped_01_09/03_extensibility.sql
SPOOL OFF
SET TIMING OFF
SET ECHO OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

PROMPT [run_01_09] 04_security.sql
SPOOL /home/oracle/results/04_security.log
@/home/oracle/sql/_wrapped_01_09/04_security.sql
SPOOL OFF
SET TIMING OFF
SET ECHO OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

PROMPT [run_01_09] 05_availability.sql
SPOOL /home/oracle/results/05_availability.log
@/home/oracle/sql/_wrapped_01_09/05_availability.sql
SPOOL OFF
SET TIMING OFF
SET ECHO OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

PROMPT [run_01_09] 06_portability.sql
SPOOL /home/oracle/results/06_portability.log
@/home/oracle/sql/_wrapped_01_09/06_portability.sql
SPOOL OFF
SET TIMING OFF
SET ECHO OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

PROMPT [run_01_09] 07_diagnosability.sql
SPOOL /home/oracle/results/07_diagnosability.log
@/home/oracle/sql/_wrapped_01_09/07_diagnosability.sql
SPOOL OFF
SET TIMING OFF
SET ECHO OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

PROMPT [run_01_09] 08_special_environments.sql
SPOOL /home/oracle/results/08_special_environments.log
@/home/oracle/sql/_wrapped_01_09/08_special_environments.sql
SPOOL OFF
SET TIMING OFF
SET ECHO OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

PROMPT [run_01_09] 09_special_scenarios.sql
SPOOL /home/oracle/results/09_special_scenarios.log
@/home/oracle/sql/_wrapped_01_09/09_special_scenarios.sql
SPOOL OFF
SET TIMING OFF
SET ECHO OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

PROMPT [run_01_09] done
EXIT
