/* Java 前端示例：与 python_client.py 调用完全相同的 Oracle 存储过程包。
 * 编译：javac -cp $ORACLE_HOME/jdbc/lib/ojdbc11.jar JavaClient.java
 * 运行：java -cp .:$ORACLE_HOME/jdbc/lib/ojdbc11.jar JavaClient
 * 说明：更换表示层语言不需要重写数据逻辑（Design for Portability）。
 */
import java.sql.*;
import oracle.jdbc.OracleTypes;

public class JavaClient {
    public static void main(String[] args) throws SQLException {
        String url = System.getenv().getOrDefault("DEMO_URL",
                "jdbc:oracle:thin:@//localhost:1521/freepdb1");
        String user = System.getenv().getOrDefault("DEMO_USER", "demo26");
        String pwd  = System.getenv().getOrDefault("DEMO_PWD",  "Demo#2026");

        try (Connection conn = DriverManager.getConnection(url, user, pwd)) {
            int orderId;
            try (CallableStatement cs = conn.prepareCall(
                    "{ ? = call demo_order_api.create_order(?, ?, ?) }")) {
                cs.registerOutParameter(1, Types.NUMERIC);
                cs.setInt(2, 7);
                cs.setInt(3, 108);
                cs.setInt(4, 2);
                cs.execute();
                orderId = cs.getInt(1);
            }
            System.out.println("created order_id = " + orderId);

            try (CallableStatement cs = conn.prepareCall(
                    "{ ? = call demo_order_api.get_order_json(?) }")) {
                cs.registerOutParameter(1, Types.CLOB);
                cs.setInt(2, orderId);
                cs.execute();
                System.out.println("order JSON: " + cs.getClob(1).getSubString(1, 4000));
            }

            try (CallableStatement cs = conn.prepareCall(
                    "{ ? = call demo_order_api.list_customer_orders(?) }")) {
                cs.registerOutParameter(1, OracleTypes.CURSOR);
                cs.setInt(2, 7);
                cs.execute();
                try (ResultSet rs = (ResultSet) cs.getObject(1)) {
                    while (rs.next()) {
                        System.out.printf("  order: %d %s %s %.2f%n",
                            rs.getInt(1), rs.getDate(2), rs.getString(3), rs.getDouble(4));
                    }
                }
            }

            try (CallableStatement cs = conn.prepareCall(
                    "{ call demo_order_api.cancel_order(?) }")) {
                cs.setInt(1, orderId);
                cs.execute();
            }
            System.out.println("cancelled order " + orderId);
            conn.commit();
        }
    }
}
