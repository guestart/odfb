# Oracle AI Database 26ai：九大设计目标可运行 Demo 套件

围绕**统一电商零售订单场景**（客户 / 商品 / 库存 / 订单 / 订单行 / 销售明细 / 价格历史 / 星型事实表），把 Oracle 26ai 文档 *Database Development Fundamentals → Design Basics* 中的 9 个主题，逐一做成**可运行的 SQL 对照实验（反例 vs 正例）+ 可量化的验证查询**。

- 官方文档：<https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html>
- 配套离线交互演示页：[`web/index.html`](web/index.html)（双击浏览器打开，无需网络）
- **执行计划验证方式**：全部采用「真实执行 SQL + 从内存游标缓存读取真实执行计划」，不使用 `EXPLAIN PLAN FOR` 的估算计划（详见第三节中的「执行计划验证」）。
- **本地实测环境**：Docker 容器 `condescending_thompson`（`oracle/database/enterprise_ru:19.32.0.0`，Oracle Database 19c Enterprise Edition 19.32，容器内 PDB 服务 `ORCLPDB1`）；`sql/00_setup.sql` 已在该容器内完整实测通过。01~09 源脚本已按 19c 实测结果修复，并在重建后的干净 `demo26` 上一次性重跑通过；正式完整日志由容器内 SQLcl 21.4 执行并保存于 [`results/docker-19c/`](results/docker-19c)（15 组真实执行计划全部可读、无 INVALID 对象），连接、运行与实测结果见第二、三、六节。

---

## 一、主题 → Demo 映射总表

