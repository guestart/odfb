"""Python 前端示例：调用 Oracle 存储过程包 demo_order_api。

安装：pip install oracledb
运行：python python_client.py
说明：thin 模式无需 Oracle Client；前端不含任何 SQL 业务逻辑，
      切换到 Java/Node 前端时，后端存储过程一字不改（Design for Portability）。
"""
import os
import oracledb

DSN = os.getenv("DEMO_DSN", "localhost:1521/freepdb1")
USER = os.getenv("DEMO_USER", "demo26")
PWD = os.getenv("DEMO_PWD", "Demo#2026")

with oracledb.connect(user=USER, password=PWD, dsn=DSN) as conn:
    with conn.cursor() as cur:
        # 调用返回标量的存储函数
        order_id = cur.callfunc("demo_order_api.create_order", int, [7, 108, 2])
        print(f"created order_id = {order_id}")

        # 调用返回 CLOB/JSON 的存储函数，前端无需知道 Oracle JSON 内部实现
        clob = cur.callfunc("demo_order_api.get_order_json", oracledb.DB_TYPE_CLOB, [order_id])
        print("order JSON:", clob.read() if hasattr(clob, "read") else clob)

        # 调用返回游标的过程/函数
        rc = cur.callfunc("demo_order_api.list_customer_orders", oracledb.DB_TYPE_CURSOR, [7])
        for row in rc:
            print("  order:", row)
        rc.close()

        cur.callproc("demo_order_api.cancel_order", [order_id])
        print("cancelled:", cur.callfunc("demo_order_api.get_order_json",
                                         oracledb.DB_TYPE_CLOB, [order_id]))
    conn.commit()
