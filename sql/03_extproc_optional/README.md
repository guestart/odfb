# 外部过程（External Procedures）可扩展 Demo

对应 Oracle 26ai 文档 *Design for Extensibility → External Procedures*：

> 外部过程高度可扩展，因为其**调用规范（call specification）**与**实现体（body）**分离。
> 只改实现体、不改调用规范时，所有调用方不受影响。

## 为什么值得单独做

- `03_extensibility.sql` 中的 ADT / UDF 演示的是「PL/SQL 实现体可替换」；
- 本目录进一步演示「**非 PL/SQL 实现（C 共享库）也能以同一 SQL 契约接入数据库**」，
  这是 Oracle Extensibility Architecture 的经典能力。

## 执行步骤（在数据库服务器 OS 上）

1. 编译共享库（需 `gcc` 与 `$ORACLE_HOME/rdbms/public/oci.h`）：

   ```bash
   cd /opt/oracle/extproc
   gcc -shared -fPIC -I$ORACLE_HOME/rdbms/public \
       -o $ORACLE_HOME/lib/demo_extproc.so demo_extproc.c
   chmod 755 $ORACLE_HOME/lib/demo_extproc.so
   ```

2. DBA 授权并确认 extproc 监听（listener.ora 默认含 `EXTPROC` 条目）：

   ```sql
   GRANT CREATE LIBRARY TO demo26;
   ```

3. 把 `install.sql` 中 `CREATE OR REPLACE LIBRARY` 的路径改为真实的
   `$ORACLE_HOME/lib/demo_extproc.so` 绝对路径，然后执行：

   ```bash
   sqlplus demo26/"Demo#2026"@//localhost:1521/freepdb1 @install.sql
   ```

4. **验证可扩展性**：编辑 `demo_extproc.c`，把 VIP 折扣 `0.20` 改为 `0.25`，
   重新 `gcc` 编译覆盖 `.so`，再次调用 `demo_price_calc_ext(1000, 3, :out)`：
   结果由 `800` 变为 `750`，期间**没有执行任何 DDL，也没有修改任何调用方代码**。

## 常见报错

| 错误 | 原因 |
| --- | --- |
| `ORA-28595` / `ORA-28547` | extproc 未配置或 listener 未加载外部过程服务 |
| `ORA-06520` / `ORA-06522` | 共享库路径写错、oracle OS 用户无读权限、或库依赖缺失 |
| `ORA-01031: insufficient privileges` | 缺少 `CREATE LIBRARY` 权限 |

## 清理

```sql
DROP PROCEDURE demo_price_calc_ext;
DROP LIBRARY demo_ext_lib;
```