| # | 文档主题 | 脚本 | 具体 Demo（反例 → 正例） | 关键验证手段 |
|---|---|---|---|---|
| 01 | [Design for Performance](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-793C08D9-DD84-4FC3-AA5B-79D7C576C599) | [`sql/01_performance.sql`](sql/01_performance.sql) | `TO_CHAR(order_date)` 致全表扫描 → SARGable 范围谓词 + 复合索引/函数索引；相关子查询 → 解析函数单次扫描；冗余扁平表 → 3NF | 内存真实计划 `DISPLAY_CURSOR(ALLSTATS LAST)` 的 A-Rows/Starts/Buffers；基准过程 `demo_bench_count`；`USER_SEGMENTS` |
| 02 | [Design for Scalability](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-A2E72586-8DC3-4CBF-BC28-ED55C9BAE414) | [`sql/02_scalability.sql`](sql/02_scalability.sql) | 300 条字面量 SQL（硬解析风暴）→ 绑定变量（1 条共享 SQL）；INTERVAL 分区裁剪；`PARALLEL(4)`；共享服务器/DRCP/RAC 服务 | `V$SQL` 按 MODULE 统计 SQL_ID 数；内存真实计划 `+PARTITION` 的 PSTART/PSTOP 与 A-Rows；`PX COORDINATOR` |
| 03 | [Design for Extensibility](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-80416063-050F-45A8-8B7B-249303D3592F) | [`sql/03_extensibility.sql`](sql/03_extensibility.sql) + [`03_extproc_optional/`](sql/03_extproc_optional) | 前向兼容 vs 可扩展（JSON 扩展字段）；ADT `demo_money_t` 只换 TYPE BODY、新增方法；UDF `demo_discount` 升级 VIP 规则；ODCIAggregate 自定义中位数；Oracle Text 域索引（Data Cartridge）；C 外部过程契约/实现分离 | 调用方 SQL 零改动 + 结果变化；`DOMAIN INDEX` 计划 |
| 04 | [Design for Security](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-5D58BB0B-4D14-46CC-AC0E-C7FB5F91A2C4) | [`sql/04_security.sql`](sql/04_security.sql) | 角色与列级最小权限；SQL 注入 `' OR '1'='1` → 绑定变量；VPD 行级隔离（含安全视图回退）；Data Redaction 列脱敏（含脱敏视图回退）；26ai 统一审计；TDE | 注入前后返回行数 2000 → 0；不同用户同 SQL 不同结果；`UNIFIED_AUDIT_TRAIL` |
| 05 | [Design for Availability](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-E6452243-E055-4133-B564-CD8CA8093E2C) | [`sql/05_availability.sql`](sql/05_availability.sql) | `FOR UPDATE` + `SAVEPOINT` 防超卖事务；误 UPDATE 后 `AS OF SCN` 检测 + `FLASHBACK TABLE` 恢复；FBA 长期保留；26ai Application Continuity 服务；健康巡检 | SCN 前后 PAID 订单数对照；`VERSIONS BETWEEN SCN`；`DEMO_HEALTH_LOG` |
| 06 | [Design for Portability](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-55115871-8BC9-470E-B336-53935BF7F698) | [`sql/06_portability.sql`](sql/06_portability.sql) + [`clients/`](clients) | 稳定 API 包 `demo_order_api` 封装 `SYSDATE`/`SEQUENCE`/`FOR UPDATE`/`JSON_OBJECT`；Python 与 Java 前端调用同一包；ANSI SQL 边界层；`DIRECTORY` 对象消除 OS 路径依赖 | 两个客户端输出一致；`ALL_DIRECTORIES` |
| 07 | [Design for Diagnosability](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-FB58F267-B1AB-404A-9178-DE526F563AF4) | [`sql/07_diagnosability.sql`](sql/07_diagnosability.sql) | `DBMS_APPLICATION_INFO` 埋点；带 `TRACEFILE_IDENTIFIER` 的 SQL Trace + ADR/TKPROF；`LOG ERRORS` 批量加载容错；主动巡检打包 | `V$SESSION`/`V$SQL` 模块归属；`V$DIAG_INFO`；`ERR$_DEMO_INVENTORY` 错误码与 TAG |
| 08 | [Design for Special Environments](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-D2EBDB2F-D7DD-4B67-8646-56F1B9DCA121) | [`sql/08_special_environments.sql`](sql/08_special_environments.sql) | OLTP（3NF、少索引、单行 DML、历史归档）vs DW（星型、位图索引、派生字段、APPEND/MERGE 批量 ETL、ROLLUP 即席分析） | `DEMO_ENV_COMPARE` 对比表；`USER_INDEXES` 计数；基准计时 |
| 09 | [Features for Special Scenarios](https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#GUID-EE8C91F4-D512-4AAA-8D2E-D4B44A768574) | [`sql/09_special_scenarios.sql`](sql/09_special_scenarios.sql) | 文档原例相关子查询 → `MAX() OVER (PARTITION BY)`；物化视图 + 查询重写 + FAST 刷新；INTERVAL 分区裁剪/本地索引/DROP 分区；Temporal Validity `PERIOD FOR` / `AS OF PERIOD FOR` / `VERSIONS PERIOD FOR` | 执行计划 `MATERIALIZED VIEW` / `PARTITION RANGE SINGLE`；MV 前后计时；三个有效时间点价格 99/109/119 |

---

## 二、运行环境与权限矩阵

**目标版本**：Oracle AI Database 26ai（多数脚本同样适用于 19c / 21c；当前本机实测环境为 Docker 容器内的 Oracle Database 19c Enterprise Edition 19.32，26ai 专属差异已在脚本中标注，如统一审计、`FAILOVER_TYPE=AUTO` + `SESSION_STATE_CONSISTENCY=AUTO`）。

**本地 Docker 运行环境**：

| 项目 | 值 |
|---|---|
| 容器名 | `condescending_thompson` |
| 镜像 | `oracle/database/enterprise_ru:19.32.0.0` |
| 数据库版本 | Oracle Database 19c Enterprise Edition Release 19.0.0.0.0（19.32 RU） |
| PDB 服务名 | `ORCLPDB1`（`sys/oracle@ORCLPDB1 as sysdba` 登录后 `CON_NAME = ORCLPDB1`） |
| 连接方式 | 容器未将 1521 端口映射到宿主机，统一通过 `docker exec` 进入容器执行 `sqlplus` 或 SQLcl（`/opt/oracle/product/19c/dbhome_1/bin/sql`）；容器内 `tnsnames.ora` 已配置 `ORCLPDB1` 别名。批量采集 01~09 日志使用 SQLcl 并设置 `NLS_LANG=AMERICAN_AMERICA.AL32UTF8` |

**基础账号权限**（`sql/00_setup.sql` 已包含以下创建与授权，并以 SYSDBA 执行后自动 `CONN` 切换到 `demo26`；单独手工建号时照此执行）：

```sql
CREATE USER demo26 IDENTIFIED BY "Demo#2026#19c" DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;

-- 1) 系统权限 / 角色：单独一条 GRANT
GRANT CONNECT, RESOURCE, CREATE VIEW, CREATE MATERIALIZED VIEW, CREATE ANY CONTEXT, CREATE LIBRARY,
      AUDIT_VIEWER, SELECT_CATALOG_ROLE TO demo26;

-- 2) 对象权限（对包/对象的 EXECUTE）：不能与系统权限/角色混在同一条 GRANT 中，必须逐个对象授予
GRANT EXECUTE ON DBMS_RLS TO demo26;
GRANT EXECUTE ON DBMS_REDACT TO demo26;
GRANT EXECUTE ON DBMS_ERRLOG TO demo26;
GRANT EXECUTE ON DBMS_MONITOR TO demo26;
GRANT EXECUTE ON DBMS_HM TO demo26;
GRANT EXECUTE ON DBMS_FLASHBACK_ARCHIVE TO demo26;
GRANT EXECUTE ON DBMS_SESSION TO demo26;
GRANT EXECUTE ON CTXSYS.CTX_DDL TO demo26;

-- 3) 统一审计策略权限：26ai 授予 CREATE AUDIT POLICY 系统权限；
--    19c 没有该权限（ORA-00990），自动回退为授予 AUDIT_ADMIN 角色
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

| 能力 | 所需权限 | 无权限时的脚本内回退 |
|---|---|---|
| 行级安全 VPD | `EXECUTE ON DBMS_RLS` | `DEMO_ORDERS_SECURE` 安全视图 + `SYS_CONTEXT` |
| 列脱敏 Redaction | `EXECUTE ON DBMS_REDACT`（在自有表上创建脱敏策略；19c 无额外系统权限要求） | `DEMO_CUSTOMERS_MASKED` 脱敏视图 |
| 统一审计 | 19c：`AUDIT_ADMIN` 角色；26ai：`CREATE AUDIT POLICY` 系统权限；查询 `UNIFIED_AUDIT_TRAIL` 另需 `AUDIT_VIEWER` | 跳过 E 节，仍保留注入与权限演示 |
| 内存真实执行计划 `DISPLAY_CURSOR` / SQL Trace | `SELECT_CATALOG_ROLE`（或对 `V$SQL`、`V$SQL_PLAN`、`V$SQL_PLAN_STATISTICS_ALL`、`V$SESSION` 的 SELECT）；Trace 自身会话需 `DBMS_SESSION` | 无 `V$*` 权限时退回 `EXPLAIN PLAN FOR` + `DBMS_XPLAN.DISPLAY`（仅估算计划） |
| 外部过程 C | `CREATE LIBRARY` + OS 编译 `.so` | `03_extproc_optional` 为独立可选实验 |
| Oracle Text 域索引 | Oracle Text 组件 + `EXECUTE ON CTXSYS.CTX_DDL` + `CTXSYS.CONTEXT` 执行权限 | 跳过 03 的 E 节 |
| Application Continuity / TDE / FBA / Health Monitor | DBA 级 | 以注释形式给出完整 DBA 片段与预期效果 |

> **授权要点**：Oracle 不允许把系统权限/角色与对象权限（如 `EXECUTE ON DBMS_RLS`）写在同一条 `GRANT` 中，混写会报 `ORA-00990: missing or invalid privilege`，必须像上面那样拆成多条 `GRANT`。此外 `CREATE AUDIT POLICY` 是 26ai 的系统权限，19c 需通过 `AUDIT_ADMIN` 角色授权（`00_setup.sql` 已自动识别并回退）。
>
> 若权限受限，请把对应脚本中以「需要 … 权限」标注的段落整体跳过；所有脚本的 A~D 核心实验仍可独立完成。

---

## 三、快速开始（本机 Docker Oracle 19c）

> 容器 `condescending_thompson` 未把 1521 端口映射到宿主机，因此统一用 `docker exec` 进入容器内执行 SQL*Plus / SQLcl；容器内 `tnsnames.ora` 已配置 `ORCLPDB1`，可直接以 `@ORCLPDB1` 连接（也可写 `@//localhost:1521/ORCLPDB1`）。
>
> 手工逐条执行适合快速体验；如需一次性运行 01~09 并把每份脚本的完整输出（含 15 组真实执行计划）保存为独立日志，请直接使用第六节的 `tools/run_docker_19c.ps1`（SQLcl 模式）。

**1）在项目根目录（管理员 PowerShell）把 `sql` 目录复制进容器：**

```powershell
cd D:\Arena.ai-For-Databases\oracle26-design-demos
docker cp sql/. condescending_thompson:/home/oracle/sql
```

**2）以 SYSDBA 连接容器内本地 PDB：**

```powershell
docker exec -it condescending_thompson sqlplus sys/oracle@ORCLPDB1 as sysdba
```

**3）在 SQL*Plus 中依次执行**（`00_setup.sql` 会创建 `demo26`、完成授权，并在第 0 节末尾自动 `CONN demo26/"Demo#2026#19c"@ORCLPDB1` 切换到演示用户）：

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

-- 完成后清理当前 demo26 schema 下的演示对象
SQL> @/home/oracle/sql/99_cleanup.sql
```

> **说明**：`00_setup.sql` 需以 SYSDBA/DBA 连接执行（用于 `CREATE USER demo26` 与授权）；脚本执行到第 0 节末尾会自动切换到 `demo26`，因此 01~09 与 99 直接在同一会话继续执行即可。初始化完成后，也可以随时在 PowerShell 中直接以演示用户连接容器内 PDB：
>
> ```powershell
> docker exec -it condescending_thompson sqlplus demo26/"Demo#2026#19c"@ORCLPDB1
> ```
>
> **客户端差异提示**：SQL*Plus 会截断个别超长 UTF-8 行、把部分中文输出显示为 `?`，且不接受 09 中 `SELECT ...; -- 行尾注释` 的写法；SQLcl 21.4 无这些问题，因此正式日志统一用 SQLcl 采集。手工直接 `@` 运行 01~09 时若未做 `SET SERVEROUTPUT OFF/ON` 隔离，`DBMS_OUTPUT` 轮询还可能覆盖最后一条游标 SQL，导致 `DISPLAY_CURSOR(NULL, NULL, ...)` 读不到目标计划——运行器已自动处理。

#### 执行计划验证：从内存游标读取「真实执行计划」

所有演示均**不使用 `EXPLAIN PLAN FOR`**（它只把估算计划写入 `PLAN_TABLE`，不一定等于实际执行的计划）。统一做法是：先真实执行目标 SQL，再从共享池的游标缓存（`V$SQL_PLAN` / `V$SQL_PLAN_STATISTICS_ALL`）读取刚执行的真实计划：

```sql
-- 00_setup.sql 已设置：ALTER SESSION SET statistics_level = ALL;
-- 演示脚本中的标准写法（GATHER_PLAN_STATISTICS 保证采集逐行运行时统计）：
SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) FROM demo_orders
 WHERE order_date >= TRUNC(SYSDATE) AND order_date < TRUNC(SYSDATE) + 1;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(
         NULL, NULL, 'ALLSTATS LAST +PEEKED_BINDS +PREDICATE +COST'));
