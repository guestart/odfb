# Oracle AI Database 26ai: A Runnable Demo Suite for the Nine Design Goals

Built around a **unified e-commerce retail order scenario** (customers / products / inventory / orders / order items / sales details / price history / star-schema fact table), each of the 9 topics from the Oracle 26ai documentation *Database Development Fundamentals → Design Basics* is turned into a **runnable SQL comparative experiment (anti-pattern vs. good practice) + quantifiable verification queries**.

- Official documentation: <https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html>
- Companion offline interactive demo page: [`web/index.html`](web/index.html) (double-click to open in a browser; no network required)
- **How execution plans are verified**: all demos use "execute the real SQL + read the actual execution plan from the in-memory cursor cache", rather than the estimated plan from `EXPLAIN PLAN FOR` (see "Execution Plan Verification" in Section 3).
- **Local tested environment**: Docker container `condescending_thompson` (`oracle/database/enterprise_ru:19.32.0.0`, Oracle Database 19c Enterprise Edition 19.32, in-container PDB service `ORCLPDB1`); `sql/00_setup.sql` has been fully tested and passed in this container. Source scripts 01–09 have been fixed based on 19c test results and passed a one-shot rerun on a rebuilt clean `demo26`; the official full logs were produced with in-container SQLcl 21.4 and saved under [`results/docker-19c/`](results/docker-19c) (all 15 sets of real execution plans are readable, with no INVALID objects). See Sections 2, 3, and 6 for connection, execution, and actual test results.

---

## 1. Topic → Demo Mapping Overview

| # | Documentation Topic | Script | Concrete Demo (Anti-pattern → Good Practice) | Key Verification Method |
|---|---|---|---|---|
| 01 | [Design for Performance](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-793C08D9-DD84-4FC3-AA5B-79D7C576C599) | [`sql/01_performance.sql`](sql/01_performance.sql) | `TO_CHAR(order_date)` causes a full table scan → SARGable range predicate + composite/function-based index; correlated subquery → analytic function with a single scan; redundant flat table → 3NF | A-Rows/Starts/Buffers from the in-memory real plan `DISPLAY_CURSOR(ALLSTATS LAST)`; benchmark procedure `demo_bench_count`; `USER_SEGMENTS` |
| 02 | [Design for Scalability](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-A2E72586-8DC3-4CBF-BC28-ED55C9BAE414) | [`sql/02_scalability.sql`](sql/02_scalability.sql) | 300 literal SQL statements (hard parse storm) → bind variables (1 shared SQL statement); INTERVAL partition pruning; `PARALLEL(4)`; shared server/DRCP/RAC services | `V$SQL` counts of SQL_IDs grouped by MODULE; PSTART/PSTOP and A-Rows of `+PARTITION` in the in-memory real plan; `PX COORDINATOR` |
| 03 | [Design for Extensibility](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-80416063-050F-45A8-8B7B-249303D3592F) | [`sql/03_extensibility.sql`](sql/03_extensibility.sql) + [`03_extproc_optional/`](sql/03_extproc_optional) | Forward compatibility vs. extensibility (JSON extension fields); ADT `demo_money_t` changes only the TYPE BODY and adds methods; UDF `demo_discount` upgrades VIP rules; ODCIAggregate custom median; Oracle Text domain index (Data Cartridge); C external procedure contract/implementation separation | Caller SQL unchanged while results change; `DOMAIN INDEX` plan |
| 04 | [Design for Security](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-5D58BB0B-4D14-46CC-AC0E-C7FB5F91A2C4) | [`sql/04_security.sql`](sql/04_security.sql) | Roles and column-level least privilege; SQL injection `' OR '1'='1` → bind variables; VPD row-level isolation (with secure view fallback); Data Redaction column masking (with masked view fallback); 26ai unified auditing; TDE | Rows returned before/after injection 2000 → 0; the same SQL returns different results for different users; `UNIFIED_AUDIT_TRAIL` |
| 05 | [Design for Availability](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-E6452243-E055-4133-B564-CD8CA8093E2C) | [`sql/05_availability.sql`](sql/05_availability.sql) | `FOR UPDATE` + `SAVEPOINT` oversell-prevention transaction; `AS OF SCN` detection + `FLASHBACK TABLE` recovery after an accidental UPDATE; FBA long-term retention; 26ai Application Continuity service; health checks | PAID order count before/after SCN; `VERSIONS BETWEEN SCN`; `DEMO_HEALTH_LOG` |
| 06 | [Design for Portability](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-55115871-8BC9-470E-B336-53935BF7F698) | [`sql/06_portability.sql`](sql/06_portability.sql) + [`clients/`](clients) | Stable API package `demo_order_api` encapsulates `SYSDATE`/`SEQUENCE`/`FOR UPDATE`/`JSON_OBJECT`; Python and Java front ends call the same package; ANSI SQL boundary layer; `DIRECTORY` objects eliminate OS path dependencies | Both clients produce identical output; `ALL_DIRECTORIES` |
| 07 | [Design for Diagnosability](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-FB58F267-B1AB-404A-9178-DE526F563AF4) | [`sql/07_diagnosability.sql`](sql/07_diagnosability.sql) | `DBMS_APPLICATION_INFO` instrumentation; SQL Trace with `TRACEFILE_IDENTIFIER` + ADR/TKPROF; `LOG ERRORS` fault-tolerant bulk loading; proactive health-check package | Module attribution in `V$SESSION`/`V$SQL`; `V$DIAG_INFO`; error codes and TAG in `ERR$_DEMO_INVENTORY` |
| 08 | [Design for Special Environments](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-D2EBDB2F-D7DD-4B67-8646-56F1B9DCA121) | [`sql/08_special_environments.sql`](sql/08_special_environments.sql) | OLTP (3NF, few indexes, single-row DML, historical archiving) vs. DW (star schema, bitmap indexes, derived columns, APPEND/MERGE bulk ETL, ROLLUP ad-hoc analysis) | `DEMO_ENV_COMPARE` comparison table; `USER_INDEXES` counts; benchmark timings |
| 09 | [Features for Special Scenarios](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-EE8C91F4-D512-4AAA-8D2E-D4B44A768574) | [`sql/09_special_scenarios.sql`](sql/09_special_scenarios.sql) | Document's original correlated subquery example → `MAX() OVER (PARTITION BY)`; materialized view + query rewrite + FAST refresh; INTERVAL partition pruning/local index/DROP partition; Temporal Validity `PERIOD FOR` / `AS OF PERIOD FOR` / `VERSIONS PERIOD FOR` | Execution plan `MATERIALIZED VIEW` / `PARTITION RANGE SINGLE`; timing before/after MV; prices at three valid-time points 99/109/119 |

