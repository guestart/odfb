/* =========================================================================
   ODFB · Oracle Design For Basics — 页面数据
   所有数字均来自仓库 guestart/odfb 的 README 与 results/docker-19c 实测日志
   （本地 Docker 容器 condescending_thompson，Oracle Database 19c EE 19.32）
   ========================================================================= */
(function () {
  const GH = 'https://github.com/guestart/odfb/blob/main/';
  const RAW = 'https://raw.githubusercontent.com/guestart/odfb/main/';
  const gh = (p) => GH + encodeURI(p);
  const raw = (p) => RAW + encodeURI(p);

  const DOC_BASE = 'https://docs.oracle.com/en/database/oracle/oracle-database/26/adfns/design_basics.html#';

  /* ----------------------------- 漫画（10 册 PDF） ----------------------------- */
  const comicTitle = {
    1: '五毫秒订单保卫战',
    2: '流量暴涨百倍，数据库凭什么不崩',
    3: '不改代码的数据库换芯术',
    4: '给数据装上五重安全锁',
    5: '数据库如何让误提交秒级时光倒流',
    6: '用一道边界让代码处处通用',
    7: '别重启！用黑匣子追踪数据库故障',
    8: '为什么下单和算账要反着建数据库',
    9: '代码一字不改，慢报表如何秒开',
    10: '两条时间线管好历史数据'
  };
  const comicMeta = {
    1:  { theme: 1, pages: 12, mb: '18.0', blurb: '一张报表为什么要扫 20,000 行？把 TO_CHAR(order_date) 换成半开区间，142 个逻辑读瞬间只剩 2 个。' },
    2:  { theme: 2, pages: 12, mb: '18.0', blurb: '300 条字面量 SQL 把共享池挤爆，绑定变量只解析一次；再把 20 万行塞进 INTERVAL 分区，裁剪掉 24/25。' },
    3:  { theme: 3, pages: 12, mb: '18.1', blurb: '只换 TYPE BODY、只换 C 共享库，调用方 SQL 一行不改，汇率与折扣却在数据库里悄悄升级。' },
    4:  { theme: 4, pages: 13, mb: '20.0', blurb: '一句 \' OR \'1\'=\'1 抄走 2,000 行 PII；绑定变量 + VPD + Redaction + 统一审计，五重锁逐层落闸。' },
    5:  { theme: 5, pages: 12, mb: '17.2', blurb: '误 UPDATE 直接 COMMIT，5,000 单变 4,972 单；AS OF SCN 定损，FLASHBACK TABLE 秒级把时间倒回去。' },
    6:  { theme: 6, pages: 12, mb: '17.4', blurb: '把 SYSDATE、SEQUENCE、JSON_OBJECT 关进 demo_order_api，Python 与 Java 两端输出逐字一致。' },
    7:  { theme: 7, pages: 12, mb: '18.5', blurb: 'DBMS_APPLICATION_INFO 埋点 + 带标号的 SQL Trace + ADR 黑匣子；LOG ERRORS 让 2 条坏数据留下证据。' },
    8:  { theme: 8, pages: 12, mb: '18.6', blurb: '同一份零售数据两套物理设计：OLTP 3NF 12 索引求稳，DW 星型 + 位图 + ROLLUP 求快。' },
    9:  { theme: 9, pages: 12, mb: '17.9', blurb: '相关子查询逐行 MAX → 窗口函数一次扫描；物化视图 + 查询重写让 20 万行报表秒开。' },
    10: { theme: 9, pages: 12, mb: '16.5', blurb: 'Temporal Validity 番外：AS OF PERIOD FOR 看到 99 / 109 / 119 三个有效价，两条时间线各管一段历史。' }
  };
  const comics = Object.keys(comicTitle).map((k) => {
    const n = Number(k), m = comicMeta[k];
    const file = `comic_stories/${k}. ${comicTitle[k]}.pdf`;
    return {
      n, title: comicTitle[k], theme: m.theme, pages: m.pages, mb: m.mb, blurb: m.blurb,
      file,
      url: gh(file), raw: raw(file),
      cover: `assets/img/comic-${String(n).padStart(2, '0')}.jpg`,
      preview: [
        `assets/img/comic-${String(n).padStart(2, '0')}.jpg`,
        `assets/img/comic-${String(n).padStart(2, '0')}-p2.jpg`,
        `assets/img/comic-${String(n).padStart(2, '0')}-p3.jpg`
      ]
    };
  });

  /* ----------------------------- 视频（10 支 MP4） ----------------------------- */
  const videoMeta = {
    1:  { dur: '4:48', sec: 288, mb: '23.5' },
    2:  { dur: '4:55', sec: 295, mb: '23.5' },
    3:  { dur: '4:45', sec: 285, mb: '23.5' },
    4:  { dur: '4:56', sec: 296, mb: '23.5' },
    5:  { dur: '3:55', sec: 235, mb: '18.8' },
    6:  { dur: '5:33', sec: 333, mb: '23.6' },
    7:  { dur: '5:42', sec: 342, mb: '24.2' },
    8:  { dur: '6:23', sec: 383, mb: '23.6' },
    9:  { dur: '3:55', sec: 235, mb: '19.3' },
    10: { dur: '4:53', sec: 293, mb: '22.1' }
  };
  const videos = Object.keys(comicTitle).map((k) => {
    const n = Number(k), m = videoMeta[k];
    const file = `videos/${k}. ${comicTitle[k]}.mp4`;
    return {
      n, title: comicTitle[k], theme: comicMeta[k].theme, dur: m.dur, mb: m.mb,
      file, url: gh(file), raw: raw(file),
      poster: `assets/img/video-${String(n).padStart(2, '0')}.jpg`
    };
  });

  /* ----------------------------- SQL 实验室（9 个主题） ----------------------------- */
  const themes = [
    {
      id: '01', en: 'Design for Performance', zh: '为性能而设计',
      doc: DOC_BASE + 'GUID-793C08D9-DD84-4FC3-AA5B-79D7C576C599',
      script: 'sql/01_performance.sql', log: 'results/docker-19c/01_performance.log',
      tagline: '性能是设计出来的，不是调出来的。',
      problem: '报表要「当天订单数」（SLA：< 2 ms、consistent gets < 100），再取每个客户最近一单。谓词写错，索引就白建了。',
      bad: {
        tag: '反例', title: '对列套 TO_CHAR：索引直接失效',
        sql: [
          "SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) FROM demo_orders",
          " WHERE TO_CHAR(order_date, 'YYYY-MM-DD') = TO_CHAR(SYSDATE, 'YYYY-MM-DD');"
        ],
        sqlId: '9cj1ag7dhspcp',
        plan: [{ op: 'TABLE ACCESS FULL', name: 'DEMO_ORDERS', ar: 54, buf: 142, time: '00:00:00.01', starts: '1' }],
        result: 'COUNT(*) = 54',
        bench: 'demo_bench_count ×20 → 0.003 ms/call',
        note: '为找当天的 54 单，把 20,000 行的订单表整张扫了一遍。'
      },
      good: {
        tag: '正例', title: '半开区间谓词 + 复合索引',
        sql: [
          'CREATE INDEX demo_ix_orders_dt ON demo_orders(order_date, cust_id);',
          '',
          "SELECT /*+ GATHER_PLAN_STATISTICS */ COUNT(*) FROM demo_orders",
          ' WHERE order_date >= TRUNC(SYSDATE)',
          '   AND order_date <  TRUNC(SYSDATE) + 1;'
        ],
        sqlId: '47wpsbd9v4ryx',
        plan: [{ op: 'INDEX RANGE SCAN', name: 'DEMO_IX_ORDERS_DT', ar: 54, buf: 2, time: '00:00:00.01', starts: '1' }],
        result: 'COUNT(*) = 54',
        bench: 'demo_bench_count ×20 → 0.000 ms/call',
        note: '只碰 2 个 buffer 就数完 54 行；表涨到 2 亿行也一样。'
      },
      metric: { label: '逻辑读 Buffers（越低越好）', bad: 142, good: 2 },
      verdict: '同样的 54 行：逻辑读 142 → 2 Buffers（−98.6%），计划从 TABLE ACCESS FULL 变成 INDEX RANGE SCAN。',
      facts: [
        '旧 SQL 不能改？函数索引 DEMO_IX_ORDERS_DAY_FBI 同样 2 Buffers',
        '相关子查询 Starts≈2,000 → ROW_NUMBER 单次扫描（2,000 客户 × 20,000 订单）',
        '扁平表 DEMO_ORDERS_FLAT vs 3NF：改一次会员等级，1 行 vs 多行更新异常'
      ]
    },
    {
      id: '02', en: 'Design for Scalability', zh: '为可扩展性而设计',
      doc: DOC_BASE + 'GUID-A2E72586-8DC3-4CBF-BC28-ED55C9BAE414',
      script: 'sql/02_scalability.sql', log: 'results/docker-19c/02_scalability.log',
      tagline: '并发一上来，最先崩的是共享池和单点大表。',
      problem: '300 个客户各查一次订单数：字面量 SQL 与绑定变量在共享池里留下什么？20 万行分区表怎么裁剪、怎么并行？',
      bad: {
        tag: '反例', title: '拼接字面量 SQL：300 次硬解析',
        sql: [
          'FOR i IN 1..300 LOOP',
          '  EXECUTE IMMEDIATE',
          "    'SELECT COUNT(*) FROM demo_orders WHERE cust_id = ' || i",
          '    INTO v_cnt;',
          'END LOOP;'
        ],
        sqlId: '—',
        plan: [],
        out: ['共享池 LITERAL_SQL：301 个不同 SQL_ID / 301 次执行'],
        result: '不同 SQL_ID = 300 条 · 耗时 0.200 s',
        bench: '每条字面量 = 一次硬解析',
        note: '共享池被 300 份几乎一样的 SQL 撑爆，CPU 全花在解析上。'
      },
      good: {
        tag: '正例', title: '绑定变量：一次解析、多次执行',
        sql: [
          'FOR i IN 1..300 LOOP',
          '  EXECUTE IMMEDIATE',
          "    'SELECT COUNT(*) FROM demo_orders WHERE cust_id = :b1'",
          '    INTO v_cnt USING i;',
          'END LOOP;'
        ],
        sqlId: '—',
        plan: [],
        out: ['共享池 BIND_VARIABLE：5 个 SQL_ID / 303 次执行'],
        result: '不同 SQL_ID = 1 条 · 耗时 0.000 s',
        bench: '同一游标复用 300 次（软解析）',
        note: '一份游标被 300 次复用，共享池只留 1 条 SQL。'
      },
      metric: { label: '共享池里的不同 SQL_ID（越低越好）', bad: 300, good: 1, unit: ' 条' },
      verdict: '字面量 300 条 / 0.200 s → 绑定变量 1 条 / 0.000 s；扩展性首先取决于「共享池里有多少份 SQL」。',
      facts: [
        'INTERVAL 月分区自动生成 25 个：裁剪后 PARTITION RANGE ITERATOR，7,123 行 / 44 Buffers',
        '不裁剪 PARTITION RANGE ALL：Starts=25、66,666 行 / 1,199 Buffers（27 倍逻辑读）',
        'PARALLEL(4) 出现 PX COORDINATOR；小数据量下并行 0.014 ms 反慢于串行 0.011 ms —— 并行只给大扫描'
      ]
    },
    {
      id: '03', en: 'Design for Extensibility', zh: '为可扩展性（扩展能力）而设计',
      doc: DOC_BASE + 'GUID-80416063-050F-45A8-8B7B-249303D3592F',
      script: 'sql/03_extensibility.sql', log: 'results/docker-19c/03_extensibility.log',
      tagline: '把「调用契约」和「实现体」分开，升级时调用方一行都不用改。',
      problem: '汇率、会员折扣、聚合算法都要变：怎么做到调用方 SQL 零改动？先分清「前向兼容」与「可扩展」。',
      bad: {
        tag: '反例', title: '一有新规则：复制函数 + 改所有调用点',
        sql: [
          '-- 前向兼容 ≠ 可扩展：旧版忽略新字段，新版不能替旧版升级',
          '-- 每加一档规则就复制一份实现：demo_discount_v1 → v2 → v3',
          "SELECT demo_discount_v1(tier, amount) FROM demo_orders;",
          '-- ↑ 所有调用点都要跟着改成 v2 / v3 ……'
        ],
        sqlId: '—',
        plan: [],
        out: ['调用方需要改动的 SQL 处数随规则数线性增长'],
        result: '契约被复制，应用被迫跟着改',
        bench: '—',
        note: '这是打补丁，不是留扩展点。'
      },
      good: {
        tag: '正例', title: 'ADT 规格 / 实现分离 + ADD MEMBER',
        sql: [
          '-- 只替换 TYPE BODY：汇率 7.20 → 7.05，spec 与调用方都不动',
          'CREATE OR REPLACE TYPE BODY demo_money_t AS',
          '  MEMBER FUNCTION convert_to(p_target VARCHAR2) RETURN demo_money_t IS',
          '  BEGIN  v_rate := 7.05;  RETURN demo_money_t(ROUND(self.amount * v_rate, 2), p_target);  END;',
          'END;',
          '/',
          '-- 调用方 SQL 一字不改：',
          "SELECT prod_id, list_price.convert_to('CNY').format() AS cny_money",
          'FROM   demo_products_ext WHERE prod_id <= 5;'
        ],
        sqlId: '—',
        plan: [],
        out: [
          '同一句调用：CNY 417.53 → CNY 408.83（仅换 TYPE BODY）',
          'ADD MEMBER with_tax(0.13) + ALTER TABLE … UPGRADE 后：USD 57.99 → USD 65.53'
        ],
        result: '调用方 SQL 改动 = 0 行',
        bench: '升级发生在数据库里，应用零感知',
        note: '换实现、加方法（ALTER TYPE … ADD MEMBER）都不破坏既有契约。'
      },
      verdict: '同一句调用 SQL：只换 TYPE BODY 结果就从 CNY 417.53 变成 CNY 408.83；UDF 升级 VIP 折扣后应付 46,924.5 → 37,539.5，调用方始终零改动。',
      facts: [
        '自定义聚合 ODCIAggregate：demo_median 算中位数，返回 4 行',
        'Oracle Text 域索引：DOMAIN INDEX DEMO_IX_PRODUCTS_DESC，10 行 / 11 Buffers',
        'C 外部过程：契约 install.sql 与实现 demo_extproc.c 分离，见 sql/03_extproc_optional/'
      ]
    },
    {
      id: '04', en: 'Design for Security', zh: '为安全而设计',
      doc: DOC_BASE + 'GUID-5D58BB0B-4D14-46CC-AC0E-C7FB5F91A2C4',
      script: 'sql/04_security.sql', log: 'results/docker-19c/04_security.log',
      tagline: '纵深防御：同一条 SELECT，在不同人手里返回不同的行和列。',
      problem: '登录框里输入 x\' OR \'1\'=\'1 —— 拼接 SQL 和绑定变量各会返回多少行？行级、列级、审计还要补哪几层？',
      bad: {
        tag: '反例', title: '字符串拼接：一句输入抄走整张表',
        sql: [
          "v_sql := 'SELECT COUNT(*) FROM demo_customers WHERE email = '''",
          "      || p_email || '''';",
          'EXECUTE IMMEDIATE v_sql INTO v_cnt;',
          "-- p_email := 'x' OR '1'='1'"
        ],
        sqlId: '—',
        plan: [],
        out: ["拼接 SQL : SELECT COUNT(*) FROM demo_customers WHERE email = 'x' OR '1'='1'"],
        result: '返回行数 : 2000',
        bench: '—',
        note: '输入被当成代码执行：2,000 位客户的 PII 全部命中。'
      },
      good: {
        tag: '正例', title: '绑定变量：输入永远只是数据',
        sql: [
          'EXECUTE IMMEDIATE',
          "  'SELECT COUNT(*) FROM demo_customers WHERE email = :b_email'",
          '  INTO v_cnt USING p_email;',
          "-- 同一个恶意输入：'x' OR '1'='1'"
        ],
        sqlId: '—',
        plan: [],
        out: ['绑定变量 : 匹配行数 = 0（输入被当作纯数据）'],
        result: '返回行数 : 0（正常邮箱返回 1）',
        bench: '—',
        note: '同样的输入，这次只是一段谁也没匹配上的字符串。'
      },
      metric: { label: "恶意输入 x' OR '1'='1 的返回行数（越低越好）", bad: 2000, good: 0, unit: ' 行' },
      verdict: "同一句恶意输入：拼接 SQL 返回 2,000 行，绑定变量返回 0 行；正常邮箱依旧准确返回 1 行。",
      facts: [
        'VPD 行级隔离：DEMO_CLERK 只见 EAST、DEMO_ANALYST 只见 WEST；demo26 未登记 scope → 0 rows 为预期',
        'Data Redaction 列脱敏策略 + DEMO_CUSTOMERS_MASKED 脱敏视图回退',
        '统一审计（19c 回退 AUDIT_ADMIN 角色）；列级最小权限用列投影视图实现，共 5 条授权'
      ]
    },
    {
      id: '05', en: 'Design for Availability', zh: '为可用性而设计',
      doc: DOC_BASE + 'GUID-E6452243-E055-4133-B564-CD8CA8093E2C',
      script: 'sql/05_availability.sql', log: 'results/docker-19c/05_availability.log',
      tagline: '误提交之后，能不能在秒级把时间倒回去？',
      problem: '一次误 UPDATE 把昨天的 PAID 订单全改成 CANCELLED 并 COMMIT —— 怎么先量化损失，再把数据倒回事故前？',
      bad: {
        tag: '事故', title: '误 UPDATE 直接 COMMIT',
        sql: [
          '-- 模拟误操作：把昨天的已支付订单全部改成 CANCELLED 并提交',
          "UPDATE demo_orders SET status = 'CANCELLED'",
          " WHERE status = 'PAID' AND order_date >= TRUNC(SYSDATE) - 1;",
          'COMMIT;'
        ],
        sqlId: '—',
        plan: [],
        out: ['PAID 订单数：事故前=5000，误操作后=4972'],
        result: 'PAID 订单数 = 4972（少了 28 单）',
        bench: '—',
        note: '没有备份也能救，前提是 undo 与 ROW MOVEMENT 都在。'
      },
      good: {
        tag: '修复', title: 'AS OF SCN 定损 + FLASHBACK TABLE 秒回',
        sql: [
          '-- ① 及时错误检测：对比事故前 SCN，量化影响范围',
          'SELECT COUNT(*) INTO v_asof_cnt',
          'FROM   demo_orders AS OF SCN v_scn',
          "WHERE  status = 'PAID';",
          '-- ② 一键回到事故前（回滚的不是事务，是数据）',
          'FLASHBACK TABLE demo_orders TO SCN v_scn;'
        ],
        sqlId: '—',
        plan: [],
        out: [
          'AS OF SCN 2643589 看到 PAID 订单数=5000',
          'order_id=1 在事故区间的版本数=2',
          'FLASHBACK TABLE 完成，PAID 订单数恢复为=5000'
        ],
        result: 'PAID 订单数 = 5000（恢复完成）',
        bench: '发现与恢复在同一块 PL/SQL 里连续完成',
        note: '先证明「原来是多少」，再证明「现在恢复成多少」。'
      },
      chain: [
        { k: '事故前', v: '5,000' },
        { k: '误 UPDATE 并 COMMIT 后', v: '4,972', tone: 'bad' },
        { k: 'AS OF SCN 2643589 看到', v: '5,000', tone: 'info' },
        { k: 'FLASHBACK TABLE 之后', v: '5,000', tone: 'good' }
      ],
      verdict: '误提交把 5,000 单变成 4,972 单；AS OF SCN 先定损，FLASHBACK TABLE 秒级恢复 5,000 单，健康巡检 3 项全 OK（invalid objects = 0）。',
      facts: [
        'FOR UPDATE + SAVEPOINT：并发扣库存防超卖，失败只回滚最小粒度',
        '成功下单 order_id=100001、库存 511；库存不足触发预期异常 ORA-20051',
        'FBA 长期保留与 26ai AC/TAC 连续运行，以 DBA 注释片段给出完整配置'
      ]
    },
    {
      id: '06', en: 'Design for Portability', zh: '为可移植性而设计',
      doc: DOC_BASE + 'GUID-55115871-8BC9-469E-B336-53935BF7F698',
      script: 'sql/06_portability.sql', log: 'results/docker-19c/06_portability.log',
      tagline: '跨 OS、跨语言高度一致：把厂商细节关进一个包。',
      problem: 'Python 与 Java 两个前端都要下单：怎么保证两端输出一致，换操作系统也不用改代码？',
      bad: {
        tag: '反例', title: '每个客户端自己拼 SQL、写路径、算时间',
        sql: [
          '-- Python 版：INSERT … demo_order_seq.NEXTVAL, SYSDATE … FOR UPDATE',
          '-- Java 版  ：再写一遍 FOR UPDATE + JSON_OBJECT 的业务逻辑',
          "-- 导出路径硬编码：'/home/oracle/export/order_100002.json'",
          '-- 日期格式、序列名、锁策略散落在每一种语言里'
        ],
        sqlId: '—',
        plan: [],
        out: ['两份业务逻辑：改一处要改 N 种语言；换 OS 路径直接失效'],
        result: '两端输出可能不一致',
        bench: '—',
        note: '数据逻辑被复制到了每一个客户端。'
      },
      good: {
        tag: '正例', title: '稳定 API 包 demo_order_api + DIRECTORY 对象',
        sql: [
          '-- SYSDATE / SEQUENCE / FOR UPDATE / JSON_OBJECT 全关在包里',
          '-- 客户端只会说"下一单"和"给我 JSON"：',
          'SELECT demo_order_api.create_order(7, 1, 3)      FROM dual;  -- → 100002',
          'SELECT demo_order_api.get_order_json(100002)     FROM dual;',
          'BEGIN demo_order_api.cancel_order(100002); END;',
          '/',
          '-- 路径交给 DIRECTORY 对象：CREATE DIRECTORY demo_export_dir AS …（由 DBA 建）'
        ],
        sqlId: '—',
        plan: [],
        out: [
          'Python 与 Java 输出一致：order_id=100002',
          '{"order_id":100002,"amount":173.97}，可取消',
          'ANSI 与 Oracle 两种日期表达式都返回 2026'
        ],
        result: '跨语言输出逐字一致',
        bench: '换语言、换 OS，只换客户端，不换数据逻辑',
        note: '契约包 = 可移植性边界层。'
      },
      verdict: '两个语言客户端调用同一个 demo_order_api，输出一致（order 100002 / amount 173.97）；文件路径交给 DIRECTORY 对象，OS 路径不再写进代码。',
      facts: [
        'DEMO_ORDER_API 包与包体编译成功；create_order(7,1,3) 生成 order 100002',
        '数据库版本 19c、兼容参数 19.0.0.0；ANSI 与 Oracle 日期表达式均返回 2026',
        'ALL_DIRECTORIES / USER_DIRECTORIES 查询 0 行：提示由 DBA 创建目录对象'
      ]
    },
    {
      id: '07', en: 'Design for Diagnosability', zh: '为可诊断性而设计',
      doc: DOC_BASE + 'GUID-FB58F267-B1AB-404A-9178-DE526F563AF4',
      script: 'sql/07_diagnosability.sql', log: 'results/docker-19c/07_diagnosability.log',
      tagline: '出问题之前先有埋点：黑匣子 + 结构化的错误证据。',
      problem: '批量加载里混进 2 行坏数据：怎么不中断整批，还能事后查到是哪两行、错在哪？',
      bad: {
        tag: '反例', title: '一条坏数据，整批回滚',
        sql: [
          'INSERT INTO demo_inventory (prod_id, qty_available)',
          'SELECT prod_id, qty FROM external_stage;',
          '-- 第 2 行违反 CHECK、第 3 行外键不存在 → 整条 INSERT 失败',
          '-- 只留下一句 ORA 错误，不知道是哪一行、不知道原值'
        ],
        sqlId: '—',
        plan: [],
        out: ['整批回滚，业务停摆，排查只能靠猜'],
        result: '失败，且没有证据',
        bench: '—',
        note: '错误信息 ≠ 错误证据。'
      },
      good: {
        tag: '正例', title: 'LOG ERRORS：坏行进 ERR$_ 表，好数据照常入库',
        sql: [
          'INSERT INTO demo_inventory (prod_id, qty_available)',
          'SELECT prod_id, qty FROM external_stage',
          "LOG ERRORS INTO err$_demo_inventory ('DEMO_IMPORT_2026')",
          'REJECT LIMIT UNLIMITED;',
          '',
          'SELECT ora_err_number$, ora_err_mesg$, ora_err_tag$',
          'FROM   err$_demo_inventory;'
        ],
        sqlId: '—',
        plan: [],
        out: [
          'ERR$_DEMO_INVENTORY：2 条坏数据（ORA-02290、ORA-02291），TAG=DEMO_IMPORT_2026',
          '好数据全部入库，错误码 + 原始行 + TAG 全部可查询'
        ],
        result: '2 条坏数据留痕，批量加载不中断',
        bench: '—',
        note: '事后可以按 TAG 精确定位并重放坏行。'
      },
      verdict: '同样 2 条坏数据：整批失败 vs 好数据入库 + ERR$_ 表留下 ORA-02290 / ORA-02291 与 TAG；主动巡检 6 行全部 OK。',
      facts: [
        'DBMS_APPLICATION_INFO 埋点：V$SQL 按 MODULE/ACTION 归属（rows=50000）',
        '带 TRACEFILE_IDENTIFIER 的 SQL Trace：ORCLCDB_ora_3510_DEMO26_SLOW_REPORT.trc，V$DIAG_INFO 定位 ADR',
        '巡检 6 行：invalid objects=0 / unusable indexes=0 / disabled constraints=0'
      ]
    },
    {
      id: '08', en: 'Design for Special Environments', zh: '为特殊环境而设计',
      doc: DOC_BASE + 'GUID-D2EBDB2F-D7DD-4B67-8646-56F1B9DCA121',
      script: 'sql/08_special_environments.sql', log: 'results/docker-19c/08_special_environments.log',
      tagline: 'OLTP 与 DW 的优化方向正好相反：一个求稳，一个求吞吐。',
      problem: '同一份零售数据：下单交易和算账报表，应该用同一种物理设计吗？',
      bad: {
        tag: 'OLTP 方案', title: '3NF + 少索引 + 单行 DML + 定期归档',
        sql: [
          '-- 下单：单行 INSERT / 主键点查，短事务，尽快提交',
          "INSERT INTO demo_oltp_orders (order_id, cust_id, order_date, status, channel, amount, region)",
          "VALUES (100000 + i, 42, SYSTIMESTAMP, 'NEW', 'WEB', 199.00, 'EAST');",
          '',
          '-- 历史数据定期归档，在线表只留热数据：',
          'INSERT INTO demo_orders_archive SELECT * FROM demo_oltp_orders',
          ' WHERE order_date < ADD_MONTHS(TRUNC(SYSDATE), -6);'
        ],
        sqlId: '—',
        plan: [{ op: 'NESTED LOOPS + 唯一 / 范围索引扫描', name: 'DEMO_OLTP_ORDERS', ar: 1, buf: 13, time: '00:00:00.01', starts: '1' }],
        out: [
          '500 次单行 INSERT 0.010 s；500 次主键点查 0.010 s',
          '加载 2,532 行，归档 2,626 行后在线 2,874 行'
        ],
        result: '12 索引 / 6 表 / 3NF',
        bench: '基准：52 行 / 0.032 ms/call',
        note: '索引少而精，保护并发写入；位图索引绝不放在这里。'
      },
      good: {
        tag: 'DW 方案', title: '星型模型 + 位图索引 + 派生字段 + 批量 ETL',
        sql: [
          '-- 批量装载：MERGE 增量 + 直接路径，维度/事实分离',
          'MERGE INTO demo_dw_fact_sales f USING stg_sales s ON (f.sale_id = s.sale_id)',
          'WHEN MATCHED THEN UPDATE SET f.amount = s.amount',
          'WHEN NOT MATCHED THEN INSERT (f.sale_id, f.prod_id, f.region, f.channel, f.amount)',
          'VALUES (s.sale_id, s.prod_id, s.region, s.channel, s.amount);',
          '',
          '-- 即席分析：ROLLUP 一次拿到全部小计',
          'SELECT d.cal_year, p.category, f.channel, SUM(f.amount)',
          'FROM   demo_dw_fact_sales f',
          'JOIN   demo_dw_dim_date d    ON d.month_key = f.month_key',
          'JOIN   demo_dw_dim_product p ON p.prod_id  = f.prod_id',
          "WHERE  f.region = 'EAST'",
          'GROUP  BY ROLLUP(d.cal_year, p.category, f.channel);'
        ],
        sqlId: '—',
        plan: [{ op: 'SORT GROUP BY ROLLUP + HASH JOIN + TABLE ACCESS FULL', name: 'DEMO_DW_FACT_SALES', ar: 40, buf: 1226, time: '00:00:00.01', starts: '1' }],
        out: [
          '星型事实表 200,000 行；MERGE 装载 547 行',
          '位图索引：DEMO_DW_BIX_CHANNEL / REGION / MONTH'
        ],
        result: '7 索引 / 4 表 / STAR_SCHEMA',
        bench: 'ROLLUP 计划 40 行 / 1,226 Buffers',
        note: '位图索引、派生字段、批量 ETL 只属于数据仓库。'
      },
      compare: [
        { k: 'OLTP', v: '12 索引 / 6 表 / 3NF' },
        { k: 'DATA_WAREHOUSE', v: '7 索引 / 4 表 / STAR_SCHEMA' }
      ],
      verdict: '同一份零售数据两套物理设计：OLTP 用 3NF 和 12 个索引保住并发写入（点查 13 Buffers）；DW 用星型 + 位图 + 批量 ETL 换吞吐（ROLLUP 40 行 / 1,226 Buffers）。',
      facts: [
        'OLTP：500 次单行 INSERT 0.010 s、500 次主键点查 0.010 s',
        'DW：事实表 200,000 行、MERGE 547 行、ROLLUP 40 行 / 1,226 Buffers',
        '对照表 DEMO_ENV_COMPARE 写入两行结论，索引数由 USER_INDEXES 实测'
      ]
    },
    {
      id: '09', en: 'Features for Special Scenarios', zh: '特殊场景特性',
      doc: DOC_BASE + 'GUID-EE8C91F4-D512-4AAA-8D2E-D4B44A768574',
      script: 'sql/09_special_scenarios.sql', log: 'results/docker-19c/09_special_scenarios.log',
      tagline: '四件趁手武器：解析函数、物化视图、分区、有效时间。',
      problem: '50 个商品都要「最新价格」，再让 20 万行报表秒开 —— 而且应用 SQL 一字不改。',
      bad: {
        tag: '反例', title: '相关子查询：每行再查一次 MAX(upd_time)',
        sql: [
          'SELECT t1.prod_id, t1.price, t1.upd_time',
          'FROM   demo_price_history t1',
          'WHERE  t1.upd_time = (SELECT MAX(t2.upd_time)',
          '                      FROM   demo_price_history t2',
          '                      WHERE  t2.prod_id = t1.prod_id);'
        ],
        sqlId: 'ckr31c17nmw9k',
        plan: [{ op: 'HASH JOIN + VIEW VW_SQ_1 + INDEX FULL SCAN', name: 'DEMO_PRICE_HIST_PK', ar: 50, buf: 8, time: '00:00:00.01', starts: '1' }],
        result: '50 行（每商品最新价）',
        bench: 'demo_bench_count ×10 → 0.000 ms/call',
        note: '子查询步骤的 Starts 会随行数线性增长（300 行价史 → 近 300 次）。'
      },
      good: {
        tag: '正例', title: 'MAX() OVER (PARTITION BY)：一次扫描搞定',
        sql: [
          'SELECT prod_id, price, upd_time',
          'FROM ( SELECT t.*, MAX(upd_time) OVER (PARTITION BY prod_id) AS max_time',
          '       FROM demo_price_history t )',
          'WHERE upd_time = max_time;'
        ],
        sqlId: '0m1xmus4229rc',
        plan: [{ op: 'WINDOW BUFFER + INDEX FULL SCAN', name: 'DEMO_PRICE_HIST_PK', ar: 50, buf: 2, time: '00:00:00.01', starts: '1' }],
        result: '50 行（同样结果）',
        bench: 'demo_bench_count ×10 → 0.000 ms/call',
        note: '一次扫描内完成分组求最大，不再逐行回头查。'
      },
      metric: { label: '逻辑读 Buffers（越低越好）', bad: 8, good: 2 },
      verdict: '同样的 50 行：8 → 2 Buffers；再把 20 万行聚合报表交给物化视图 + 查询重写，计划直接变成 MAT_VIEW REWRITE ACCESS FULL DEMO_SALES_MV（300 行 / 20 Buffers，0.024 → 0.000 ms/call）。',
      facts: [
        '分区裁剪 PARTITION RANGE ITERATOR：7,123 行 / 43 Buffers；本地索引与 DROP PARTITION 瞬时清理',
        'Temporal Validity：AS OF PERIOD FOR 三个业务日期价格 99 / 109 / 119；VERSIONS PERIOD FOR 看全部版本',
        '会话可见性：ALL=4 个版本、CURRENT=119、AS OF 2025-09-01=109；MV FAST 刷新后当月 EAST/WEB cnt=594'
      ]
    }
  ];

  /* ----------------------------- 日志（9 + 1） ----------------------------- */
  const logs = [
    { file: '01_performance.log', script: '01_performance.sql', theme: '01', bytes: 18756, lines: 291, plans: 5,
      key: 'BAD 142 Buffers vs GOOD 2 Buffers；函数索引 2 Buffers；相关子查询 18 vs 窗口函数 143 Buffers；4 个 benchmark（54 / 54 / 2000 / 2000 行，0.003 / 0.000 / 0.000 / 0.008 ms/call）' },
    { file: '02_scalability.log', script: '02_scalability.sql', theme: '02', bytes: 14146, lines: 189, plans: 3,
      key: '字面量 300 条 / 0.200 s vs 绑定变量 1 条 / 0.000 s；共享池 BIND_VARIABLE 5 个 SQL_ID / 303 次、LITERAL_SQL 301 / 301；裁剪 44 vs 全分区 1,199 Buffers；PARALLEL(4) 含 PX COORDINATOR' },
    { file: '03_extensibility.log', script: '03_extensibility.sql', theme: '03', bytes: 7558, lines: 201, plans: 1,
      key: 'ADT：CNY 417.53 → 换 TYPE BODY 后 CNY 408.83 → ADD MEMBER 后含税 USD 65.53；UDF VIP 应付 46924.5 → 37539.5；中位数 4 行；Oracle Text DOMAIN INDEX 10 行 / 11 Buffers' },
    { file: '04_security.log', script: '04_security.sql', theme: '04', bytes: 2802, lines: 125, plans: 0,
      key: '注入 / 安全查询返回行数依次 1 / 2000 / 1 / 0；VPD 策略启用（demo26 查询 0 rows 为预期）；Redaction 启用；统一审计；清理后 3 个视图重新编译为 VALID' },
    { file: '05_availability.log', script: '05_availability.sql', theme: '05', bytes: 1838, lines: 56, plans: 0,
      key: '下单 order_id=100001、库存 511、库存不足抛预期 ORA-20051；PAID 5000 → 4972 → AS OF SCN 5000 → FLASHBACK 5000；巡检 3 项全 OK（invalid objects=0）' },
    { file: '06_portability.log', script: '06_portability.sql', theme: '06', bytes: 1766, lines: 57, plans: 0,
      key: '包与包体编译成功；create_order(7,1,3) → order 100002、JSON amount=173.97 并可取消；版本 19c / 兼容 19.0.0.0；ANSI 与 Oracle 日期都返回 2026；DIRECTORY 查询 0 行' },
    { file: '07_diagnosability.log', script: '07_diagnosability.sql', theme: '07', bytes: 3362, lines: 91, plans: 0,
      key: 'MODULE/ACTION 与 V$SQL 归属成功（rows=50000）；Trace 文件名 ORCLCDB_ora_3510_DEMO26_SLOW_REPORT.trc；LOG ERRORS 记录 2 条预期坏数据（ORA-02290 / ORA-02291）；巡检 6 行全部 OK' },
    { file: '08_special_environments.log', script: '08_special_environments.sql', theme: '08', bytes: 16989, lines: 291, plans: 2,
      key: 'OLTP 2,532 行加载、归档 2,626 行后在线 2,874；500 次单行 INSERT 0.010 s、点查 0.010 s；OLTP 计划 13 Buffers；DW 事实表 200,000 行 / MERGE 547 行 / ROLLUP 40 行 / 1,226 Buffers；对照 OLTP 12 索引 vs DW 7 索引' },
    { file: '09_special_scenarios.log', script: '09_special_scenarios.sql', theme: '09', bytes: 47839, lines: 718, plans: 4,
      key: '相关子查询 8 vs 窗口函数 2 Buffers；MV 重写 MAT_VIEW REWRITE ACCESS FULL DEMO_SALES_MV（300 行 / 20 Buffers）；BEFORE 0.024 → AFTER 0.000 ms/call；裁剪 43 Buffers；MV FAST 刷新当月 EAST/WEB cnt=594；Temporal ALL=4 / CURRENT=119 / ASOF 2025-09-01=109' },
    { file: '_sqlcl_console.log', script: '（SQLcl 控制台）', theme: null, bytes: 115391, lines: 2034, plans: 15,
      key: '本次 SQLcl 21.4 完整控制台输出：01~09 一次性跑完，与 9 个 SPOOL 日志互为对照；含全部 15 组 PLAN_TABLE_OUTPUT' }
  ].map((l) => Object.assign(l, {
    url: gh('results/docker-19c/' + l.file),
    raw: raw('results/docker-19c/' + l.file)
  }));

  /* ----------------------------- 15 组真实执行计划核验表 ----------------------------- */
  const plans = [
    { script: '01', idx: 1, op: 'TABLE ACCESS FULL DEMO_ORDERS（TO_CHAR 谓词）', ar: '54', buf: 142, log: '01_performance.log' },
    { script: '01', idx: 2, op: 'INDEX RANGE SCAN DEMO_IX_ORDERS_DT', ar: '54', buf: 2, log: '01_performance.log' },
    { script: '01', idx: 3, op: 'INDEX RANGE SCAN DEMO_IX_ORDERS_DAY_FBI（函数索引）', ar: '54', buf: 2, log: '01_performance.log' },
    { script: '01', idx: 4, op: 'INDEX FAST FULL SCAN SYS_C008837（相关子查询计数）', ar: '2,000', buf: 18, log: '01_performance.log' },
    { script: '01', idx: 5, op: 'WINDOW SORT PUSHED RANK + TABLE ACCESS FULL DEMO_ORDERS', ar: '2,000', buf: 143, log: '01_performance.log' },
    { script: '02', idx: 1, op: 'PARTITION RANGE ITERATOR（Pstart/Pstop = KEY）', ar: '7,123', buf: 44, log: '02_scalability.log' },
    { script: '02', idx: 2, op: 'PARTITION RANGE ALL + TABLE ACCESS FULL（Starts=25）', ar: '66,666', buf: 1199, log: '02_scalability.log' },
    { script: '02', idx: 3, op: 'PX COORDINATOR / PX BLOCK ITERATOR（DOP=4）', ar: '4', buf: 75, log: '02_scalability.log' },
    { script: '03', idx: 1, op: 'DOMAIN INDEX DEMO_IX_PRODUCTS_DESC', ar: '10', buf: 11, log: '03_extensibility.log' },
    { script: '08', idx: 1, op: 'OLTP NESTED LOOPS + 唯一 / 范围索引扫描', ar: '1', buf: 13, log: '08_special_environments.log' },
    { script: '08', idx: 2, op: 'SORT GROUP BY ROLLUP + HASH JOIN + TABLE ACCESS FULL DEMO_DW_FACT_SALES', ar: '40', buf: 1226, log: '08_special_environments.log' },
    { script: '09', idx: 1, op: 'HASH JOIN + VIEW VW_SQ_1 + INDEX FULL SCAN DEMO_PRICE_HIST_PK', ar: '50', buf: 8, log: '09_special_scenarios.log' },
    { script: '09', idx: 2, op: 'WINDOW BUFFER + INDEX FULL SCAN DEMO_PRICE_HIST_PK', ar: '50', buf: 2, log: '09_special_scenarios.log' },
    { script: '09', idx: 3, op: 'MAT_VIEW REWRITE ACCESS FULL DEMO_SALES_MV', ar: '300', buf: 20, log: '09_special_scenarios.log' },
    { script: '09', idx: 4, op: 'PARTITION RANGE ITERATOR（Pstart/Pstop = KEY）', ar: '7,123', buf: 43, log: '09_special_scenarios.log' }
  ];

  /* ----------------------------- 演示数据规模（00_setup.sql 初始化） ----------------------------- */
  const dataScale = [
    { tbl: 'DEMO_CUSTOMERS', rows: 2000, note: '4 区域 × 4 会员等级；含 PII 与 JSON 载荷' },
    { tbl: 'DEMO_PRODUCTS', rows: 50, note: '5 个品类' },
    { tbl: 'DEMO_INVENTORY', rows: 50, note: '每商品一行库存' },
    { tbl: 'DEMO_ORDERS', rows: 20000, note: '覆盖 365 天，当天订单 54 行' },
    { tbl: 'DEMO_ORDER_ITEMS', rows: 40000, note: '每单约 2 行' },
    { tbl: 'DEMO_SALES', rows: 200000, note: '普通堆表，覆盖约 730 天' },
    { tbl: 'DEMO_SALES_PART', rows: 200000, note: 'INTERVAL 月分区，自动 25 个分区' },
    { tbl: 'DEMO_PRICE_HISTORY', rows: 300, note: '每商品 6 个历史价格版本' }
  ];

  window.ODFB = {
    GH, RAW, gh, raw,
    repo: 'https://github.com/guestart/odfb',
    repoTree: (dir) => 'https://github.com/guestart/odfb/tree/main/' + encodeURI(dir),
    readme: gh('README.md'),
    readmeEn: gh('README.en.md'),
    webDemo: gh('web/index.html'),
    themes, comics, videos, logs, plans, dataScale
  };
})();