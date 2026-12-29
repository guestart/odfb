/* ============================================================================
 * Oracle External Procedure 示例：可插拔的定价规则引擎（v1）
 * 编译后替换 .so 即可升级规则，SQL 调用规范与所有调用方完全不变。
 *
 * 编译（在数据库服务器 OS 上，以 oracle 用户）：
 *   gcc -shared -fPIC -I$ORACLE_HOME/rdbms/public \
 *       -o $ORACLE_HOME/lib/demo_extproc.so demo_extproc.c
 * ============================================================================ */
#include <oci.h>

/* 调用规范对应：
 *   PARAMETERS (CONTEXT, p_amount DOUBLE, p_tier INT, p_result DOUBLE OUT)
 */
void demo_price_calc(
    OCIExtProcContext *ctx,
    double             p_amount,
    int                p_tier,
    double            *p_result)
{
    double rate = 0.0;

    /* v1：tier 3=VIP 20%, 2=GOLD 10%, 其余无折扣 */
    if (p_tier == 3)      rate = 0.20;
    else if (p_tier == 2) rate = 0.10;

    *p_result = p_amount * (1.0 - rate);
}

/* 升级到 v2 时只需把 VIP 折扣改成 0.25 并重新编译 .so：
 *   if (p_tier == 3) rate = 0.25;
 * 无需重新 CREATE PROCEDURE，也无需修改任何调用方 SQL/PL/SQL。
 */