---

## 2. Runtime Environment and Privilege Matrix

**Target version**: Oracle AI Database 26ai (most scripts also work on 19c / 21c; the current local test environment is Oracle Database 19c Enterprise Edition 19.32 in a Docker container; 26ai-specific differences are annotated in the scripts, such as unified auditing and `FAILOVER_TYPE=AUTO` + `SESSION_STATE_CONSISTENCY=AUTO`).

**Local Docker environment**:

| Item | Value |
|---|---|
| Container name | `condescending_thompson` |
| Image | `oracle/database/enterprise_ru:19.32.0.0` |
| Database version | Oracle Database 19c Enterprise Edition Release 19.0.0.0.0 (19.32 RU) |
| PDB service name | `ORCLPDB1` (after logging in as `sys/oracle@ORCLPDB1 as sysdba`, `CON_NAME = ORCLPDB1`) |
| Connection method | The container does not map port 1521 to the host; all access goes through `docker exec` into the container to run `sqlplus` or SQLcl (`/opt/oracle/product/19c/dbhome_1/bin/sql`); the in-container `tnsnames.ora` already defines the `ORCLPDB1` alias. Batch collection of logs 01–09 uses SQLcl with `NLS_LANG=AMERICAN_AMERICA.AL32UTF8` |

**Base account privileges** (`sql/00_setup.sql` already includes the following creation and grants, and automatically runs `CONN` to switch to `demo26` after execution as SYSDBA; follow the same steps when creating the account manually):

```sql
CREATE USER demo26 IDENTIFIED BY "Demo#2026#19c" DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;

-- 1) System privileges / roles: each in a separate GRANT
GRANT CONNECT, RESOURCE, CREATE VIEW, CREATE MATERIALIZED VIEW, CREATE ANY CONTEXT, CREATE LIBRARY,
      AUDIT_VIEWER, SELECT_CATALOG_ROLE TO demo26;

-- 2) Object privileges (EXECUTE on packages/objects): cannot be mixed with system privileges/roles
--    in the same GRANT; each object must be granted individually
GRANT EXECUTE ON DBMS_RLS TO demo26;
GRANT EXECUTE ON DBMS_REDACT TO demo26;
GRANT EXECUTE ON DBMS_ERRLOG TO demo26;
GRANT EXECUTE ON DBMS_MONITOR TO demo26;
GRANT EXECUTE ON DBMS_HM TO demo26;
GRANT EXECUTE ON DBMS_FLASHBACK_ARCHIVE TO demo26;
GRANT EXECUTE ON DBMS_SESSION TO demo26;
GRANT EXECUTE ON CTXSYS.CTX_DDL TO demo26;

-- 3) Unified audit policy privilege: 26ai grants the CREATE AUDIT POLICY system privilege;
--    19c does not have this privilege (ORA-00990), so it automatically falls back to granting the AUDIT_ADMIN role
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
```

| Capability | Required Privilege | In-script Fallback When Privilege Is Missing |
|---|---|---|
| Row-level security VPD | `EXECUTE ON DBMS_RLS` | `DEMO_ORDERS_SECURE` secure view + `SYS_CONTEXT` |
| Column redaction | `EXECUTE ON DBMS_REDACT` (create redaction policies on own tables; no additional system privilege required on 19c) | `DEMO_CUSTOMERS_MASKED` masked view |
| Unified auditing | 19c: `AUDIT_ADMIN` role; 26ai: `CREATE AUDIT POLICY` system privilege; querying `UNIFIED_AUDIT_TRAIL` additionally requires `AUDIT_VIEWER` | Skip Section E; injection and privilege demos are still retained |
| In-memory real execution plan `DISPLAY_CURSOR` / SQL Trace | `SELECT_CATALOG_ROLE` (or SELECT on `V$SQL`, `V$SQL_PLAN`, `V$SQL_PLAN_STATISTICS_ALL`, `V$SESSION`); tracing one's own session requires `DBMS_SESSION` | Without `V$*` privileges, falls back to `EXPLAIN PLAN FOR` + `DBMS_XPLAN.DISPLAY` (estimated plan only) |
| External C procedure | `CREATE LIBRARY` + OS compilation of `.so` | `03_extproc_optional` is a separate optional experiment |
| Oracle Text domain index | Oracle Text component + `EXECUTE ON CTXSYS.CTX_DDL` + `CTXSYS.CONTEXT` execute privilege | Skip Section E of 03 |
| Application Continuity / TDE / FBA / Health Monitor | DBA level | Complete DBA snippets and expected effects are provided as comments |