-- 参数说明：
--   sql_id => NULL、child_no => NULL ：当前会话最后一条已执行 SQL
--   ALLSTATS LAST ：实际行数 A-Rows、启动次数 Starts、实际耗时 A-Time、逻辑读 Buffers
--   +PEEKED_BINDS ：绑定变量窥探值；+PREDICATE：访问/过滤谓词；+COST：估算代价
-- 也可按 SQL_ID 回看任意缓存游标：
--   SELECT sql_id, executions, sql_text FROM v$sql WHERE parsing_schema_name = USER;
--   SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&sql_id', NULL, 'ALLSTATS LAST'));
```

> 关键区别：`GATHER_PLAN_STATISTICS` / `statistics_level = ALL` 必须在**解析时**生效，事后才加 hint 无法补出 A-Rows；`ALLSTATS LAST` 看的是最后一次执行，因此「先执行、后紧接 DISPLAY_CURSOR」，中间不要插入其它 SQL。

**数据规模**（确定性种子，可重复生成，便于横向比较）：

| 表 | 行数 | 说明 |
|---|---:|---|
| `DEMO_CUSTOMERS` | 2,000 | 4 区域 × 4 会员等级；含 PII 与 JSON 载荷 |
| `DEMO_PRODUCTS` / `DEMO_INVENTORY` | 50 / 50 | 5 品类商品与库存 |
| `DEMO_ORDERS` / `DEMO_ORDER_ITEMS` | 20,000 / 40,000 | 订单日期覆盖 365 天，其中当天订单 54 行 |
| `DEMO_SALES` / `DEMO_SALES_PART` | 200,000 / 200,000 | 覆盖约 730 天，INTERVAL 月分区自动创建约 24 个分区 |
| `DEMO_PRICE_HISTORY` | 300 | 每商品 6 个历史价格版本 |

---

## 四、每场 Demo 的「三句话讲法」（用于技术分享）

1. **Performance**：性能是设计出来的，不是调出来的。把 `TO_CHAR(order_date)` 改成范围谓词 + 复合索引，同一条报表从全表 20,000 行变成索引访问 54 行；把相关子查询换成窗口函数，从 N 次扫描变成 1 次。
2. **Scalability**：并发增长时最先崩的是共享池和单点大表。300 条字面量 SQL = 300 次硬解析，绑定变量 = 1 条；INTERVAL 分区 + 分区裁剪 + 并行查询让数据量从 20 万涨到 2 亿仍可线性扩展。
3. **Extensibility**：把「调用契约」与「实现体」分开。换 TYPE BODY 里的汇率、给 UDF 加 VIP 档、替换 C 共享库里的折扣算法，调用方 SQL 一行都不用改；同时分清「旧版忽略新字段（前向兼容）」与「旧版能升级（可扩展）」。
4. **Security**：纵深防御。列级最小权限 + 绑定变量防注入 + VPD 行隔离 + Redaction 列脱敏 + 26ai 统一审计，同一条 `SELECT` 在不同登录用户下返回不同行/不同列，且每次 PII 访问留痕。
5. **Availability**：四个词——可靠性（事务锁与保存点）、可恢复性（Flashback Query 发现 + Flashback Table 秒级恢复）、及时检测（健康巡检 / Health Monitor）、连续运行（26ai AC/TAC 重放掩盖宕机）。
6. **Portability**：PL/SQL 不保证跨数据库厂商移植，但跨 OS / 跨语言高度一致。用 `demo_order_api` 包把 `SYSDATE`、`SEQUENCE`、`JSON_OBJECT` 关在门后，Python 与 Java 前端共享同一份数据逻辑。
7. **Diagnosability**：出问题前先有埋点。MODULE/ACTION + SQL Trace + ADR（库外可访问）+ DML 错误日志，让「批量加载失败」从一句 ORA 错误变成可查询的错误码与原始行。
8. **Special Environments**：OLTP 与 DW 的优化方向相反——3NF/少索引/单行 DML/定期归档 vs 星型/位图索引/派生字段/批量 ETL；用同一份零售数据做两套物理设计并量化对比。
9. **Special Scenarios**：四件趁手武器——解析函数算「最新/排名/环比」、物化视图 + 查询重写透明加速报表、分区做裁剪与瞬时数据清理、Temporal Validity 管业务生效期（与 Flashback 的事务时间互补）。

---

## 五、常见坑与注意事项

- **脚本顺序**：`04_security.sql` 结尾会主动移除 VPD / Redaction 策略，避免影响后续主题；若想演示策略持续生效，可注释掉最后的清理块。
- **Flashback 前提**：`05_availability.sql` 需要 `UNDO_RETENTION` 足够大且启用 `ROW MOVEMENT`；若演示库 undo 很小，可把误操作与恢复放在同一 PL/SQL 块中连续执行（脚本已如此设计）。
- **26ai 变化与 19c 差异**：传统 `AUDIT_TRAIL` / `AUDIT` 语句已废弃，统一用 `CREATE AUDIT POLICY` + `AUDIT POLICY`；但 19c 没有 `CREATE AUDIT POLICY` 系统权限，需通过 `AUDIT_ADMIN` 角色授权（`00_setup.sql` 已自动回退授予）。Application Continuity 不再支持 `SESSION_STATE_CONSISTENCY = STATIC`，须用 `AUTO/AUTO` 或 `TRANSACTION/DYNAMIC`。
- **授权语法**：系统权限/角色与对象权限（`EXECUTE ON DBMS_RLS`、`EXECUTE ON DBMS_REDACT` 等）不能写在同一条 `GRANT` 中，必须分开授予，否则报 `ORA-00990: missing or invalid privilege`；正确写法见第二节「运行环境与权限矩阵」中的「基础账号权限」。
- **数据类型陷阱**：Temporal Validity 的隐式隐藏列默认为 `TIMESTAMP`，本套件显式使用 `TIMESTAMP` 列定义 `PERIOD FOR`，避免 `DATE` 与 `TIMESTAMP` 比较导致索引失效。
- **并行与位图索引的适用边界**：并行查询适合大扫描（Enterprise Edition 能力），位图索引适合批量 ETL 的 DW，切勿用于高并发 OLTP 单行 DML。
- **内存真实计划的权限与开销**：`DBMS_XPLAN.DISPLAY_CURSOR` 需要读取 `V$SQL_PLAN` / `V$SQL_PLAN_STATISTICS_ALL` / `V$SQL` / `V$SESSION`（`SELECT_CATALOG_ROLE` 一次授予）；`statistics_level = ALL` 会为会话内所有 SQL 采集行源统计，有额外开销，演示完成后执行 `ALTER SESSION SET statistics_level = TYPICAL;` 复原。
- **指标数值**：所有计时以 `DBMS_UTILITY.GET_TIME`（1/100 秒）测量，受硬件、缓冲缓存、并行度影响；关注**数量级差异与执行计划变化（A-Rows / Starts / Buffers）**，而非绝对毫秒数。
- **01~09 非幂等**：脚本会向 `DEMO_PERF_BASELINE` / `DEMO_ENV_COMPARE` 写入数据、创建并删除分区、修改订单与价格数据、新增索引/视图/类型等对象。重跑 01~09 前必须重建 `demo26` 并重新执行 `00_setup.sql`（见 6.2），否则会出现主键冲突、`ORA-12010` 等二次错误。
- **源脚本 19c 兼容性修复**：首次 19c 实测发现 01/02/08/09 的多行 `EXEC demo_bench_count(...)`、01 基准 SQL 的同层别名引用、03 的 ADT 构造器歧义/多余 `/`/成员方法调用、04 的列级 `GRANT` 与 `EXEC` 行尾注释、05/06 的不存在 `prod_id`、05 的 PL/SQL 标量子查询、09 的 `PARTITION FOR(TRUNC(...))` 等问题，现已全部在源脚本中修复，并在重建后的干净环境重跑通过；修复明细与复测结果见 6.5。

---

## 六、在本机 Docker Oracle 19c（`condescending_thompson`）上运行与实测

### 6.1 一键运行器（SQLcl 21.4，生成 9 份完整日志）

`tools/run_docker_19c.ps1` 会批量执行 01~09，并把每个脚本的完整输出（`DBMS_OUTPUT`、`PROMPT`、查询结果、真实 `DBMS_XPLAN` 计划）分别写入 `results/docker-19c/`：

```powershell
cd D:\Arena.ai-For-Databases\oracle26-design-demos
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\run_docker_19c.ps1
```

运行器做的事：

1. 读取宿主机 `sql/01_performance.sql` ~ `sql/09_special_scenarios.sql`，**不修改源文件**（运行前后校验 SHA-256）；在临时目录生成包装副本并复制到容器 `/home/oracle/sql/_wrapped_01_09/`。包装只在每组 `SELECT /*+ GATHER_PLAN_STATISTICS */ ...` 前插入 `SET SERVEROUTPUT OFF`、在紧随其后的 `DBMS_XPLAN.DISPLAY_CURSOR` 结束后插入 `SET SERVEROUTPUT ON`（共 15 组：01=5、02=3、03=1、04~07=0、08=2、09=4），避免 `DBMS_OUTPUT` 轮询覆盖最后一条游标 SQL。04~07 无需包装，包装副本与源文件逐字节相同。
2. 复制 [`sql/run_01_09_spool.sql`](sql/run_01_09_spool.sql) 到容器，然后以容器内 SQLcl 21.4 静默模式执行：
   ```bash
   NLS_LANG=AMERICAN_AMERICA.AL32UTF8 /opt/oracle/product/19c/dbhome_1/bin/sql -S /nolog @/home/oracle/sql/run_01_09_spool.sql
   ```
3. runner 以 `demo26` 连接 `ORCLPDB1`，执行 `ALTER SESSION SET statistics_level = ALL`，每个脚本独立 `SPOOL /home/oracle/results/<脚本名>.log`，脚本之间重置 `TIMING OFF`、`ECHO OFF`、`SERVEROUTPUT ON SIZE UNLIMITED`、`LINESIZE 200`。
4. 将 9 个日志复制回 `results/docker-19c/`，并把 SQLcl 控制台输出写入 `_sqlcl_console.log`；随后自动核验：9 个日志存在、均为有效 UTF-8、`PLAN_TABLE_OUTPUT` 数量符合预期（总计 15）、每份计划均含 `A-Rows` / `Starts` / `Buffers`、不含 `cannot fetch plan`。本次运行退出码 0，全部通过。

> **为什么用 SQLcl 而不是 SQL*Plus 采集日志**：SQL*Plus 会截断个别超长 UTF-8 行、把部分中文输出变成 `?`，且不支持 09 中 `SELECT ...; -- 行尾注释` 的写法；SQLcl 21.4 无上述问题，09 的 Temporal Validity 块及中文字符串输出完整。

### 6.2 前置条件与重置（01~09 非幂等）

- 运行前必须是**刚执行完 `sql/00_setup.sql` 的干净 `demo26`**。01~09 会写入 `DEMO_PERF_BASELINE` / `DEMO_ENV_COMPARE`、创建和删除分区、修改订单/价格数据、留下无效对象；直接重跑会遇到主键冲突、`ORA-12010` 等二次错误。本次正式日志来自「重建 `demo26` → 重新执行 `00_setup.sql` → 一次性跑完 01~09」。
- 需要重跑时，先在容器内以 SYSDBA 重建（会删除 `demo26` 与 `DEMO_READ_ROLE` / `DEMO_PII_ROLE`），再执行 `00_setup.sql`：
  ```sql
  DROP USER demo26 CASCADE;
  DROP ROLE demo_read_role;
  DROP ROLE demo_pii_role;
  ```
  ```powershell
  docker cp sql/00_setup.sql condescending_thompson:/home/oracle/sql/00_setup.sql
  docker exec condescending_thompson bash -lc "NLS_LANG=AMERICAN_AMERICA.AL32UTF8 sqlplus -s sys/oracle@ORCLPDB1 as sysdba @/home/oracle/sql/00_setup.sql"
  ```
  `00_setup.sql` 需以 SYSDBA/DBA 执行（创建用户与授权），执行到第 0 节末尾会自动 `CONN demo26/"Demo#2026#19c"@ORCLPDB1` 并设置 `statistics_level = ALL`。全新初始化实测零错误：`customers` 2,000、`products` 50、`orders` 20,000、`order_items` 40,000、`sales` 200,000、`sales_part` 200,000（自动创建 25 个 INTERVAL 月分区）、`price_history` 300；`DEMO26` 对象 53 个、无 INVALID 对象。
- 手工体验也可按第三节步骤执行；但需要完整日志时请使用 6.1 的运行器。容器未映射 1521 端口，所有命令都通过 `docker cp` / `docker exec` 完成。

### 6.3 正式日志与关键实测结果（`results/docker-19c/`）

本次生成 9 个脚本日志 + 1 个 SQLcl 控制台日志，全部为 UTF-8（无 BOM）、LF 行尾；来自「重建 `demo26` → 执行 `00_setup.sql` → 运行器一次性执行修复后的 01~09」的最终实测：

| 日志 | 字节 | 真实计划数 | 关键实测结果 |
|---|---:|---:|---|
| [`01_performance.log`](results/docker-19c/01_performance.log) | 18,756 | 5 | 3 条 baseline 插入成功；BAD 全表扫描 142 Buffers vs GOOD 索引范围扫描 2 Buffers；函数索引 2 Buffers；相关子查询计数 18 Buffers；窗口函数 143 Buffers；4 个 benchmark 标签全部输出（54 / 54 / 2000 / 2000 行，avg 0.003 / 0.000 / 0.000 / 0.008 ms/call） |
| [`02_scalability.log`](results/docker-19c/02_scalability.log) | 14,146 | 3 | 字面量 300 条不同 SQL / 0.200 s vs 绑定变量 1 条共享 SQL / 0.000 s；共享池按 ACTION：`BIND_VARIABLE` 5 个 SQL_ID / 303 次，`LITERAL_SQL` 301 个 / 301 次；分区裁剪 44 Buffers vs 全分区扫描 1,199 Buffers（Starts=25）；`PARALLEL(4)` 计划含 `PX COORDINATOR`（75 Buffers）；4 个 benchmark 全部输出（小数据量下并行 0.014 ms 略慢于串行 0.011 ms） |
| [`03_extensibility.log`](results/docker-19c/03_extensibility.log) | 7,558 | 1 | A 节前向兼容 5 行；B 节 ADT 三处查询成功：prod_id=1 的 v1 汇率 `CNY 417.53` → 仅换 TYPE BODY 后 `CNY 408.83` → ADD MEMBER + 表 UPGRADE 后含税价 `USD 65.53`；C 节 UDF v1→v2 仅 VIP 应付从 46924.5 变为 37539.5；D 节自定义中位数 4 行；E 节 Oracle Text 10 行并输出 `DOMAIN INDEX` 真实计划（10 行 / 11 Buffers） |
| [`04_security.log`](results/docker-19c/04_security.log) | 2,802 | 0 | 角色/视图授权共 5 条（`ROLE_TAB_PRIVS`）；注入/安全查询返回行数依次为 1 / 2000 / 1 / 0；VPD 策略已启用，当前 `demo26` 查询 `0 rows selected` 为预期（未登记 `demo_user_scope`），安全视图创建成功；Redaction 策略已启用并创建脱敏视图；统一审计策略执行并清理；G 节清理后 3 个视图重新编译为 VALID |
| [`05_availability.log`](results/docker-19c/05_availability.log) | 1,838 | 0 | A 节成功下单 order_id=100001、库存 511，库存不足时捕获并打印预期异常 `ORA-20051`；B 节 PAID 订单 5000 → 误操作后 4972 → `AS OF SCN` 看到 5000 → `FLASHBACK TABLE` 恢复 5000，order_id=1 版本数 2；E 节健康巡检 3 项全 OK（`invalid objects = 0`） |
| [`06_portability.log`](results/docker-19c/06_portability.log) | 1,766 | 0 | `DEMO_ORDER_API` 包与包体编译成功；`create_order(7,1,3)` 生成 order 100002（JSON `amount=173.97`）并可取消；数据库版本 19c、兼容参数 `19.0.0`；ANSI 与 Oracle 日期表达式均返回 2026；DIRECTORY 查询 0 行（提示 DBA 手工创建目录对象） |
| [`07_diagnosability.log`](results/docker-19c/07_diagnosability.log) | 3,362 | 0 | A 节 MODULE/ACTION 与 `V$SQL` 归属查询成功（`rows=50000`）；B 节 SQL Trace、ADR 路径与 trace 文件名输出成功（`ORCLCDB_ora_3510_DEMO26_SLOW_REPORT.trc`）；C 节 `LOG ERRORS` 记录 2 条预期坏数据（`ORA-02290`、`ORA-02291`）；D 节巡检 6 行，`invalid objects=0` / `unusable indexes=0` / `disabled constraints=0` |
| [`08_special_environments.log`](results/docker-19c/08_special_environments.log) | 16,989 | 2 | OLTP 表 2,532 行加载、归档 2,626 行后在线 2,874 行；500 次单行 INSERT 0.010 s、500 次主键点查 0.010 s；OLTP 真实计划 13 Buffers，DW 星型表 200,000 行 / MERGE 547 行 / ROLLUP 计划 40 行 / 1,226 Buffers；对照表输出 `OLTP 12 索引/6 表/3NF`、`DATA_WAREHOUSE 7 索引/4 表/STAR_SCHEMA`；benchmark 输出 rows=52 avg=0.032 ms/call |
| [`09_special_scenarios.log`](results/docker-19c/09_special_scenarios.log) | 47,839 | 4 | 相关子查询 8 Buffers vs 窗口函数 2 Buffers；MV 查询重写计划 `MAT_VIEW REWRITE ACCESS FULL DEMO_SALES_MV`（300 行 / 20 Buffers）；BEFORE MV 0.024 ms/call → AFTER MV 0.000 ms/call；分区裁剪 43 Buffers；MV 创建与 FAST 刷新成功（当月 EAST/WEB cnt=594）；本地索引与 DROP PARTITION 成功；动态 PARTITION FOR 输出 `rows_in_this_month = 7123`；Temporal 输出 `ALL=4`、`CURRENT=119`、`ASOF 2025-09-01=109`；4 个 benchmark 全部输出 |
| [`_sqlcl_console.log`](results/docker-19c/_sqlcl_console.log) | 115,391 | — | 本次 SQLcl 完整控制台输出（与 9 个 SPOOL 日志互为对照） |

### 6.4 15 组真实执行计划核验摘要

运行器对每份日志核验 `PLAN_TABLE_OUTPUT` 数量、`A-Rows` / `Starts` / `Buffers` 列及 `cannot fetch plan`；本次 15 组均通过：

| 脚本 | # | 计划关键行 | A-Rows（关键行） | Buffers |
|---|---:|---|---:|---:|
| 01 | 1 | `TABLE ACCESS FULL DEMO_ORDERS`（`TO_CHAR` 谓词） | 54 | 142 |
| 01 | 2 | `INDEX RANGE SCAN DEMO_IX_ORDERS_DT` | 54 | 2 |
| 01 | 3 | `INDEX RANGE SCAN DEMO_IX_ORDERS_DAY_FBI`（函数索引） | 54 | 2 |
| 01 | 4 | `INDEX FAST FULL SCAN SYS_C008837`（相关子查询计数） | 2,000 | 18 |
| 01 | 5 | `WINDOW SORT PUSHED RANK` + `TABLE ACCESS FULL DEMO_ORDERS` | 2,000 | 143 |
| 02 | 1 | `PARTITION RANGE ITERATOR`（Pstart/Pstop=KEY） | 7,123 | 44 |
| 02 | 2 | `PARTITION RANGE ALL` + `TABLE ACCESS FULL`（Starts=25） | 66,666 | 1,199 |
| 02 | 3 | `PX COORDINATOR` / `PX BLOCK ITERATOR`（DOP=4） | 4 | 75 |
| 03 | 1 | `DOMAIN INDEX DEMO_IX_PRODUCTS_DESC` | 10 | 11 |
| 08 | 1 | OLTP `NESTED LOOPS` + 唯一/范围索引扫描 | 1 | 13 |
| 08 | 2 | `SORT GROUP BY ROLLUP` + `HASH JOIN` + `TABLE ACCESS FULL DEMO_DW_FACT_SALES` | 40 | 1,226 |
| 09 | 1 | `HASH JOIN` + `VIEW VW_SQ_1` + `INDEX FULL SCAN DEMO_PRICE_HIST_PK` | 50 | 8 |
| 09 | 2 | `WINDOW BUFFER` + `INDEX FULL SCAN DEMO_PRICE_HIST_PK` | 50 | 2 |
| 09 | 3 | `MAT_VIEW REWRITE ACCESS FULL DEMO_SALES_MV` | 300 | 20 |
| 09 | 4 | `PARTITION RANGE ITERATOR`（Pstart/Pstop=KEY） | 7,123 | 43 |

### 6.5 实测缺陷、修复与运行器/客户端说明

**A. 已在源脚本中修复的 19c 兼容性问题（重建干净 `demo26` 后重跑通过）**

- **多行 `EXEC demo_bench_count(...)`（13 处：01×4、02×4、08×1、09×4）**：`EXEC` 是 SQLcl/SQL*Plus 的单行命令，多行写法只执行首行并报 `ORA-06550` / `PLS-00103`，续行报 `Unknown Command` / `SP2-0044`。已全部改为 `BEGIN demo_bench_count(...); END; /`；重跑后 13 个 benchmark 标签全部输出，目标 SELECT 与真实计划均正常。
- **01_performance.sql**：BAD 相关子查询基准 SQL 在原同层引用别名 `d`（`... FROM demo_customers c WHERE d IS NOT NULL`），报 `ORA-00904: "D": invalid identifier`；已去掉该 `WHERE` 条件（外层 `COUNT(*)` 语义不变），复测输出 `rows=2000 avg=0.000 ms/call`。
- **03_extensibility.sql**：
  - `demo_money_t` 原同时声明系统隐式 2 参构造器与自定义 `(p_amount, p_currency DEFAULT 'USD')` 构造器，调用 `demo_money_t(x, y)` 报 `PLS-00307: too many declarations`；已删除自定义构造器，直接使用属性隐式 `(amount, currency)` 构造器。
  - `ALTER TYPE ... CASCADE;` 后多余 `/` 会再次执行 ALTER TYPE 并报 `ORA-22324` / `ORA-22328` / `PLS-00305`；已删除多余 `/`。
  - 三处 ADT 成员方法 SQL 调用原报 `ORA-00904: "LIST_PRICE"."CONVERT_TO"` / `"P"."LIST_PRICE"."FORMAT"`；已统一为「表别名 + 方法名()」写法（含 `convert_to('CNY').format()`、`with_tax(0.13).format()` 链式调用），并在 `ADD MEMBER ... CASCADE` 与新 TYPE BODY 之后增加 `ALTER TABLE demo_products_ext UPGRADE INCLUDING DATA;`。复测三处查询在 prod_id=1 依次返回 v1 汇率 `CNY 417.53`、换 body 后 `CNY 408.83`、含税价 `USD 65.53`。
  - C 节两处 `SELECT tier ... FROM demo_orders` 引用不存在的 `TIER` 列，报 `ORA-00904`；已改为先取前 200 条订单再 JOIN `demo_customers` 取 `tier`；复测仅 VIP 应付从 46924.5 变为 37539.5。
- **04_security.sql**：
  - 两条列级 `GRANT SELECT (col...) ON demo_customers` 在 19c 不合法，报 `ORA-00969`；Oracle 的 SELECT 对象权限只能按整表/视图授予（列清单仅适用于 INSERT/UPDATE/REFERENCES），已改为创建列投影视图 `DEMO_CUSTOMERS_READ_V` / `DEMO_CUSTOMERS_PII_V` 并仅授予视图 SELECT；复测 `ROLE_TAB_PRIVS` 输出 5 条授权。
  - 4 条 `EXEC demo_*_lookup(...); -- 注释` 因行尾 `--` 吞掉客户端自动追加的 `; END;`，报 `ORA-06550` / `PLS-00103 end-of-file`；已改为 `BEGIN ... END; /` 块；复测注入/安全查询返回行数依次为 1 / 2000 / 1 / 0。
  - G 节删除 VPD/Redaction 策略的 DDL 会使三个依赖视图暂时失效；已在清理块后对 `DEMO_CUSTOMERS_MASKED`、`DEMO_CUSTOMERS_READ_V`、`DEMO_CUSTOMERS_PII_V` 执行 `ALTER VIEW ... COMPILE;`，05/07 巡检恢复 `invalid objects = 0`。
- **05_availability.sql**：
  - `demo_create_order(1, 101, 2, v_id)` 的 `prod_id=101` 不存在（库存表仅 1..50），报 `ORA-01403`；已改为合法的 `prod_id=1`，复测成功生成订单 100001、库存 511，库存不足时异常被捕获并打印预期业务异常 `ORA-20051`。
  - B 节 `DBMS_OUTPUT.PUT_LINE(... || (SELECT COUNT(*) ...))` 使用 PL/SQL 不允许的标量子查询表达式，整块报 `PLS-00103`；已改为先 `SELECT COUNT(*) INTO v_after_restore` 再输出；复测 PAID 订单 5000 → 4972 → AS OF SCN 5000 → 恢复 5000，order_id=1 版本数 2。
- **06_portability.sql**：`demo_order_api.create_order(7, 108, 3)` 的 `prod_id=108` 不存在，报 `ORA-01403`；已改为 `prod_id=1`，复测生成 order 100002（JSON amount=173.97）并可取消。
- **09_special_scenarios.sql**：`SELECT COUNT(*) FROM demo_sales_part PARTITION FOR (TRUNC(SYSDATE, 'MM'))` 报 `ORA-14108`，因 19c 的 `PARTITION FOR` 只接受分区键字面量而不接受函数表达式；已改为动态 SQL 生成当月首日的 `DATE` 字面量，复测 `rows_in_this_month = 7123`。
- **07_diagnosability.sql**：无需修改。

**B. 日志中保留的预期错误/提示（不是脚本失败）**

- **05 日志 `Errors=1`**：仅为 A 节故意触发并被 `EXCEPTION WHEN OTHERS` 捕获打印的 `ORA-20051: Insufficient stock for prod_id=1`；A/B/E 节全部执行成功，E 节 `invalid objects = 0`。
- **07 日志 `Errors=2`**：仅为 C 节 `LOG ERRORS` 故意注入的两条坏数据记录（`ORA-02290`、`ORA-02291`），用于演示批量加载容错；D 节巡检本身正常（`invalid objects=0`）。
- 其余 01/02/03/04/06/08/09 日志均为 0 个 ORA/PLS/SP2 错误；9 份日志合计 15 组真实计划，全部含 `A-Rows` / `Starts` / `Buffers`。

**C. 运行器 / 客户端说明**

- **真实计划的 `SERVEROUTPUT` 隔离**：`DBMS_OUTPUT` 轮询可能把会话最后一条 SQL 变成内部查询，因此运行器不改写源文件，只在临时包装副本中对 15 组目标 SELECT 前后插入 `SET SERVEROUTPUT OFF/ON`，不改变任何 SQL 文本；这是 `DISPLAY_CURSOR(NULL, NULL, ...)` 读到目标计划、`A-Rows` / `Starts` / `Buffers` 全部可读的前提。
- **SQL*Plus vs SQLcl**：SQL*Plus 会截断长 UTF-8 行、把部分中文替换为 `?`，且不支持 09 的 `SELECT ...; -- 注释`；本次统一用 SQLcl 21.4 并指定 `NLS_LANG=AMERICAN_AMERICA.AL32UTF8`，9 个日志均为合法 UTF-8、无替换字符。PowerShell 终端直接回显中文时可能因控制台代码页显示 `?`，不影响日志文件本身。
- **未执行 `99_cleanup.sql`**：本次按要求不执行清理；容器内 `demo26` 保留 01~09 跑完后的状态，便于复查。需要清理时可手工运行 `99_cleanup.sql`（不会删除 `00_setup.sql` 的 DBA 级对象）。当前 schema 的 05/07 巡检与只读查询均为 `invalid objects = 0`。

- 早期用于 OCI Autonomous Database 19c 的 SQLcl + Wallet 运行器仍保留在 [`tools/README.md`](tools/README.md)，本地 Docker 环境不需要使用。
