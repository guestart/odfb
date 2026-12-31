# Windows 本地 19c Autonomous Database 实测运行器

由于演示沙箱是隔离的 Linux 环境，无法访问你本机的 `D:\My-OCI-account`，本目录提供在 **Windows 本机**通过 **SQLcl + Wallet** 执行全套 Demo 的一键运行器。

## 对应你的连接方式

你提供的手工连接方式为：

```
chcp 65001
sql /nolog
set cloudconfig D:\My-OCI-account\19c\Wallet_UKWNWC7B9W9QNQL4.zip
conn admin@UKWNWC7B9W9QNQL4_high
```

运行器已完全按此实现：

1. 自动在 `D:\My-OCI-account` 下发现 `19c\Wallet_UKWNWC7B9W9QNQL4.zip`；
2. 从钱包文件名自动推导服务名 `UKWNWC7B9W9QNQL4_high`、默认用户 `admin`；
3. 通过 `sql /nolog @driver.sql` 先执行 `set cloudconfig "<wallet>"`，再执行 `conn admin/"<密码>"@<服务>`；
4. 密码缺失时安全提示输入（**不回显、不写日志、不外发**）。

## 前置条件

1. 已安装 **Oracle SQLcl**（`sql` 在 `PATH` 中，即你本机所用客户端）；
2. `D:\My-OCI-account\19c\` 下有 `Wallet_*.zip`（Autonomous Database 19c 钱包）；
3. `admin` 用户具备建表/索引/视图/物化视图等权限（ADB 的 ADMIN 通常已具备）。

## 使用

```powershell
cd <项目目录>\tools
chcp 65001

# 方式 1：全自动（钱包/服务/用户自动推导，只提示输入密码）
.\run_windows.bat

# 方式 2：显式指定钱包、用户与服务
.\run_windows.bat -WalletPath 'D:\My-OCI-account\19c\Wallet_UKWNWC7B9W9QNQL4.zip' `
                  -User admin -Service 'UKWNWC7B9W9QNQL4_high'

# 仅做连接与权限自检（不建任何对象）
.\run_windows.bat -OnlyPreflight

# 保留演示数据（默认最后会跑 99_cleanup.sql 清理）
.\run_windows.bat -SkipCleanup
```

执行顺序：`tools\preflight_19c.sql` → `00_setup.sql` → `01`~`09` → `99_cleanup.sql`。
每个脚本输出写入 `results\19c-adb\*.log`（已去除 SQLcl ANSI 颜色码），最后给出 `PASS / WARN / FAIL` 汇总表。

- `WARN (预期演示错误)`：`ORA-00001 / ORA-02291 / ORA-02290`（`LOG ERRORS` 故意制造的坏数据）
  或 `ORA-20051 / ORA-20061 / ORA-20062`（库存不足、非法取消等刻意触发的业务异常）；
- `FAIL`：预期之外的 `ORA- / SP2- / PLS- / TNS-` 错误，打开对应 `.log` 看第一条错误即可定位；
- `SKIPPED:` 开头的行：ADB 托管环境限制导致的可选片段被优雅跳过（不影响其余演示）。

## Autonomous Database 19c 兼容性与限制

已按 ADB 托管环境做容错适配，保证核心 9 个主题都能实测：

| ADB 限制 | 脚本中的处理 |
|---|---|
| 无 OS / 文件访问，ADRCI、TKPROF、SQL Trace 文件、外部过程 (`CREATE LIBRARY`) 不可用 | `07` 中对 `V$DIAG_INFO` 做容错提示；`03_extproc_optional` 不在自动运行列表 |
| Flashback Data Archive 不支持（`DBMS_FLASHBACK_ARCHIVE` 可能受限） | `05` 中 FBA 为注释；`09` 的 `ENABLE_AT_VALID_TIME` 改为动态调用 + `SKIPPED` 提示，`AS OF PERIOD FOR` / `VERSIONS PERIOD FOR` 正常演示 |
| `UNIFIED_AUDIT_TRAIL` 直接访问可能受服务策略限制 | `04` 的 E 节统一审计做异常捕获，失败时给出 OCI Audit 等替代路径，并仍保留注入/权限/VPD/脱敏演示 |
| `V$SQL` / `V$SESSION` 视图访问受限 | `02`、`07` 的 `V$*` 查询改为 PL/SQL 容错输出；`DISPLAY_CURSOR(ALLSTATS LAST)` 仍是核心验证手段 |
| `ALTER SYSTEM` / `CREATE DIRECTORY` / `DBMS_SHARED_POOL` / TDE 密钥管理不可用 | 均以注释形式给出 DBA 参考，不参与自动执行 |

支持的特性：`DBMS_FLASHBACK`（除 TRANSACTION_BACKOUT）、Flashback Query / Version Query / Flashback Table、
VPD (`DBMS_RLS`)、Data Redaction (`DBMS_REDACT`，ADB 含 ASO)、`DBMS_ERRLOG`、Oracle Text、
INTERVAL 分区、Temporal Validity、物化视图查询重写、解析函数、ODCIAggregate、统一审计策略定义等。

## 常见报错处理

| 报错 | 处理 |
|---|---|
| `PLS-00201` / `ORA-01031` on `DBMS_RLS`、`DBMS_REDACT` | 已在脚本中捕获并打印 `SKIPPED`，可使用安全视图/脱敏视图回退 |
| `ORA-01031` on `CREATE AUDIT POLICY` / `UNIFIED_AUDIT_TRAIL` | ADB 托管限制；使用 OCI Audit 或由管理员查询审计视图 |
| `DISPLAY_CURSOR` 无 A-Rows / `ORA-00942` on `V$SQL_*` | 授予 `SELECT_CATALOG_ROLE`（或对 `V$SQL`、`V$SQL_PLAN`、`V$SQL_PLAN_STATISTICS_ALL`、`V$SESSION` 的 SELECT） |
| `ORA-00942` / `PLS-00201` on `DBMS_FLASHBACK_ARCHIVE` | ADB 不支持会话级 Valid Time 开关；`AS OF PERIOD FOR` 仍可用 |