> **Grant notes**: Oracle does not allow system privileges/roles and object privileges (such as `EXECUTE ON DBMS_RLS`) in the same `GRANT`; mixing them raises `ORA-00990: missing or invalid privilege`, so they must be split into multiple `GRANT` statements as shown above. In addition, `CREATE AUDIT POLICY` is a 26ai system privilege; on 19c it must be granted through the `AUDIT_ADMIN` role (`00_setup.sql` detects this and falls back automatically).
>
> If privileges are restricted, skip the sections marked "requires ... privilege" in the corresponding scripts; the core A–D experiments in all scripts can still be completed independently.

---

## 3. Quick Start (Local Docker Oracle 19c)

> The container `condescending_thompson` does not map port 1521 to the host, so use `docker exec` to enter the container and run SQL*Plus / SQLcl; the in-container `tnsnames.ora` already defines `ORCLPDB1`, so you can connect directly with `@ORCLPDB1` (or `@//localhost:1521/ORCLPDB1`).
>
> Running statements manually one by one is good for a quick feel; if you want to run 01–09 in one go and save each script's full output (including 15 sets of real execution plans) as separate logs, use `tools/run_docker_19c.ps1` from Section 6 directly (SQLcl mode).

**1) From the project root (administrator PowerShell), copy the `sql` directory into the container:**

```powershell
cd D:\Arena.ai-For-Databases\oracle26-design-demos
docker cp sql/. condescending_thompson:/home/oracle/sql
```

**2) Connect to the local PDB in the container as SYSDBA:**

```powershell
docker exec -it condescending_thompson sqlplus sys/oracle@ORCLPDB1 as sysdba
```

**3) Execute in order in SQL*Plus** (`00_setup.sql` creates `demo26`, completes the grants, and at the end of Section 0 automatically runs `CONN demo26/"Demo#2026#19c"@ORCLPDB1` to switch to the demo user):

```sql
SQL> SET SERVEROUTPUT ON
SQL> SET TIMING ON
SQL> @/home/oracle/sql/00_setup.sql
SQL> @/home/oracle/sql/01_performance.sql
SQL> @/home/oracle/sql/02_scalability.sql
SQL> @/home/oracle/sql/03_extensibility.sql
SQL> @/home/oracle/sql/04_security.sql
SQL> @/home/oracle/sql/05_availability.sql
SQL> @/home/oracle/sql/06_portability.sql
SQL> @/home/oracle/sql/07_diagnosability.sql
SQL> @/home/oracle/sql/08_special_environments.sql
SQL> @/home/oracle/sql/09_special_scenarios.sql

-- Clean up the demo objects in the current demo26 schema when done
SQL> @/home/oracle/sql/99_cleanup.sql
```

> **Note**: `00_setup.sql` must be executed as SYSDBA/DBA (for `CREATE USER demo26` and the grants); at the end of Section 0 the script automatically switches to `demo26`, so 01–09 and 99 can continue directly in the same session. After initialization, you can also connect directly to the container PDB as the demo user from PowerShell at any time:
>
> ```powershell
> docker exec -it condescending_thompson sqlplus demo26/"Demo#2026#19c"@ORCLPDB1
> ```
>
> **Client differences**: SQL*Plus truncates some overly long UTF-8 lines, displays some Chinese output as `?`, and does not accept the `SELECT ...; -- end-of-line comment` syntax used in 09; SQLcl 21.4 does not have these problems, so the official logs are collected with SQLcl. When manually running 01–09 directly with `@`, if `SET SERVEROUTPUT OFF/ON` isolation is not applied, `DBMS_OUTPUT` polling may also overwrite the last cursor SQL, causing `DISPLAY_CURSOR(NULL, NULL, ...)` to miss the target plan—the runner handles this automatically.

#### Execution Plan Verification: Reading the "Real Execution Plan" from the In-Memory Cursor

All demos **do not use `EXPLAIN PLAN FOR`** (it only writes an estimated plan to `PLAN_TABLE`, which is not necessarily the plan actually executed). The uniform approach is: first execute the target SQL for real, then read the real plan that was just executed from the shared pool cursor cache (`V$SQL_PLAN` / `V$SQL_PLAN_STATISTICS_ALL`):

```sql
-- Already set in 00_setup.sql: ALTER SESSION SET statistics_level = ALL;
-- Standard pattern in the demo scripts (GATHER_PLAN_STATISTICS ensures row-by-row runtime statistics are collected):
SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) FROM demo_orders
 WHERE order_date >= TRUNC(SYSDATE) AND order_date < TRUNC(SYSDATE) + 1;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
         NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- Parameter notes:
--   sql_id => NULL, child_no => NULL : the last SQL statement executed in the current session
--   ALLSTATS LAST : actual rows A-Rows, Starts, actual time A-Time, logical reads Buffers
--   +PEEKED_BINDS : bind peeking values; +PREDICATE: access/filter predicates; +COST: estimated cost
-- You can also revisit any cached cursor by SQL_ID:
--   SELECT sql_id, executions, sql_text FROM v$sql WHERE parsing_schema_name = USER;
--   SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&sql_id', NULL, 'ALLSTATS LAST'));
```

> Key distinction: `GATHER_PLAN_STATISTICS` / `statistics_level = ALL` must be in effect **at parse time**; adding the hint afterwards cannot produce A-Rows. `ALLSTATS LAST` refers to the last execution, so "execute first, then immediately DISPLAY_CURSOR"; do not insert other SQL statements in between.

