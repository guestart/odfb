/* =========================================================================
   ODFB · 页面交互
   ========================================================================= */
(function () {
  'use strict';

  const O = window.ODFB;
  const LOGS = window.ODFB_LOGS || {};
  const $ = (sel, root) => (root || document).querySelector(sel);
  const $$ = (sel, root) => Array.from((root || document).querySelectorAll(sel));
  const pad2 = (n) => String(n).padStart(2, '0');
  const fmt = (n) => Number(n).toLocaleString('en-US');
  const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const REDUCED = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  /* ======================================================================
     一、动漫 / 视频卡片
     ====================================================================== */
  function renderComics() {
    const grid = $('#comicGrid');
    grid.innerHTML = O.comics.map((c) => `
      <article class="comic-card">
        <button type="button" class="comic-cover" data-comic-open="${c.n}" aria-label="翻开《${esc(c.title)}》前 3 页预览">
          <span class="issue-badge">ISSUE ${pad2(c.n)}</span>
          <span class="theme-badge">主题 ${pad2(c.theme)}${c.n === 10 ? ' · 番外' : ''}</span>
          <img src="${c.cover}" alt="《${esc(c.title)}》漫画封面" loading="lazy" width="1120" height="630">
        </button>
        <div class="comic-body">
          <h3 class="comic-title">${esc(c.title)}</h3>
          <p class="comic-blurb">${esc(c.blurb)}</p>
          <div class="comic-meta"><span>${c.pages} 页 PDF</span><span>${c.mb} MB</span><span>2688×1512</span></div>
          <div class="comic-actions">
            <button type="button" class="btn btn-sm btn-line" data-comic-open="${c.n}">翻开前 3 页</button>
            <a class="btn btn-sm btn-line" href="${c.url}" target="_blank" rel="noopener">PDF ↗</a>
          </div>
        </div>
      </article>`).join('');
  }

  function renderVideos() {
    const grid = $('#videoGrid');
    grid.innerHTML = O.videos.map((v) => `
      <article class="video-card">
        <button type="button" class="video-poster" data-video-open="${v.n}" aria-label="播放《${esc(v.title)}》">
          <img src="${v.poster}" alt="《${esc(v.title)}》视频封面" loading="lazy" width="960" height="540">
          <span class="play-ring" aria-hidden="true"><svg viewBox="0 0 24 24"><path d="M8 5v14l11-7z"/></svg></span>
          <span class="dur-badge">${v.dur}</span>
        </button>
        <div class="video-body">
          <h3 class="video-title">${esc(v.title)}</h3>
          <div class="video-meta"><span>EP ${pad2(v.n)}</span><span>${v.mb} MB</span><span>1280×720 · H.264</span><span>主题 ${pad2(v.theme)}</span></div>
        </div>
      </article>`).join('');
  }

  /* ======================================================================
     二、SQL 实验室
     ====================================================================== */
  const SQL_KW = /^(SELECT|FROM|WHERE|AND|OR|NOT|NULL|IS|IN|AS|ON|JOIN|LEFT|RIGHT|INNER|OUTER|FULL|GROUP|BY|ORDER|HAVING|UNION|ALL|DISTINCT|INSERT|INTO|VALUES|UPDATE|SET|DELETE|MERGE|USING|WHEN|MATCHED|THEN|ELSE|END|BEGIN|DECLARE|IF|LOOP|FOR|WHILE|EXCEPTION|RAISE|RETURN|CREATE|REPLACE|TYPE|BODY|MEMBER|FUNCTION|PROCEDURE|PACKAGE|TABLE|INDEX|VIEW|MATERIALIZED|ALTER|ADD|DROP|GRANT|REVOKE|COMMIT|ROLLBACK|SAVEPOINT|EXECUTE|IMMEDIATE|LOG|ERRORS|REJECT|LIMIT|UNLIMITED|FLASHBACK|TO|SCN|OF|PERIOD|PARTITION|OVER|ROLLUP|CASE|CONSTRAINT|PRIMARY|KEY|FOREIGN|REFERENCES|CHECK|DEFAULT|NUMBER|VARCHAR2|DATE|TIMESTAMP|CLOB|WITH|ASC|DESC|BETWEEN|LIKE|EXISTS|USING)$/i;
  const SQL_FN = /^(COUNT|SUM|MAX|MIN|AVG|ROUND|TRUNC|TO_CHAR|TO_DATE|SYSDATE|SYSTIMESTAMP|CURRENT_DATE|NVL|NVL2|COALESCE|ADD_MONTHS|ROW_NUMBER|RANK|DENSE_RANK|NTILE|LAG|LEAD|FIRST_VALUE|LAST_VALUE|JSON_OBJECT|JSON_VALUE|JSON_ARRAY|EXTRACT|CAST|UPPER|LOWER|LENGTH|SUBSTR|DECODE|RAISE_APPLICATION_ERROR|DBMS_OUTPUT|PUT_LINE)$/i;

  function hlSqlLine(line) {
    const re = /(\/\*[\s\S]*?\*\/|--.*$)|('(?:[^']|'')*')|(\b[A-Za-z_][A-Za-z0-9_$#]*\b)|(\d[\d.,]*)/g;
    let out = '', last = 0, m;
    while ((m = re.exec(line)) !== null) {
      out += esc(line.slice(last, m.index));
      if (m[1]) out += `<span class="c">${esc(m[1])}</span>`;
      else if (m[2]) out += `<span class="s">${esc(m[2])}</span>`;
      else if (m[3]) {
        const w = m[3];
        if (SQL_KW.test(w)) out += `<span class="k">${esc(w)}</span>`;
        else if (SQL_FN.test(w)) out += `<span class="f">${esc(w)}</span>`;
        else out += esc(w);
      } else out += `<span class="n">${esc(m[4])}</span>`;
      last = m.index + m[0].length;
      if (m[0].length === 0) re.lastIndex++;
    }
    return out + esc(line.slice(last));
  }

  const lab = { index: 0, runToken: 0 };

  function renderLabTabs() {
    $('#sqlTabs').innerHTML = O.themes.map((t, i) => `
      <button type="button" class="lab-tab" role="tab" id="labtab-${t.id}" data-tab="${i}"
        aria-selected="${i === lab.index}" aria-controls="sqlPanel" tabindex="${i === lab.index ? 0 : -1}">
        <i>${t.id}</i>${esc(t.zh)}
      </button>`).join('');
  }

  function sideHtml(which, s) {
    const plan = s.plan && s.plan.length ? s.plan[0] : null;
    const chips = [];
    if (plan) {
      chips.push(`<span class="chip chip-main">${esc(plan.op)} ${esc(plan.name)}</span>`);
      chips.push(`<span class="chip">A-Rows ${esc(String(plan.ar))}</span>`);
      chips.push(`<span class="chip">Buffers ${esc(String(plan.buf))}</span>`);
      chips.push(`<span class="chip">A-Time ${esc(plan.time)}</span>`);
    }
    chips.push(`<span class="chip chip-main">${esc(s.result)}</span>`);
    chips.push(`<span class="chip">基准 ${esc(s.bench)}</span>`);
    const codeHtml = s.sql.map((ln) => hlSqlLine(ln)).join('\n');
    return `
      <section class="side side-${which}" data-side="${which}">
        <div class="side-head">
          <span class="side-tag">${esc(s.tag)}</span>
          <h4>${esc(s.title)}</h4>
          <button type="button" class="run-btn" data-run="${which}">▶ 运行</button>
        </div>
        <pre class="code" aria-label="${which === 'bad' ? '反例' : '正例'} SQL">${codeHtml}</pre>
        <div class="side-summary">${chips.join('')}</div>
        <p class="side-note">${esc(s.note)}</p>
        <div class="runlog" data-runlog aria-live="polite"></div>
      </section>`;
  }

  function compareHtml(t) {
    if (t.metric) {
      const m = t.metric, unit = m.unit || '';
      const max = Math.max(m.bad, m.good, 1);
      const wBad = m.bad === 0 ? 0 : Math.max(2, (m.bad / max) * 100);
      const wGood = m.good === 0 ? 0 : Math.max(2, (m.good / max) * 100);
      const drop = m.bad > 0 && m.good < m.bad ? `↓ ${(((m.bad - m.good) / m.bad) * 100).toFixed(1)}%` : '';
      return `
        <div class="lab-compare">
          <p class="cmp-title">对照 · ${esc(m.label)}</p>
          <div class="cmp-row bad">
            <span class="cmp-tag">${esc(t.bad.tag)}</span>
            <span class="cmp-track"><i class="cmp-fill" data-w="${wBad.toFixed(1)}"></i></span>
            <span class="cmp-val">${fmt(m.bad)}${unit}</span>
          </div>
          <div class="cmp-row good">
            <span class="cmp-tag">${esc(t.good.tag)}</span>
            <span class="cmp-track"><i class="cmp-fill" data-w="${wGood.toFixed(1)}"></i></span>
            <span class="cmp-val">${fmt(m.good)}${unit}${drop ? `<small>${drop}</small>` : ''}</span>
          </div>
        </div>`;
    }
    if (t.chain) {
      return `
        <div class="lab-compare">
          <p class="cmp-title">时间线 · PAID 订单数</p>
          <div class="chain">
            ${t.chain.map((c) => `<div class="chain-item ${c.tone || ''}"><span>${esc(c.k)}</span><b>${esc(c.v)}</b></div>`).join('')}
          </div>
        </div>`;
    }
    if (t.compare) {
      return `
        <div class="lab-compare">
          <p class="cmp-title">两套物理设计 · 同一份零售数据</p>
          <div class="compare-chips">
            ${t.compare.map((c) => `<div class="cc-item"><span>${esc(c.k)}</span><b>${esc(c.v)}</b></div>`).join('')}
          </div>
        </div>`;
    }
    const items = [t.good.result].concat((t.good.out || []).slice(0, 2));
    return `
      <div class="lab-compare">
        <p class="cmp-title">验证点 · 实测输出</p>
        <div class="compare-chips">
          ${items.map((s, i) => `<div class="cc-item"><span>${i === 0 ? '实测结果' : '关键输出 ' + i}</span><b>${esc(s)}</b></div>`).join('')}
        </div>
      </div>`;
  }

  function renderLabPanel() {
    const t = O.themes[lab.index];
    const panel = $('#sqlPanel');
    const themeComics = O.comics.filter((c) => c.theme === Number(t.id));
    const themeVideos = O.videos.filter((v) => v.theme === Number(t.id));

    panel.innerHTML = `
      <div class="lab-head">
        <div class="lab-title">
          <span class="lab-num">${t.id}</span>
          <div>
            <h3>${esc(t.en)}<em>${esc(t.zh)}</em></h3>
            <p class="lab-tagline">${esc(t.tagline)}</p>
          </div>
        </div>
        <div class="lab-links">
          <button type="button" class="btn btn-sm btn-primary" data-runboth>▶ 一键对打</button>
          <a class="btn btn-sm btn-line" href="${t.doc}" target="_blank" rel="noopener">文档小节 ↗</a>
          <a class="btn btn-sm btn-line" href="${O.gh(t.script)}" target="_blank" rel="noopener">${esc(t.script.split('/').pop())} ↗</a>
          <a class="btn btn-sm btn-line" href="${O.gh(t.log)}" target="_blank" rel="noopener">实测日志 ↗</a>
        </div>
      </div>
      <p class="lab-problem"><b>业务问题</b>${esc(t.problem)}</p>
      <div class="lab-pair">
        ${sideHtml('bad', t.bad)}
        ${sideHtml('good', t.good)}
      </div>
      ${compareHtml(t)}
      <div class="verdict"><span>对照结论</span><p>${esc(t.verdict)}</p></div>
      <ul class="lab-facts">${t.facts.map((f) => `<li>${esc(f)}</li>`).join('')}</ul>
      <div class="lab-extra">
        <span>同名故事：</span>
        ${themeComics.map((c) => `<a href="${c.url}" target="_blank" rel="noopener">🎬 漫画 ISSUE ${pad2(c.n)}《${esc(c.title)}》 ↗</a>`).join('')}
        ${themeVideos.map((v) => `<a href="${v.url}" target="_blank" rel="noopener">▶ 视频 EP ${pad2(v.n)}（${v.dur}） ↗</a>`).join('')}
      </div>`;

    // 首次渲染后播放一次对比条动画
    requestAnimationFrame(() => requestAnimationFrame(() => animateCompare()));
  }

  function selectLab(i, scroll) {
    lab.index = i;
    lab.runToken++;
    $$('.lab-tab').forEach((b, k) => {
      b.setAttribute('aria-selected', String(k === i));
      b.tabIndex = k === i ? 0 : -1;
    });
    renderLabPanel();
    if (scroll) $('#sql').scrollIntoView({ behavior: REDUCED ? 'auto' : 'smooth', block: 'start' });
  }

  function animateCompare() {
    $$('.cmp-fill').forEach((el) => {
      const w = el.getAttribute('data-w') + '%';
      if (REDUCED) { el.style.width = w; return; }
      el.style.width = '0%';
      setTimeout(() => { el.style.width = w; }, 80);
    });
  }

  function countUp(el, to, ms) {
    if (REDUCED) { el.textContent = fmt(to); return; }
    const start = performance.now();
    const dur = ms || 620;
    function tick(now) {
      const p = Math.min(1, (now - start) / dur);
      const eased = 1 - Math.pow(1 - p, 3);
      el.textContent = fmt(Math.round(to * eased));
      if (p < 1) requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
  }

  function runSide(which) {
    return new Promise((resolve) => {
      const t = O.themes[lab.index];
      const s = t[which];
      const sideEl = $(`.side-${which}`, $('#sqlPanel'));
      if (!sideEl) return resolve();
      const log = $('[data-runlog]', sideEl);
      const btn = $('[data-run]', sideEl);
      const code = $('.code', sideEl);
      const token = ++lab.runToken;

      sideEl.classList.add('ran');
      code.classList.add('executing');
      btn.disabled = true;
      btn.textContent = '⟳ 执行中…';
      log.innerHTML = '';

      const steps = [];
      steps.push({ cls: 'rl-head', html: `— 回放 ${t.id} · ${esc(s.tag)} · Oracle 19c 实测结果 —` });
      steps.push({ cls: 'rl-sql', html: `SQL_ID ${esc(s.sqlId)} · child 0 · 解析 → 优化 → 执行` });
      (s.plan || []).forEach((p) => {
        const maxBuf = Math.max(1, ...((t.bad.plan || []).concat(t.good.plan || []).map((x) => x.buf)));
        const w = Math.max(4, Math.round((p.buf / maxBuf) * 100));
        steps.push({
          cls: 'rl-plan',
          html: `<span class="op">▸ ${esc(p.op)}</span><span class="nm">${esc(p.name)}</span>` +
                `<span class="ar">A-Rows <b data-count="${p.ar}">0</b></span>` +
                `<span class="buf"><span class="minibar"><i data-w="${w}"></i></span>Buffers <b data-count="${p.buf}">0</b></span>` +
                `<span class="ar">Starts ${esc(p.starts || '1')}</span><span class="ar">A-Time ${esc(p.time)}</span>`
        });
      });
      (s.out || []).forEach((o) => steps.push({ cls: 'rl-sql', html: esc(o) }));
      steps.push({ cls: 'rl-res', html: `结果：${esc(s.result)}` });
      steps.push({ cls: 'rl-bench', html: `基准：${esc(s.bench)}` });

      let k = 0;
      const delay = REDUCED ? 30 : 330;
      function next() {
        if (token !== lab.runToken) return resolve();
        if (k >= steps.length) {
          code.classList.remove('executing');
          btn.disabled = false;
          btn.textContent = '↻ 重跑';
          animateCompare();
          setTimeout(resolve, REDUCED ? 10 : 260);
          return;
        }
        const st = steps[k++];
        const div = document.createElement('div');
        div.className = 'rl ' + st.cls;
        div.innerHTML = st.html;
        log.appendChild(div);
        if (st.cls === 'rl-plan') {
          $$('[data-count]', div).forEach((b, idx) => countUp(b, Number(b.getAttribute('data-count')), 620));
          const bar = $('.minibar i', div);
          if (bar) {
            if (REDUCED) bar.style.width = bar.getAttribute('data-w') + '%';
            else setTimeout(() => { bar.style.width = bar.getAttribute('data-w') + '%'; }, 120);
          }
        }
        log.scrollTop = log.scrollHeight;
        setTimeout(next, st.cls === 'rl-plan' ? delay + 380 : delay);
      }
      next();
    });
  }

  async function runBoth() {
    const btn = $('[data-runboth]');
    if (btn) btn.disabled = true;
    const token = lab.runToken + 1;
    await runSide('bad');
    if (token !== lab.runToken) { if (btn) btn.disabled = false; return; }
    await runSide('good');
    if (btn) btn.disabled = false;
  }

  /* ======================================================================
     三、日志查看器
     ====================================================================== */
  const logState = { file: '01_performance.log', term: '', matches: [], idx: -1 };

  function logMeta(file) { return O.logs.find((l) => l.file === file); }

  function renderLogList() {
    $('#logList').innerHTML = O.logs.map((l) => `
      <li>
        <button type="button" class="log-item ${l.theme ? '' : 'console'}" data-log="${esc(l.file)}"
          aria-current="${l.file === logState.file}">
          <span class="li-name">${l.theme ? `<em>${l.theme}</em>` : '<em>LOG</em>'}${esc(l.file.replace(/^_/, ''))}</span>
          <span class="li-meta">${fmt(l.bytes)} B · ${l.lines} 行 · 计划 ${l.plans} 组</span>
        </button>
      </li>`).join('');
  }

  function classifyLine(line) {
    if (/^===.*===\s*$/.test(line)) return 'sec';
    if (/^\s*\|/.test(line)) return 'plan';
    if (/^(SQL_ID|Plan hash value|PLAN_TABLE_OUTPUT)/.test(line)) return 'plan';
    if (/(ORA-\d{5}|PLS-\d{5}|SP2-\d{4}|Errors=\d+|Error starting at)/.test(line)) return 'err';
    if (/^(GOOD|PART Pruning|AS OF SCN|FLASHBACK TABLE 完成|ALL 可见|CURRENT 有效|ASOF )/.test(line.trim())) return 'ok';
    if (/^(Elapsed:|--|\s*$)/.test(line) || /^\s*_+\s*$/.test(line) || /^\d+ rows? selected\.?\s*$/.test(line.trim())) return 'dim';
    return '';
  }

  function getLines(file) {
    return (LOGS[file] || '').replace(/\r\n/g, '\n').split('\n');
  }

  function escRe(s) { return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); }

  function paintLog() {
    const lines = getLines(logState.file);
    const view = $('#logView');
    const term = logState.term;
    const re = term ? new RegExp(escRe(term), 'gi') : null;
    let mIndex = 0;
    const matchLines = [];

    const html = lines.map((line, i) => {
      let inner;
      if (re) {
        let out = '', last = 0, m;
        re.lastIndex = 0;
        while ((m = re.exec(line)) !== null) {
          if (m[0].length === 0) { re.lastIndex++; continue; }
          out += esc(line.slice(last, m.index));
          const isCur = mIndex === logState.idx;
          out += `<mark class="${isCur ? 'cur' : ''}" data-m="${mIndex}">${esc(m[0])}</mark>`;
          matchLines.push(i);
          mIndex++;
          last = m.index + m[0].length;
        }
        inner = out + esc(line.slice(last));
      } else {
        inner = esc(line);
      }
      const cls = classifyLine(line);
      return `<div class="ll ${cls}" data-i="${i}" id="LOG-L${i}"><span class="ln">${i + 1}</span><span class="lt">${inner || ' '}</span></div>`;
    }).join('');

    view.innerHTML = html;
    logState.matches = matchLines;
    updateSearchCount();
  }

  function updateSearchCount() {
    const el = $('#logSearchCount');
    if (!logState.term) { el.textContent = ''; return; }
    const total = logState.matches.length;
    el.textContent = total ? `${logState.idx + 1} / ${total}` : '无匹配';
  }

  function scrollToLine(i, flash) {
    const el = $(`#LOG-L${i}`);
    if (!el) return;
    el.scrollIntoView({ block: 'center', behavior: REDUCED ? 'auto' : 'smooth' });
    if (flash) {
      el.classList.add('jump');
      setTimeout(() => el.classList.remove('jump'), 1600);
    }
  }

  function scrollToMatch() {
    const cur = $('#logView mark.cur');
    if (cur) cur.scrollIntoView({ block: 'center', behavior: REDUCED ? 'auto' : 'smooth' });
  }

  function openLog(file, jumpLine, flash) {
    const meta = logMeta(file);
    if (!meta || !LOGS[file]) return;
    logState.file = file;
    logState.term = '';
    logState.idx = -1;
    $('#logSearch').value = '';
    $$('.log-item').forEach((b) => b.setAttribute('aria-current', String(b.getAttribute('data-log') === file)));
    $('#logMetaName').textContent = file;
    $('#logMetaInfo').textContent = `${fmt(meta.bytes)} 字节 · ${meta.lines} 行 · 真实执行计划 ${meta.plans} 组 · 来源 results/docker-19c/${file}`;
    $('#logGh').href = meta.url;
    $('#logRaw').href = meta.raw;
    $('#logKey').innerHTML = `<b>关键实测</b> · ${esc(meta.key)}`;

    // 章节下拉
    const lines = getLines(file);
    const secs = [];
    lines.forEach((ln, i) => {
      const m = ln.match(/^=== (.+?) ===\s*$/);
      if (m) secs.push({ i, text: m[1] });
    });
    const sel = $('#logOutline');
    sel.innerHTML = secs.length
      ? '<option value="">跳转章节（' + secs.length + '）</option>' + secs.map((s) => `<option value="${s.i}">${esc(s.text)}</option>`).join('')
      : '<option value="">（该日志无章节标题）</option>';
    sel.disabled = !secs.length;

    paintLog();
    $('#logView').scrollTop = 0;
    if (jumpLine != null) setTimeout(() => scrollToLine(jumpLine, true), 40);
  }

  function doSearch(term, keepIdx) {
    logState.term = term;
    if (!keepIdx) logState.idx = term ? 0 : -1;
    paintLog();
    if (term && logState.matches.length && logState.idx >= 0) scrollToMatch();
  }

  function stepMatch(dir) {
    if (!logState.term || !logState.matches.length) return;
    logState.idx = (logState.idx + dir + logState.matches.length) % logState.matches.length;
    paintLog();
    scrollToMatch();
  }

  function findPlanLine(file, planIdx) {
    const lines = getLines(file);
    let seen = 0;
    for (let i = 0; i < lines.length; i++) {
      if (/PLAN_TABLE_OUTPUT/.test(lines[i])) {
        if (seen === planIdx) return i;
        seen++;
      }
    }
    return null;
  }

  function renderPlanTable() {
    const maxBuf = Math.max.apply(null, O.plans.map((p) => p.buf));
    $('#planRows').innerHTML = O.plans.map((p, i) => `
      <tr data-plan="${i}" title="点击跳到 ${p.log} 中对应计划">
        <td class="p-script">${p.script}</td>
        <td class="p-idx">#${p.idx}</td>
        <td class="p-op">${esc(p.op)}</td>
        <td class="num p-ar">${p.ar}</td>
        <td class="num"><span class="p-buf"><i style="width:${Math.max(4, Math.round((p.buf / maxBuf) * 74))}px"></i>${fmt(p.buf)}</span></td>
      </tr>`).join('');
  }

  /* ======================================================================
     四、九大目标地图 / 数据规模
     ====================================================================== */
  function renderThemeMap() {
    $('#themeMap').innerHTML = O.themes.map((t, i) => {
      const comics = O.comics.filter((c) => c.theme === Number(t.id));
      const videos = O.videos.filter((v) => v.theme === Number(t.id));
      const stat = t.metric
        ? `${fmt(t.metric.bad)}${t.metric.unit || ''} → ${fmt(t.metric.good)}${t.metric.unit || ''}`
        : t.good.result;
      return `
        <article class="tm-row">
          <div class="tm-id">
            <span class="tm-num">${t.id}</span>
            <div class="tm-names"><b>${esc(t.en)}</b><span>${esc(t.zh)}</span></div>
          </div>
          <div class="tm-mid">
            <p>${esc(t.tagline)}</p>
            <span class="tm-metric">${t.metric ? esc(t.metric.label.split('（')[0]) + '：' : '关键结果：'}${esc(stat)}</span>
          </div>
          <div class="tm-links">
            <a class="t-sql" href="${O.gh(t.script)}" target="_blank" rel="noopener">SQL 脚本 ↗</a>
            <a class="t-log" href="${O.gh(t.log)}" target="_blank" rel="noopener">实测日志 ↗</a>
            ${comics.map((c) => `<a class="t-comic" href="${c.url}" target="_blank" rel="noopener">漫画 #${c.n} ↗</a>`).join('')}
            ${videos.map((v) => `<a class="t-video" href="${v.url}" target="_blank" rel="noopener">视频 #${v.n} ▶</a>`).join('')}
            <a href="${t.doc}" target="_blank" rel="noopener">文档 ↗</a>
            <button type="button" class="t-open" data-open-lab="${i}">在实验室打开 →</button>
          </div>
        </article>`;
    }).join('');
  }

  function renderDataScale() {
    const max = Math.max.apply(null, O.dataScale.map((d) => d.rows));
    $('#dataScaleList').innerHTML = O.dataScale.map((d) => {
      const w = Math.sqrt(d.rows / max) * 100;
      return `
        <li class="scale-row">
          <span class="scale-name">${d.tbl}<small>${esc(d.note)}</small></span>
          <span class="scale-track"><i style="width:${w.toFixed(1)}%"></i></span>
          <span class="scale-num">${fmt(d.rows)}</span>
        </li>`;
    }).join('');
  }

  /* ======================================================================
     五、弹层：漫画阅读器 / 视频播放器 / 图片放大
     ====================================================================== */
  const modal = $('#modal');
  const modalState = { kind: null, reader: null, video: null };

  function openModal(kind) {
    modalState.kind = kind;
    modal.hidden = false;
    document.body.style.overflow = 'hidden';
    const closeBtn = $('.modal-close', modal);
    if (closeBtn) closeBtn.focus();
  }

  function closeModal() {
    if (modalState.video) {
      try { modalState.video.pause(); modalState.video.removeAttribute('src'); modalState.video.load(); } catch (e) {}
      modalState.video = null;
    }
    modal.hidden = true;
    modalState.kind = null;
    modalState.reader = null;
    document.body.style.overflow = '';
    $('#modalBody').innerHTML = '';
  }

  function openComic(n) {
    const c = O.comics.find((x) => x.n === Number(n));
    if (!c) return;
    modalState.reader = { comic: c, page: 0 };
    renderReader();
    openModal('comic');
  }

  function renderReader() {
    const r = modalState.reader;
    if (!r) return;
    const c = r.comic;
    const page = r.page;
    const total = c.preview.length;
    $('#modalTitle').innerHTML = `ISSUE ${pad2(c.n)} · ${esc(c.title)}<small>主题 ${pad2(c.theme)} · 完整 PDF 共 ${c.pages} 页 · ${c.mb} MB</small>`;
    $('#modalBody').innerHTML = `
      <div class="reader">
        <img src="${c.preview[page]}" alt="《${esc(c.title)}》第 ${page + 1} 页预览" width="1120" height="630">
        <button type="button" class="reader-nav prev" data-reader="-1" aria-label="上一页" ${page === 0 ? 'disabled' : ''}>‹</button>
        <button type="button" class="reader-nav next" data-reader="1" aria-label="下一页" ${page === total - 1 ? 'disabled' : ''}>›</button>
      </div>`;
    $('#modalFoot').innerHTML = `
      <span class="reader-dots">${c.preview.map((_, i) => `<button type="button" data-reader-dot="${i}" class="${i === page ? 'on' : ''}" aria-label="第 ${i + 1} 页"></button>`).join('')}</span>
      <span class="mono-dim">预览第 ${page + 1} / ${total} 页 · 前 3 页免费看，完整 ${c.pages} 页在 PDF 里</span>
      <span class="grow"></span>
      <a class="btn btn-sm btn-primary" href="${c.url}" target="_blank" rel="noopener">在 GitHub 读完整 PDF ↗</a>
      <a class="btn btn-sm btn-ghost" href="${c.raw}" target="_blank" rel="noopener">下载 PDF ⤓</a>`;
  }

  function readerStep(dir) {
    const r = modalState.reader;
    if (!r) return;
    const next = r.page + dir;
    if (next < 0 || next >= r.comic.preview.length) return;
    r.page = next;
    renderReader();
  }

  function openVideo(n) {
    const v = O.videos.find((x) => x.n === Number(n));
    if (!v) return;
    $('#modalTitle').innerHTML = `EP ${pad2(v.n)} · ${esc(v.title)}<small>${v.dur} · ${v.mb} MB · 1280×720 H.264/AAC · 主题 ${pad2(v.theme)}</small>`;
    $('#modalBody').innerHTML = `
      <div class="player-wrap">
        <video id="modalVideo" controls autoplay playsinline preload="metadata" poster="${v.poster}">
          <source src="${v.raw}" type="video/mp4">
          你的浏览器不支持 HTML5 视频。
        </video>
      </div>
      <div class="player-fallback" id="playerFallback">
        <b>这个浏览器没能直接播放 GitHub raw 的视频流</b>
        GitHub raw 以 <code>application/octet-stream</code> 返回 MP4，部分浏览器会拒绝内嵌播放。<br>
        请点下方「在 GitHub 打开」或「下载 MP4」后本地播放（Chromium / Chrome / Edge 实测可直接播放）。
      </div>`;
    $('#modalFoot').innerHTML = `
      <span class="mono-dim">源文件：videos/${esc(v.file.replace(/^videos\//, ''))}</span>
      <span class="grow"></span>
      <a class="btn btn-sm btn-primary" href="${v.url}" target="_blank" rel="noopener">在 GitHub 打开 ↗</a>
      <a class="btn btn-sm btn-ghost" href="${v.raw}" target="_blank" rel="noopener">下载 MP4 ⤓</a>`;
    const video = $('#modalVideo');
    modalState.video = video;
    const fail = () => {
      const fb = $('#playerFallback');
      if (fb) fb.classList.add('show');
    };
    video.addEventListener('error', fail);
    const src = video.querySelector('source');
    if (src) src.addEventListener('error', fail);
    openModal('video');
  }

  function openLightbox(src) {
    $('#modalTitle').innerHTML = '数据库架构设计原则与实践<small>infographic/数据库架构设计原则与实践.png · 2720×1530</small>';
    $('#modalBody').innerHTML = `<img class="lightbox-img" src="${src}" alt="数据库架构设计原则与实践 信息图（放大）">`;
    $('#modalFoot').innerHTML = `
      <span class="mono-dim">点击背景或按 Esc 关闭</span>
      <span class="grow"></span>
      <a class="btn btn-sm btn-line" href="https://github.com/guestart/odfb/blob/main/infographic/数据库架构设计原则与实践.png" target="_blank" rel="noopener">GitHub 原图 ↗</a>`;
    openModal('image');
  }

  /* ======================================================================
     六、事件绑定
     ====================================================================== */
  document.addEventListener('click', (e) => {
    const closeEl = e.target.closest('[data-close]');
    if (closeEl) { closeModal(); return; }

    const readerBtn = e.target.closest('[data-reader]');
    if (readerBtn) { readerStep(Number(readerBtn.getAttribute('data-reader'))); return; }
    const dot = e.target.closest('[data-reader-dot]');
    if (dot && modalState.reader) { modalState.reader.page = Number(dot.getAttribute('data-reader-dot')); renderReader(); return; }

    const tab = e.target.closest('.lab-tab');
    if (tab) { selectLab(Number(tab.getAttribute('data-tab')), false); return; }

    const openLab = e.target.closest('[data-open-lab]');
    if (openLab) { selectLab(Number(openLab.getAttribute('data-open-lab')), true); return; }

    const runBothBtn = e.target.closest('[data-runboth]');
    if (runBothBtn) { runBoth(); return; }

    const runBtn = e.target.closest('[data-run]');
    if (runBtn) {
      if (runBtn.disabled) return;
      runSide(runBtn.getAttribute('data-run'));
      return;
    }

    const comicOpen = e.target.closest('[data-comic-open]');
    if (comicOpen) { openComic(comicOpen.getAttribute('data-comic-open')); return; }

    const videoOpen = e.target.closest('[data-video-open]');
    if (videoOpen) { openVideo(videoOpen.getAttribute('data-video-open')); return; }

    const lightbox = e.target.closest('[data-lightbox]');
    if (lightbox) { openLightbox(lightbox.getAttribute('data-lightbox')); return; }

    const logItem = e.target.closest('.log-item');
    if (logItem) { openLog(logItem.getAttribute('data-log')); return; }

    const planRow = e.target.closest('#planRows tr');
    if (planRow) {
      const p = O.plans[Number(planRow.getAttribute('data-plan'))];
      const lineIdx = findPlanLine(p.log, p.idx - 1);
      openLog(p.log, lineIdx, true);
      const shell = $('.log-shell');
      if (shell) shell.scrollIntoView({ behavior: REDUCED ? 'auto' : 'smooth', block: 'start' });
      return;
    }

    const copyBtn = e.target.closest('[data-copy]');
    if (copyBtn) {
      const cmd = copyBtn.closest('[data-cmd]');
      const text = $('pre', cmd).innerText;
      const done = () => {
        copyBtn.textContent = '已复制 ✓';
        copyBtn.classList.add('done');
        setTimeout(() => { copyBtn.textContent = '复制'; copyBtn.classList.remove('done'); }, 1500);
      };
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).then(done).catch(() => fallbackCopy(text, done));
      } else fallbackCopy(text, done);
      return;
    }
  });

  function fallbackCopy(text, done) {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    try { document.execCommand('copy'); done(); } catch (e) {}
    document.body.removeChild(ta);
  }

  document.addEventListener('keydown', (e) => {
    if (!modal.hidden) {
      if (e.key === 'Escape') { closeModal(); return; }
      if (modalState.kind === 'comic') {
        if (e.key === 'ArrowLeft') { readerStep(-1); return; }
        if (e.key === 'ArrowRight') { readerStep(1); return; }
      }
      return;
    }
    // 日志搜索框快捷键
    const s = $('#logSearch');
    if (s && document.activeElement === s && e.key === 'Enter') {
      e.preventDefault();
      stepMatch(e.shiftKey ? -1 : 1);
    }
  });

  // 日志搜索
  (function initLogTools() {
    const input = $('#logSearch');
    let timer = null;
    input.addEventListener('input', () => {
      clearTimeout(timer);
      timer = setTimeout(() => {
        const term = input.value.trim();
        if (term === logState.term) return;
        doSearch(term, false);
      }, 170);
    });
    $('#logPrev').addEventListener('click', () => stepMatch(-1));
    $('#logNext').addEventListener('click', () => stepMatch(1));
    $('#logOutline').addEventListener('change', (e) => {
      const v = e.target.value;
      if (v !== '') { scrollToLine(Number(v), true); e.target.value = ''; }
    });
  })();

  /* 顶栏当前区块高亮 */
  function initNavSpy() {
    const links = $$('.nav-links a[data-nav]');
    const map = new Map(links.map((a) => [a.getAttribute('data-nav'), a]));
    const ids = Array.from(map.keys());
    const sections = ids.map((id) => document.getElementById(id)).filter(Boolean);
    if (!('IntersectionObserver' in window) || !sections.length) return;
    const io = new IntersectionObserver((entries) => {
      entries.forEach((en) => {
        if (!en.isIntersecting) return;
        links.forEach((a) => a.classList.toggle('active', a.getAttribute('data-nav') === en.target.id));
      });
    }, { rootMargin: '-45% 0px -50% 0px', threshold: 0 });
    sections.forEach((s) => io.observe(s));
  }

  /* ======================================================================
     七、初始化
     ====================================================================== */
  function init() {
    renderComics();
    renderVideos();
    renderLabTabs();
    renderLabPanel();
    renderLogList();
    renderPlanTable();
    renderThemeMap();
    renderDataScale();
    openLog('01_performance.log');
    initNavSpy();
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();