**Data scale** (deterministic seed, reproducible, convenient for side-by-side comparison):

| Table | Rows | Notes |
|---|---:|---|
| `DEMO_CUSTOMERS` | 2,000 | 4 regions × 4 membership tiers; includes PII and JSON payload |
| `DEMO_PRODUCTS` / `DEMO_INVENTORY` | 50 / 50 | 5 product categories and inventory |
| `DEMO_ORDERS` / `DEMO_ORDER_ITEMS` | 20,000 / 40,000 | Order dates span 365 days, including 54 orders for the current day |
| `DEMO_SALES` / `DEMO_SALES_PART` | 200,000 / 200,000 | Span about 730 days; INTERVAL monthly partitioning automatically creates about 24 partitions |
| `DEMO_PRICE_HISTORY` | 300 | 6 historical price versions per product |

---

## 4. "Three-Sentence Pitch" for Each Demo (for Tech Talks)

1. **Performance**: Performance is designed, not tuned. Change `TO_CHAR(order_date)` to a range predicate + composite index, and the same report goes from a 20,000-row full table scan to a 54-row index access; replace the correlated subquery with a window function, and N scans become 1.
2. **Scalability**: As concurrency grows, the shared pool and single large tables are the first to break. 300 literal SQL statements = 300 hard parses; bind variables = 1. INTERVAL partitioning + partition pruning + parallel query let data grow from 200,000 to 200 million rows while still scaling linearly.
3. **Extensibility**: Separate the "calling contract" from the "implementation". Change the exchange rate in the TYPE BODY, add a VIP tier to the UDF, or replace the discount algorithm in the C shared library—without changing a single line of caller SQL. Also distinguish "old versions ignore new fields (forward compatibility)" from "old versions can be upgraded (extensibility)".
4. **Security**: Defense in depth. Column-level least privilege + bind variables against injection + VPD row isolation + Redaction column masking + 26ai unified auditing: the same `SELECT` returns different rows/columns for different logged-in users, and every PII access is audited.
5. **Availability**: Four words—reliability (transaction locks and savepoints), recoverability (Flashback Query detection + Flashback Table recovery in seconds), timely detection (health checks / Health Monitor), continuous operation (26ai AC/TAC replay masks downtime).
6. **Portability**: PL/SQL is not guaranteed to be portable across database vendors, but it is highly consistent across OSes and languages. Use the `demo_order_api` package to keep `SYSDATE`, `SEQUENCE`, and `JSON_OBJECT` behind the door, so Python and Java front ends share the same data logic.
7. **Diagnosability**: Instrument before problems happen. MODULE/ACTION + SQL Trace + ADR (accessible from outside the database) + DML error logging turn "bulk load failed" from a single ORA error into queryable error codes and original rows.
8. **Special Environments**: OLTP and DW optimize in opposite directions—3NF/few indexes/single-row DML/periodic archiving vs. star schema/bitmap indexes/derived columns/bulk ETL; use the same retail data to build two physical designs and quantify the comparison.
9. **Special Scenarios**: Four handy weapons—analytic functions for "latest/ranking/period-over-period", materialized views + query rewrite to transparently accelerate reports, partitioning for pruning and instant data cleanup, and Temporal Validity for business valid-time (complementing Flashback's transaction time).

---

## 5. Common Pitfalls and Notes

- **Script order**: `04_security.sql` intentionally removes the VPD / Redaction policies at the end to avoid affecting later topics; if you want to demonstrate policies remaining in effect, comment out the final cleanup block.
- **Flashback prerequisites**: `05_availability.sql` requires a sufficiently large `UNDO_RETENTION` and `ROW MOVEMENT` enabled; if the demo database's undo is small, execute the accidental operation and recovery back-to-back in the same PL/SQL block (the script is already designed this way).
- **26ai changes and 19c differences**: Legacy `AUDIT_TRAIL` / `AUDIT` statements are deprecated; use `CREATE AUDIT POLICY` + `AUDIT POLICY` uniformly. However, 19c does not have the `CREATE AUDIT POLICY` system privilege and needs to be granted through the `AUDIT_ADMIN` role (`00_setup.sql` automatically falls back to granting it). Application Continuity no longer supports `SESSION_STATE_CONSISTENCY = STATIC`; use `AUTO/AUTO` or `TRANSACTION/DYNAMIC`.
- **Grant syntax**: System privileges/roles and object privileges (`EXECUTE ON DBMS_RLS`, `EXECUTE ON DBMS_REDACT`, etc.) cannot be written in the same `GRANT`; they must be granted separately, otherwise `ORA-00990: missing or invalid privilege` is raised. For the correct syntax, see "Base Account Privileges" in Section 2, "Runtime Environment and Privilege Matrix".
- **Data type trap**: The implicit hidden column of Temporal Validity defaults to `TIMESTAMP`; this suite explicitly uses `TIMESTAMP` columns to define `PERIOD FOR`, avoiding index invalidation caused by comparing `DATE` with `TIMESTAMP`.
- **Applicability boundaries for parallel query and bitmap indexes**: Parallel query suits large scans (an Enterprise Edition capability); bitmap indexes suit DW bulk ETL and must never be used for high-concurrency OLTP single-row DML.
- **Privileges and overhead of in-memory real plans**: `DBMS_XPLAN.DISPLAY_CURSOR` needs to read `V$SQL_PLAN` / `V$SQL_PLAN_STATISTICS_ALL` / `V$SQL` / `V$SESSION` (`SELECT_CATALOG_ROLE` grants this in one go); `statistics_level = ALL` collects row-source statistics for all SQL in the session and adds overhead; after the demo, run `ALTER SESSION SET statistics_level = TYPICAL;` to restore it.
- **Metric values**: All timings are measured with `DBMS_UTILITY.GET_TIME` (1/100 second) and depend on hardware, buffer cache, and parallelism; focus on **order-of-magnitude differences and execution plan changes (A-Rows / Starts / Buffers)**, not absolute milliseconds.
- **01–09 are not idempotent**: The scripts write to `DEMO_PERF_BASELINE` / `DEMO_ENV_COMPARE`, create and drop partitions, modify order and price data, and add indexes/views/types and other objects. Before rerunning 01–09, you must rebuild `demo26` and rerun `00_setup.sql` (see 6.2); otherwise secondary errors such as primary key conflicts and `ORA-12010` will occur.
- **19c compatibility fixes in the source scripts**: The first 19c test run uncovered issues including multi-line `EXEC demo_bench_count(...)` in 01/02/08/09, same-level alias references in the 01 benchmark SQL, ADT constructor ambiguity/extra `/`/member method calls in 03, column-level `GRANT` and trailing comments after `EXEC` in 04, nonexistent `prod_id` in 05/06, PL/SQL scalar subqueries in 05, and `PARTITION FOR(TRUNC(...))` in 09. All have now been fixed in the source scripts and passed reruns on a rebuilt clean environment; see 6.5 for fix details and retest results.

---

## 6. Running and Testing on Local Docker Oracle 19c (`condescending_thompson`)

### 6.1 One-Click Runner (SQLcl 21.4, Generates 9 Full Logs)

`tools/run_docker_19c.ps1` runs 01–09 in batch and writes each script's full output (`DBMS_OUTPUT`, `PROMPT`, query results, real `DBMS_XPLAN` plans) to `results/docker-19c/` separately:

```powershell
cd D:\Arena.ai-For-Databases\oracle26-design-demos
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\run_docker_19c.ps1
```

What the runner does:

1. Reads host files `sql/01_performance.sql` ~ `sql/09_special_scenarios.sql` **without modifying source files** (verifies SHA-256 before and after); generates wrapped copies in a temporary directory and copies them to container `/home/oracle/sql/_wrapped_01_09/`. The wrapper only inserts `SET SERVEROUTPUT OFF` before each `SELECT /*+ GATHER_PLAN_STATISTICS */ ...` group and `SET SERVEROUTPUT ON` after the immediately following `DBMS_XPLAN.DISPLAY_CURSOR` (15 groups total: 01=5, 02=3, 03=1, 04–07=0, 08=2, 09=4), preventing `DBMS_OUTPUT` polling from overwriting the last cursor SQL. 04–07 need no wrapping; their wrapped copies are byte-for-byte identical to the source files.
2. Copies [`sql/run_01_09_spool.sql`](sql/run_01_09_spool.sql) into the container, then executes it in silent mode with in-container SQLcl 21.4:
   ```bash
   NLS_LANG=AMERICAN_AMERICA.AL32UTF8 /opt/oracle/product/19c/dbhome_1/bin/sql -S /nolog @/home/oracle/sql/run_01_09_spool.sql
   ```
3. The runner connects as `demo26` to `ORCLPDB1`, executes `ALTER SESSION SET statistics_level = ALL`, spools each script independently to `SPOOL /home/oracle/results/<script name>.log`, and resets `TIMING OFF`, `ECHO OFF`, `SERVEROUTPUT ON SIZE UNLIMITED`, `LINESIZE 200` between scripts.
4. Copies the 9 logs back to `results/docker-19c/` and writes SQLcl console output to `_sqlcl_console.log`; then automatically verifies: 9 logs exist, all are valid UTF-8, the `PLAN_TABLE_OUTPUT` count matches expectations (15 total), every plan contains `A-Rows` / `Starts` / `Buffers`, and none contains `cannot fetch plan`. This run exited with code 0 and passed all checks.

> **Why SQLcl instead of SQL*Plus for log collection**: SQL*Plus truncates some overly long UTF-8 lines, turns some Chinese output into `?`, and does not support the `SELECT ...; -- end-of-line comment` syntax in 09; SQLcl 21.4 has none of these problems, and the Temporal Validity block and Chinese string output in 09 are complete.

### 6.2 Prerequisites and Reset (01–09 Are Not Idempotent)

- Before running, you must have a **clean `demo26` that has just run `sql/00_setup.sql`**. 01–09 write to `DEMO_PERF_BASELINE` / `DEMO_ENV_COMPARE`, create and drop partitions, modify order/price data, and leave invalid objects; rerunning directly causes secondary errors such as primary key conflicts and `ORA-12010`. The official logs this time came from "rebuild `demo26` → rerun `00_setup.sql` → run 01–09 in one go".
- To rerun, first rebuild inside the container as SYSDBA (this drops `demo26` and `DEMO_READ_ROLE` / `DEMO_PII_ROLE`), then run `00_setup.sql`:
  ```sql
  DROP USER demo26 CASCADE;
  DROP ROLE demo_read_role;
  DROP ROLE demo_pii_role;
  ```
  ```powershell
  docker cp sql/00_setup.sql condescending_thompson:/home/oracle/sql/00_setup.sql
  docker exec condescending_thompson bash -lc "NLS_LANG=AMERICAN_AMERICA.AL32UTF8 sqlplus -s sys/oracle@ORCLPDB1 as sysdba @/home/oracle/sql/00_setup.sql"
  ```
  `00_setup.sql` must be executed as SYSDBA/DBA (to create the user and grant privileges); at the end of Section 0 it automatically runs `CONN demo26/"Demo#2026#19c"@ORCLPDB1` and sets `statistics_level = ALL`. A fresh initialization tested with zero errors: `customers` 2,000, `products` 50, `orders` 20,000, `order_items` 40,000, `sales` 200,000, `sales_part` 200,000 (25 INTERVAL monthly partitions created automatically), `price_history` 300; 53 `DEMO26` objects, no INVALID objects.
- Manual walkthroughs can also follow the steps in Section 3; but for full logs, use the runner in 6.1. The container does not map port 1521, so all commands go through `docker cp` / `docker exec`.

### 6.3 Official Logs and Key Test Results (`results/docker-19c/`)

This run generated 9 script logs + 1 SQLcl console log, all UTF-8 (without BOM) with LF line endings; they come from the final test of "rebuild `demo26` → run `00_setup.sql` → runner executes the fixed 01–09 in one go":

| Log | Bytes | Real Plans | Key Test Results |
|---|---:|---:|---|
| [`01_performance.log`](results/docker-19c/01_performance.log) | 18,756 | 5 | 3 baseline rows inserted successfully; BAD full table scan 142 Buffers vs GOOD index range scan 2 Buffers; function-based index 2 Buffers; correlated subquery count 18 Buffers; window function 143 Buffers; all 4 benchmark labels output (54 / 54 / 2000 / 2000 rows, avg 0.003 / 0.000 / 0.000 / 0.008 ms/call) |
| [`02_scalability.log`](results/docker-19c/02_scalability.log) | 14,146 | 3 | Literal: 300 distinct SQL statements / 0.200 s vs bind variables: 1 shared SQL statement / 0.000 s; shared pool by ACTION: `BIND_VARIABLE` 5 SQL_IDs / 303 executions, `LITERAL_SQL` 301 / 301 executions; partition pruning 44 Buffers vs full partition scan 1,199 Buffers (Starts=25); `PARALLEL(4)` plan contains `PX COORDINATOR` (75 Buffers); all 4 benchmarks output (at small data volume, parallel 0.014 ms is slightly slower than serial 0.011 ms) |
| [`03_extensibility.log`](results/docker-19c/03_extensibility.log) | 7,558 | 1 | Section A forward compatibility: 5 rows; Section B: all three ADT queries succeeded for prod_id=1: v1 exchange rate `CNY 417.53` → after changing only the TYPE BODY `CNY 408.83` → after ADD MEMBER + table UPGRADE, tax-inclusive price `USD 65.53`; Section C UDF v1→v2: only the VIP payable amount changes from 46924.5 to 37539.5; Section D custom median: 4 rows; Section E Oracle Text: 10 rows and real `DOMAIN INDEX` plan output (10 rows / 11 Buffers) |
| [`04_security.log`](results/docker-19c/04_security.log) | 2,802 | 0 | 5 role/view grants in total (`ROLE_TAB_PRIVS`); row counts returned by injection/safe queries in order: 1 / 2000 / 1 / 0; VPD policy enabled, current `demo26` query `0 rows selected` is expected (not registered in `demo_user_scope`), secure view created successfully; Redaction policy enabled and masked view created; unified audit policy executed and cleaned up; after Section G cleanup, the 3 views recompiled to VALID |
| [`05_availability.log`](results/docker-19c/05_availability.log) | 1,838 | 0 | Section A successfully placed order order_id=100001, inventory 511; insufficient stock was caught and the expected exception `ORA-20051` printed; Section B PAID orders 5000 → 4972 after the accidental operation → 5000 visible via `AS OF SCN` → restored to 5000 via `FLASHBACK TABLE`, order_id=1 has 2 versions; Section E health check: all 3 items OK (`invalid objects = 0`) |
| [`06_portability.log`](results/docker-19c/06_portability.log) | 1,766 | 0 | `DEMO_ORDER_API` package and body compiled successfully; `create_order(7,1,3)` generated order 100002 (JSON `amount=173.97`) and can be cancelled; database version 19c, compatible parameter `19.0.0`; both ANSI and Oracle date expressions return 2026; DIRECTORY query returns 0 rows (prompting the DBA to create the directory object manually) |
| [`07_diagnosability.log`](results/docker-19c/07_diagnosability.log) | 3,362 | 0 | Section A MODULE/ACTION and `V$SQL` attribution query succeeded (`rows=50000`); Section B SQL Trace, ADR path, and trace file name output succeeded (`ORCLCDB_ora_3510_DEMO26_SLOW_REPORT.trc`); Section C `LOG ERRORS` recorded 2 expected bad rows (`ORA-02290`, `ORA-02291`); Section D health check 6 rows, `invalid objects=0` / `unusable indexes=0` / `disabled constraints=0` |
| [`08_special_environments.log`](results/docker-19c/08_special_environments.log) | 16,989 | 2 | OLTP table loaded 2,532 rows, 2,626 archived, 2,874 online remaining; 500 single-row INSERTs 0.010 s, 500 primary key point lookups 0.010 s; OLTP real plan 13 Buffers; DW star table 200,000 rows / MERGE 547 rows / ROLLUP plan 40 rows / 1,226 Buffers; comparison table output `OLTP 12 indexes/6 tables/3NF`, `DATA_WAREHOUSE 7 indexes/4 tables/STAR_SCHEMA`; benchmark output rows=52 avg=0.032 ms/call |
| [`09_special_scenarios.log`](results/docker-19c/09_special_scenarios.log) | 47,839 | 4 | Correlated subquery 8 Buffers vs window function 2 Buffers; MV query rewrite plan `MAT_VIEW REWRITE ACCESS FULL DEMO_SALES_MV` (300 rows / 20 Buffers); BEFORE MV 0.024 ms/call → AFTER MV 0.000 ms/call; partition pruning 43 Buffers; MV creation and FAST refresh succeeded (current month EAST/WEB cnt=594); local index and DROP PARTITION succeeded; dynamic PARTITION FOR output `rows_in_this_month = 7123`; Temporal output `ALL=4`, `CURRENT=119`, `ASOF 2025-09-01=109`; all 4 benchmarks output |
| [`_sqlcl_console.log`](results/docker-19c/_sqlcl_console.log) | 115,391 | — | Full SQLcl console output for this run (cross-reference for the 9 SPOOL logs) |

### 6.4 Summary of Verification for 15 Sets of Real Execution Plans

For each log, the runner verifies the `PLAN_TABLE_OUTPUT` count, the presence of `A-Rows` / `Starts` / `Buffers` columns, and the absence of `cannot fetch plan`; all 15 sets passed this run:

| Script | # | Key Plan Line | A-Rows (key line) | Buffers |
|---|---:|---|---:|---:|
| 01 | 1 | `TABLE ACCESS FULL DEMO_ORDERS` (`TO_CHAR` predicate) | 54 | 142 |
| 01 | 2 | `INDEX RANGE SCAN DEMO_IX_ORDERS_DT` | 54 | 2 |
| 01 | 3 | `INDEX RANGE SCAN DEMO_IX_ORDERS_DAY_FBI` (function-based index) | 54 | 2 |
| 01 | 4 | `INDEX FAST FULL SCAN SYS_C008837` (correlated subquery count) | 2,000 | 18 |
| 01 | 5 | `WINDOW SORT PUSHED RANK` + `TABLE ACCESS FULL DEMO_ORDERS` | 2,000 | 143 |
| 02 | 1 | `PARTITION RANGE ITERATOR` (Pstart/Pstop=KEY) | 7,123 | 44 |
| 02 | 2 | `PARTITION RANGE ALL` + `TABLE ACCESS FULL` (Starts=25) | 66,666 | 1,199 |
| 02 | 3 | `PX COORDINATOR` / `PX BLOCK ITERATOR` (DOP=4) | 4 | 75 |
| 03 | 1 | `DOMAIN INDEX DEMO_IX_PRODUCTS_DESC` | 10 | 11 |
| 08 | 1 | OLTP `NESTED LOOPS` + unique/range index scan | 1 | 13 |
| 08 | 2 | `SORT GROUP BY ROLLUP` + `HASH JOIN` + `TABLE ACCESS FULL DEMO_DW_FACT_SALES` | 40 | 1,226 |
| 09 | 1 | `HASH JOIN` + `VIEW VW_SQ_1` + `INDEX FULL SCAN DEMO_PRICE_HIST_PK` | 50 | 8 |
| 09 | 2 | `WINDOW BUFFER` + `INDEX FULL SCAN DEMO_PRICE_HIST_PK` | 50 | 2 |
| 09 | 3 | `MAT_VIEW REWRITE ACCESS FULL DEMO_SALES_MV` | 300 | 20 |
| 09 | 4 | `PARTITION RANGE ITERATOR` (Pstart/Pstop=KEY) | 7,123 | 43 |

### 6.5 Defects Found in Testing, Fixes, and Runner/Client Notes

**A. 19c compatibility issues fixed in the source scripts (reruns passed after rebuilding a clean `demo26`)**

- **Multi-line `EXEC demo_bench_count(...)` (13 places: 01×4, 02×4, 08×1, 09×4)**: `EXEC` is a single-line command in SQLcl/SQL*Plus; the multi-line form executes only the first line and raises `ORA-06550` / `PLS-00103`, with continuation lines reporting `Unknown Command` / `SP2-0044`. All were changed to `BEGIN demo_bench_count(...); END; /`; after the rerun all 13 benchmark labels were output, and the target SELECTs and real plans were normal.
- **01_performance.sql**: The BAD correlated-subquery benchmark SQL referenced alias `d` at the same level (`... FROM demo_customers c WHERE d IS NOT NULL`), raising `ORA-00904: "D": invalid identifier`; the `WHERE` condition was removed (outer `COUNT(*)` semantics unchanged), and the retest outputs `rows=2000 avg=0.000 ms/call`.
- **03_extensibility.sql**:
  - `demo_money_t` originally declared both the system implicit 2-argument constructor and a custom `(p_amount, p_currency DEFAULT 'USD')` constructor, so calling `demo_money_t(x, y)` raised `PLS-00307: too many declarations`; the custom constructor was removed and the implicit attribute constructor `(amount, currency)` is used directly.
  - The extra `/` after `ALTER TYPE ... CASCADE;` re-executed ALTER TYPE and raised `ORA-22324` / `ORA-22328` / `PLS-00305`; the extra `/` was removed.
  - The three ADT member-method SQL calls originally raised `ORA-00904: "LIST_PRICE"."CONVERT_TO"` / `"P"."LIST_PRICE"."FORMAT"`; they were standardized to the "table alias + method name()" form (including `convert_to('CNY').format()` and `with_tax(0.13).format()` chained calls), and `ALTER TABLE demo_products_ext UPGRADE INCLUDING DATA;` was added after `ADD MEMBER ... CASCADE` and the new TYPE BODY. Retesting the three queries with prod_id=1 returned, in order, v1 exchange rate `CNY 417.53`, `CNY 408.83` after the body change, and tax-inclusive price `USD 65.53`.
  - Two `SELECT tier ... FROM demo_orders` statements in Section C referenced the nonexistent `TIER` column and raised `ORA-00904`; they were changed to first take the first 200 orders and then JOIN `demo_customers` to get `tier`; the retest shows only the VIP payable amount changes from 46924.5 to 37539.5.
- **04_security.sql**:
  - Two column-level `GRANT SELECT (col...) ON demo_customers` statements are invalid on 19c and raise `ORA-00969`; Oracle's SELECT object privilege can only be granted on the whole table/view (column lists apply only to INSERT/UPDATE/REFERENCES), so column-projection views `DEMO_CUSTOMERS_READ_V` / `DEMO_CUSTOMERS_PII_V` are created and SELECT is granted only on the views; the retest shows `ROLE_TAB_PRIVS` outputs 5 grants.
  - Four `EXEC demo_*_lookup(...); -- comment` statements had the trailing `--` swallow the client-appended `; END;`, raising `ORA-06550` / `PLS-00103 end-of-file`; they were changed to `BEGIN ... END; /` blocks; the retest injection/safe query row counts are 1 / 2000 / 1 / 0 in order.
  - The DDL in Section G that drops VPD/Redaction policies temporarily invalidates three dependent views; after the cleanup block, `ALTER VIEW ... COMPILE;` was added for `DEMO_CUSTOMERS_MASKED`, `DEMO_CUSTOMERS_READ_V`, and `DEMO_CUSTOMERS_PII_V`, restoring `invalid objects = 0` for the 05/07 health checks.
- **05_availability.sql**:
  - In `demo_create_order(1, 101, 2, v_id)`, `prod_id=101` does not exist (the inventory table only has 1..50), raising `ORA-01403`; it was changed to the valid `prod_id=1`; the retest successfully generated order 100001 with inventory 511, and insufficient stock is caught and the expected business exception `ORA-20051` printed.
  - Section B's `DBMS_OUTPUT.PUT_LINE(... || (SELECT COUNT(*) ...))` uses a scalar subquery expression, which PL/SQL does not allow, and the whole block raised `PLS-00103`; it was changed to first `SELECT COUNT(*) INTO v_after_restore` and then output; the retest shows PAID orders 5000 → 4972 → AS OF SCN 5000 → restored 5000, with order_id=1 having 2 versions.
- **06_portability.sql**: In `demo_order_api.create_order(7, 108, 3)`, `prod_id=108` does not exist, raising `ORA-01403`; it was changed to `prod_id=1`; the retest generated order 100002 (JSON amount=173.97) and can be cancelled.
- **09_special_scenarios.sql**: `SELECT COUNT(*) FROM demo_sales_part PARTITION FOR (TRUNC(SYSDATE, 'MM'))` raised `ORA-14108` because 19c's `PARTITION FOR` only accepts partition-key literals, not function expressions; it was changed to dynamic SQL that generates a `DATE` literal for the first day of the current month; the retest gives `rows_in_this_month = 7123`.
- **07_diagnosability.sql**: No changes needed.

**B. Expected errors/messages retained in logs (not script failures)**

- **05 log `Errors=1`**: Only the deliberately triggered `ORA-20051: Insufficient stock for prod_id=1` in Section A, caught by `EXCEPTION WHEN OTHERS` and printed; Sections A/B/E all executed successfully, and Section E reports `invalid objects = 0`.
- **07 log `Errors=2`**: Only the two bad data records (`ORA-02290`, `ORA-02291`) deliberately injected through `LOG ERRORS` in Section C to demonstrate fault-tolerant bulk loading; the Section D health check itself is normal (`invalid objects=0`).
- The remaining logs 01/02/03/04/06/08/09 all have 0 ORA/PLS/SP2 errors; across the 9 logs there are 15 sets of real plans in total, all containing `A-Rows` / `Starts` / `Buffers`.

**C. Runner / Client Notes**

- **`SERVEROUTPUT` isolation for real plans**: `DBMS_OUTPUT` polling may turn the session's last SQL into an internal query, so the runner does not rewrite source files; it only inserts `SET SERVEROUTPUT OFF/ON` around the 15 target SELECT groups in temporary wrapped copies, without changing any SQL text. This is the prerequisite for `DISPLAY_CURSOR(NULL, NULL, ...)` to read the target plan and for `A-Rows` / `Starts` / `Buffers` to be readable.
- **SQL*Plus vs SQLcl**: SQL*Plus truncates long UTF-8 lines, replaces some Chinese with `?`, and does not support the `SELECT ...; -- comment` syntax in 09; this run uniformly used SQLcl 21.4 with `NLS_LANG=AMERICAN_AMERICA.AL32UTF8`, and all 9 logs are valid UTF-8 with no replacement characters. When the PowerShell terminal directly echoes Chinese, it may show `?` due to the console code page; this does not affect the log files themselves.
- **`99_cleanup.sql` not executed**: As required, cleanup was not executed this time; `demo26` in the container retains the state after 01–09 for review. When cleanup is needed, run `99_cleanup.sql` manually (it does not drop the DBA-level objects from `00_setup.sql`). The current schema's 05/07 health checks and read-only queries all show `invalid objects = 0`.

- The earlier SQLcl + Wallet runner for OCI Autonomous Database 19c is still available in [`tools/README.md`](tools/README.md) and is not needed for the local Docker environment.
