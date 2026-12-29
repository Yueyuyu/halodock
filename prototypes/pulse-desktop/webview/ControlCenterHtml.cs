namespace CodexCompanion.PulseWebPreview {
  internal static class ControlCenterHtml {
    internal const string Document = @"<!DOCTYPE html>
<html lang=""zh-CN"" data-theme=""dark"">
<head>
<meta charset=""utf-8"" />
<meta name=""viewport"" content=""width=device-width,initial-scale=1"" />
<title>HaloDock 控制中心</title>
<style>
  :root, [data-theme=""dark""] {
    --bg: #0b0d11;
    --sidebar: #0f1218;
    --card: #14181f;
    --card-el: #1a1f28;
    --subtle: rgba(255,255,255,0.06);
    --subtle-hover: rgba(255,255,255,0.11);
    --border: rgba(255,255,255,0.08);
    --border-strong: rgba(255,255,255,0.15);
    --shadow: none;
    --ink: rgba(255,255,255,0.94);
    --ink-2: rgba(255,255,255,0.62);
    --ink-3: rgba(255,255,255,0.42);
    --green: #00e68c;
    --accent-fg: #05070a;
    --blue: #3b82f6;
    --cyan: #38bdf8;
    --amber: #ffc226;
    --red: #ff4f42;
    --teal: #5ed6b9;
    --track: rgba(255,255,255,0.10);
  }
  [data-theme=""light""] {
    --bg: #f4f6f9;
    --sidebar: #ebeff5;
    --card: #ffffff;
    --card-el: #f1f4f9;
    --subtle: rgba(0,0,0,0.045);
    --subtle-hover: rgba(0,0,0,0.09);
    --border: rgba(0,0,0,0.08);
    --border-strong: rgba(0,0,0,0.15);
    --shadow: 0 2px 6px rgba(0,0,0,0.045);
    --ink: #111827;
    --ink-2: #4b5563;
    --ink-3: #6b7280;
    --green: #059669;
    --accent-fg: #ffffff;
    --blue: #2563eb;
    --cyan: #0284c7;
    --amber: #d97706;
    --red: #dc2626;
    --teal: #0d9488;
    --track: rgba(0,0,0,0.09);
  }
  * { box-sizing: border-box; margin: 0; padding: 0; }
  html, body { height: 100%; background: var(--bg); color: var(--ink); font-family: 'Segoe UI', 'Microsoft YaHei UI', system-ui, sans-serif; font-size: 13px; overflow: hidden; user-select: none; }
  .shell { display: flex; height: 100vh; width: 100vw; }
  .sidebar { width: 214px; background: var(--sidebar); border-right: 1px solid var(--border); display: flex; flex-direction: column; padding: 18px 12px 12px; flex-shrink: 0; }
  .brand { display: flex; align-items: center; gap: 10px; padding: 4px 6px 18px; }
  .brand-mark { width: 32px; height: 32px; border-radius: 8px; background: #000; border: 1px solid var(--border-strong); display: grid; place-items: center; flex-shrink: 0; }
  .brand-title { font-size: 15px; font-weight: 700; letter-spacing: 0.2px; }
  .brand-sub { font-size: 11px; color: var(--ink-3); margin-top: 1px; }
  .nav { display: flex; flex-direction: column; gap: 4px; }
  .nav-btn { display: flex; align-items: center; justify-content: space-between; width: 100%; border: 1px solid transparent; background: transparent; color: var(--ink-2); padding: 9px 12px; border-radius: 8px; cursor: pointer; font-size: 13px; text-align: left; transition: background 0.12s ease; }
  .nav-btn:hover { background: var(--subtle); color: var(--ink); }
  .nav-btn.active { background: var(--card); border-color: var(--border-strong); color: var(--ink); font-weight: 600; box-shadow: var(--shadow); }
  .nav-badge { font-size: 10px; font-weight: 700; padding: 1px 6px; border-radius: 99px; background: rgba(255,194,38,0.2); color: var(--amber); font-variant-numeric: tabular-nums; }
  .nav-badge.red { background: rgba(255,79,66,0.18); color: var(--red); }
  .sidebar-footer { margin-top: auto; background: var(--card); border: 1px solid var(--border); border-radius: 10px; padding: 11px; display: flex; flex-direction: column; gap: 6px; font-size: 11px; color: var(--ink-2); box-shadow: var(--shadow); }
  .dot-row { display: flex; align-items: center; gap: 7px; }
  .dot { width: 7px; height: 7px; border-radius: 50%; background: var(--ink-3); flex-shrink: 0; }
  .dot.green { background: var(--green); }
  .dot.blue { background: var(--blue); }
  .dot.amber { background: var(--amber); }
  .dot.red { background: var(--red); }
  .main { flex: 1; display: flex; flex-direction: column; min-width: 0; }
  .topbar { display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 14px 24px; border-bottom: 1px solid var(--border); }
  .topbar h1 { font-size: 17px; font-weight: 600; }
  .topbar p { font-size: 12px; color: var(--ink-2); margin-top: 2px; }
  .topbar-actions { display: flex; align-items: center; gap: 8px; flex-wrap: wrap; }
  .btn { border: 1px solid var(--border-strong); background: var(--subtle); color: var(--ink); padding: 6px 11px; border-radius: 7px; font-size: 12px; font-weight: 500; cursor: pointer; white-space: nowrap; }
  .btn:hover { background: var(--subtle-hover); }
  .btn:disabled { opacity: 0.45; cursor: default; }
  .btn.accent { background: var(--green); border-color: var(--green); color: var(--accent-fg); font-weight: 600; }
  .btn.accent:hover { filter: brightness(1.06); }
  .btn.sm { padding: 4px 8px; font-size: 11px; }
  .content { flex: 1; overflow-y: auto; padding: 22px 24px; display: flex; flex-direction: column; gap: 16px; }
  .kpi-grid { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 12px; align-items: stretch; }
  .grid-2 { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px; align-items: stretch; }
  .grid-3 { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 10px; align-items: stretch; }
  .card { background: var(--card); border: 1px solid var(--border); border-radius: 12px; padding: 14px; box-shadow: var(--shadow); display: flex; flex-direction: column; }
  .card-el { background: var(--card-el); border: 1px solid var(--border); border-radius: 10px; padding: 11px; }
  .kpi-title { font-size: 11px; color: var(--ink-2); }
  .kpi-val { font-size: 21px; font-weight: 700; margin: 6px 0 4px; font-variant-numeric: tabular-nums; }
  .kpi-sub { font-size: 11px; color: var(--ink-3); line-height: 1.4; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
  .overview-card-foot { margin-top: auto; padding-top: 8px; border-top: 1px solid var(--border); display: flex; justify-content: space-between; align-items: center; font-size: 11px; }
  @media (max-width: 920px) {
    .sidebar { width: 184px; padding: 14px 10px 10px; }
    .topbar { padding: 12px 16px; }
    .content { padding: 16px; }
    .kpi-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
    .grid-3 { grid-template-columns: repeat(2, minmax(0, 1fr)); }
  }
  @media (max-width: 740px) {
    .grid-2 { grid-template-columns: 1fr; }
    .grid-3 { grid-template-columns: 1fr; }
  }
  .section-head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 10px; gap: 8px; }
  .section-head h2 { font-size: 14px; font-weight: 600; }
  .pill { display: inline-flex; align-items: center; font-size: 10px; font-weight: 600; padding: 2px 7px; border-radius: 99px; background: var(--subtle); color: var(--ink-2); white-space: nowrap; flex-shrink: 0; }
  .pill.green { background: rgba(0,230,140,0.16); color: var(--green); }
  .pill.amber { background: rgba(255,194,38,0.16); color: var(--amber); }
  .pill.red { background: rgba(255,79,66,0.16); color: var(--red); }
  .pill.blue { background: rgba(59,130,246,0.16); color: var(--blue); }
  .pill.teal { background: rgba(13,148,136,0.16); color: var(--teal); }
  .bar-track { height: 5px; background: var(--track); border-radius: 99px; overflow: hidden; margin-top: 5px; }
  .bar-fill { height: 100%; border-radius: 99px; background: var(--green); }
  .row-card { display: flex; align-items: center; justify-content: space-between; gap: 12px; background: var(--card); border: 1px solid var(--border); border-radius: 10px; padding: 10px 14px; box-shadow: var(--shadow); }
  .row-left { display: flex; align-items: center; gap: 10px; min-width: 0; flex: 1; }
  .row-title { font-size: 13px; font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .row-meta { font-size: 11px; color: var(--ink-3); margin-top: 2px; display: flex; gap: 8px; flex-wrap: wrap; }
  .filters { display: flex; align-items: center; justify-content: space-between; gap: 8px; flex-wrap: wrap; }
  .filter-pills { display: flex; gap: 6px; flex-wrap: wrap; }
  .filter-btn { border: 1px solid var(--border); background: var(--subtle); color: var(--ink-2); padding: 5px 11px; border-radius: 99px; font-size: 12px; cursor: pointer; white-space: nowrap; }
  .filter-btn.active { border-color: var(--green); background: var(--card); color: var(--ink); font-weight: 600; }
  .seg { display: inline-flex; gap: 3px; padding: 3px; border-radius: 9px; background: var(--subtle); }
  .seg-btn { border: 1px solid transparent; background: transparent; color: var(--ink-2); padding: 5px 10px; border-radius: 6px; font-size: 12px; cursor: pointer; white-space: nowrap; }
  .seg-btn.active { background: var(--card); border-color: var(--border-strong); color: var(--ink); font-weight: 600; }
  .search, .inp { background: var(--card); border: 1px solid var(--border-strong); color: var(--ink); border-radius: 7px; padding: 6px 10px; font-size: 12px; outline: none; user-select: text; }
  .search { width: 190px; }
  .inp-sm { width: 92px; padding: 5px 8px; font-size: 12px; }
  .setting-row { display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 9px 0; border-bottom: 1px solid var(--border); }
  .setting-row:last-child { border-bottom: none; }
  .setting-title { font-size: 13px; font-weight: 500; }
  .setting-sub { font-size: 11px; color: var(--ink-3); margin-top: 2px; }
  .notice-banner { font-size: 11px; color: var(--amber); background: rgba(255,194,38,0.14); border-radius: 99px; padding: 4px 10px; max-width: 260px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .empty { background: var(--card); border: 1px solid var(--border); border-radius: 12px; padding: 18px; color: var(--ink-2); }
  .empty strong { display: block; color: var(--ink); margin-bottom: 4px; }
  .spark { width: 100%; height: 38px; display: block; margin-top: 6px; }
  .mono { font-variant-numeric: tabular-nums; }
  .link-btn { border: none; background: transparent; color: var(--green); font-size: 12px; font-weight: 600; cursor: pointer; }
  .link-btn:hover { text-decoration: underline; }
  .bars { display: flex; align-items: flex-end; gap: 5px; height: 92px; padding-top: 8px; }
  .bar-col { flex: 1; display: flex; flex-direction: column; align-items: center; gap: 4px; min-width: 0; }
  .bar-stick { width: 100%; border-radius: 3px; background: var(--green); min-height: 2px; opacity: 0.88; }
  .bar-stick.zero { background: var(--subtle); opacity: 1; }
  .bar-lbl { font-size: 9px; color: var(--ink-3); white-space: nowrap; }
  .swatches { display: flex; align-items: center; gap: 7px; flex-wrap: wrap; margin-top: 10px; }
  .swatch-btn { display: inline-flex; align-items: center; gap: 6px; border: 1px solid var(--border); background: var(--subtle); color: var(--ink-2); padding: 5px 10px; border-radius: 99px; font-size: 11.5px; cursor: pointer; }
  .swatch-btn.active { border-color: var(--green); color: var(--ink); font-weight: 600; background: var(--card-el); }
  .swatch-dot { width: 13px; height: 13px; border-radius: 50%; border: 1px solid var(--border-strong); display: inline-block; }
  .strip-btn { width: 100%; text-align: left; display: flex; align-items: center; justify-content: space-between; gap: 12px; background: var(--card); border: 1px solid var(--border); border-radius: 12px; padding: 12px 14px; cursor: pointer; color: var(--ink); box-shadow: var(--shadow); }
  .strip-btn:hover { border-color: var(--green); }
  .hscroll { display: flex; gap: 7px; overflow-x: auto; padding-bottom: 2px; }
</style>
</head>
<body>
<div class=""shell"">
  <aside class=""sidebar"">
    <div class=""brand"">
      <div class=""brand-mark"">
        <svg width=""22"" height=""22"" viewBox=""0 0 24 24"" fill=""none"">
          <circle cx=""12"" cy=""12"" r=""9"" stroke=""#00e68c"" stroke-width=""2.4"" stroke-dasharray=""42 18"" stroke-linecap=""round""/>
          <circle cx=""12"" cy=""12"" r=""5.5"" stroke=""#3b82f6"" stroke-width=""2"" stroke-dasharray=""24 14"" stroke-linecap=""round""/>
          <path d=""M12 8.2L13 11L15.8 12L13 13L12 15.8L11 13L8.2 12L11 11L12 8.2Z"" fill=""#fff""/>
        </svg>
      </div>
      <div>
        <div class=""brand-title"">HaloDock</div>
        <div class=""brand-sub"" id=""versionLabel"">只读控制中心</div>
      </div>
    </div>
    <nav class=""nav"" id=""navList""></nav>
    <div class=""sidebar-footer"">
      <div class=""dot-row""><span class=""dot"" id=""codexDot""></span><span id=""codexStatus"">正在检测 Codex…</span></div>
      <div class=""dot-row""><span class=""dot"" id=""widgetDot""></span><span id=""widgetStatus"">桌面浮窗就绪</span></div>
    </div>
  </aside>
  <main class=""main"">
    <header class=""topbar"">
      <div>
        <h1 id=""pageTitle"">总览</h1>
        <p id=""pageSub"">全应用额度、实时速率与链路概览</p>
      </div>
      <div class=""topbar-actions"">
        <span class=""notice-banner"" id=""noticeBanner"" style=""display:none""></span>
        <button class=""btn"" id=""themeToggleBtn"">亮版</button>
        <button class=""btn"" id=""toggleWidgetBtn"">隐藏浮窗</button>
        <button class=""btn accent"" id=""refreshBtn"">立即刷新</button>
      </div>
    </header>
    <section class=""content"" id=""content""></section>
  </main>
</div>
<script>
(function(){
  var SECTIONS = [
    { id:'overview', title:'总览', titleEn:'Overview', sub:'全应用额度、实时速率与链路概览', subEn:'AI quotas, live speed & dual-path network' },
    { id:'usage', title:'额度与账单', titleEn:'Quota & Billing', sub:'多 AI 统一额度窗口、本地只读 Token 账单与事件明细', subEn:'Unified AI quota windows, local read-only token billing & events' },
    { id:'tasks', title:'任务与关注', titleEn:'Tasks & Watchlist', sub:'Codex 对话状态、关注清单与一键跳转', subEn:'Codex conversation states, watchlist & instant jump' },
    { id:'diagnostics', title:'网络与遥测', titleEn:'Network & Telemetry', sub:'双链路网络监测、事件时间线与 tok/s 遥测', subEn:'Dual-path network health, incidents & tok/s telemetry' },
    { id:'apps', title:'应用与授权', titleEn:'Apps & Auth', sub:'9 款 AI 应用只读来源、授权管理与浮窗排序', subEn:'Read-only quota sources, opt-in auth & rail ordering' },
    { id:'preferences', title:'浮窗与偏好', titleEn:'Preferences', sub:'外观主题、全屏多屏、快捷键、配置迁移与软件更新', subEn:'Appearance, fullscreen/displays, hotkeys, backup & updates' }
  ];
  var USAGE_TABS = [
    { id:'quota', label:'额度' },
    { id:'overview', label:'概览' },
    { id:'requests', label:'请求事件' },
    { id:'errors', label:'错误事件' },
    { id:'pricing', label:'价格' }
  ];
  var TIME_RANGES = [
    { id:'today', label:'今日' },
    { id:'7d', label:'近 7 天' },
    { id:'30d', label:'近 30 天' },
    { id:'all', label:'全部' }
  ];
  var COLOR_PRESETS = [
    { id:'obsidian', name:'纯黑', hex:'#000000' },
    { id:'porcelain', name:'极简白', hex:'#F8FAFC' },
    { id:'midnight', name:'深海蓝', hex:'#0F172A' },
    { id:'plum', name:'暗夜紫', hex:'#1A132B' },
    { id:'pine', name:'松石墨', hex:'#0B1F1A' },
    { id:'cream', name:'暖奶白', hex:'#FAF6F0' }
  ];
  var APP_NAMES = {
    'codex':'Codex', 'cursor':'Cursor', 'claude':'Claude', 'grok-bot':'Grok Bot',
    'zcode':'ZCode', 'kimi':'Kimi', 'doubao-work':'豆包工作', 'workbuddy':'WorkBuddy', 'antigravity':'Antigravity'
  };

  var state = {
    section: 'overview',
    prefTab: 'appearance',
    taskFilter: 'all',
    taskQuery: '',
    showAllApps: false,
    usageTab: 'quota',
    usageApp: 'all',
    usageRange: '7d',
    reqStatus: 'all',
    reqQuery: '',
    reqLimit: 60,
    errSeverity: 'all',
    priceQuery: '',
    editingPriceId: null,
    showAddPrice: false,
    weeklyMetric: 'cost',
    weeklySeriesByApp: {},
    weeklyRefModelBySeries: {},
    weeklyExpandedApps: {},
    payload: null
  };

  function post(msg) {
    if (window.chrome && window.chrome.webview) {
      window.chrome.webview.postMessage(msg);
    }
  }
  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>""']/g, function(c){
      return {'&':'&amp;','<':'&lt;','>':'&gt;','""':'&quot;',""'"":'&#39;'}[c];
    });
  }
  function qColor(v) {
    if (v <= 5) return 'var(--red)';
    if (v <= 20) return 'var(--amber)';
    return 'var(--green)';
  }
  function layerColor(st) {
    if (st === 'healthy') return 'var(--green)';
    if (st === 'degraded') return 'var(--amber)';
    if (st === 'failed') return 'var(--red)';
    if (st === 'filtered') return 'var(--teal)';
    return 'var(--ink-3)';
  }
  function layerPill(st) {
    if (st === 'healthy') return 'green';
    if (st === 'degraded') return 'amber';
    if (st === 'failed') return 'red';
    if (st === 'filtered') return 'teal';
    return '';
  }
  function isPrivacy() {
    var pref = state.payload && state.payload.preferences;
    return !!(pref && pref.focusProfile === 'presentationPrivacy');
  }
  function isEn() {
    var lang = state.payload && state.payload.preferences && state.payload.preferences.appLanguage;
    if (lang === 'en') return true;
    if (lang === 'zh-Hans') return false;
    return String(navigator.language || 'zh').toLowerCase().indexOf('zh') !== 0;
  }
  function tr(zh, en) { return isEn() ? en : zh; }
  function fmtTok(n) {
    if (isPrivacy()) return '•••';
    var v = Number(n || 0);
    var a = Math.abs(v);
    if (a >= 1e9) return (v / 1e9).toFixed(2) + 'B';
    if (a >= 1e6) return (v / 1e6).toFixed(2) + 'M';
    if (a >= 1e3) return (v / 1e3).toFixed(1) + 'K';
    return String(Math.round(v));
  }
  function fmtUsd(v) {
    if (isPrivacy()) return '$••••';
    var n = Number(v || 0);
    if (n >= 1000) return '$' + Math.round(n);
    if (n >= 0.01) return '$' + n.toFixed(2);
    if (n > 0) return '$' + n.toFixed(4);
    return '$0.00';
  }
  function fmtReset(val) {
    if (!val) return '';
    var d = typeof val === 'number' ? new Date(val) : new Date(val);
    if (isNaN(d.getTime())) return '';
    return (d.getMonth()+1) + '/' + d.getDate() + ' ' + String(d.getHours()).padStart(2,'0') + ':' + String(d.getMinutes()).padStart(2,'0') + ' 重置';
  }
  function fmtDateTime(ms) {
    var d = new Date(ms);
    if (isNaN(d.getTime())) return '';
    return String(d.getMonth()+1).padStart(2,'0') + '/' + String(d.getDate()).padStart(2,'0') + ' ' +
      String(d.getHours()).padStart(2,'0') + ':' + String(d.getMinutes()).padStart(2,'0') + ':' + String(d.getSeconds()).padStart(2,'0');
  }
  function sparkSvg(vals, color) {
    if (!vals || vals.length < 2) return '<div style=""font-size:11px;color:var(--ink-3);padding:8px 0"">等待更多采样…</div>';
    var min = Math.min.apply(null, vals), max = Math.max.apply(null, vals);
    var span = Math.max(1, max - min);
    var pts = vals.map(function(v, i){
      var x = (i / (vals.length - 1)) * 280;
      var y = 34 - ((v - min) / span) * 28;
      return x.toFixed(1) + ',' + y.toFixed(1);
    }).join(' ');
    return '<svg class=""spark"" viewBox=""0 0 280 38"" preserveAspectRatio=""none""><polyline fill=""none"" stroke=""'+color+'"" stroke-width=""2"" stroke-linecap=""round"" stroke-linejoin=""round"" points=""'+pts+'""/></svg>';
  }

  function getApps() {
    var p = state.payload || {};
    var pins = {};
    try { pins = JSON.parse(localStorage.getItem('pulse.pinnedQuotaGroups.v1') || '{}') || {}; } catch(e) {}
    return (p.allApplications || p.applications || []).map(function(a){
      var st = Object.assign({}, a.state || {});
      var raw = st.quotaWindows || [];
      var windows = raw.filter(function(w){
        return w && Number.isFinite(w.remaining) && w.remaining >= 0 && w.remaining <= 100 &&
          (!w.resetsAt || Date.parse(w.resetsAt) > Date.now());
      });
      var group = function(w){ return w.group || (String(w.label).includes(' · ') ? w.label.split(' · ')[0].trim() : ''); };
      var pinned = windows.filter(function(w){ return pins[a.id] && group(w) === pins[a.id]; });
      var limit = (pinned.length ? pinned : windows).reduce(function(best,w){
        return !best || w.remaining < best.remaining ? w : best;
      }, null);
      var ready = st.quotaState === 'ready' && st.readMode !== 'off';
      st.quotaWindows = ready ? windows : [];
      st.limit = ready ? limit : null;
      st.remaining = !ready ? null : (limit ? limit.remaining : (raw.length ? null : st.remaining));
      if (isPrivacy()) {
        st.notice = ''; st.telemetry = null; st.sourceLabel = '只读来源';
        st.tasks = (st.tasks || []).map(function(t){ return Object.assign({}, t, {title:'演示隐私 · 任务标题已隐藏',detail:'',tokPerSecond:null}); });
      }
      return Object.assign({}, a, {state:st});
    });
  }
  function getApp(id) {
    var apps = getApps();
    for (var i = 0; i < apps.length; i++) if (apps[i].id === id) return apps[i];
    return null;
  }
  function getUsage() {
    return (!isPrivacy() && state.payload && state.payload.usage) || { appSummaries: [], requests: [], errors: [], pricingRules: [] };
  }
  function cutoffForRange(rangeId) {
    var now = Date.now();
    if (rangeId === 'today') {
      var d = new Date(); d.setHours(0,0,0,0); return d.getTime();
    }
    if (rangeId === '7d') return now - 7 * 86400000;
    if (rangeId === '30d') return now - 30 * 86400000;
    return 0;
  }
  function filterReqs(appId, rangeId) {
    var u = getUsage();
    var cut = cutoffForRange(rangeId);
    return (u.requests || []).filter(function(r){
      if (appId && appId !== 'all' && r.appId !== appId) return false;
      if (cut && (r.timestampMs || 0) < cut) return false;
      return true;
    });
  }
  function filterErrs(appId, rangeId) {
    var u = getUsage();
    var cut = cutoffForRange(rangeId);
    return (u.errors || []).filter(function(e){
      if (appId && appId !== 'all' && e.appId !== appId) return false;
      if (cut && (e.timestampMs || 0) < cut) return false;
      return true;
    });
  }

  function renderNav() {
    var codex = getApp('codex');
    var tasks = (codex && codex.state && codex.state.tasks) || [];
    var attn = tasks.filter(function(t){ return t.state === 'attention'; }).length;
    var net = state.payload && state.payload.network;
    var netAlert = net && net.verdictCode && net.verdictCode !== 'allHealthy' && net.verdictCode !== 'probing';
    var html = '';
    SECTIONS.forEach(function(s){
      var active = state.section === s.id ? ' active' : '';
      var badge = '';
      if (s.id === 'tasks' && attn > 0) badge = '<span class=""nav-badge"">' + attn + '</span>';
      if (s.id === 'diagnostics' && netAlert) badge = '<span class=""nav-badge red"">1</span>';
      html += '<button class=""nav-btn' + active + '"" data-sec=""' + s.id + '""><span>' + s.title + '</span>' + badge + '</button>';
    });
    document.getElementById('navList').innerHTML = html;
    document.querySelectorAll('.nav-btn').forEach(function(b){
      b.onclick = function(){ state.section = b.getAttribute('data-sec'); render(); };
    });
  }

  function speedSample(a) {
    var st = a && a.state, tel = st && st.telemetry;
    if (isPrivacy() || !tel || !Number.isFinite(tel.tokensPerSecond) || tel.tokensPerSecond <= 0) return null;
    var stamp = Number.isFinite(tel.updatedAtMs) ? tel.updatedAtMs : 0;
    var age = Date.now() - stamp;
    var running = a.id !== 'codex' || (!state.payload.codexPaused && (st.tasks || []).some(function(t){return t.state === 'running';}));
    return {id:a.id, t:tel, stamp:stamp, live:!!a.open && st.readMode !== 'off' && running && age >= -5000 && age <= 30000};
  }
  function renderOverview() {
    var p = state.payload || {};
    var apps = getApps();
    var openApps = apps.filter(function(a){ return a.open; });
    var lowest = null;
    openApps.forEach(function(a){
      var rem = a.state && a.state.remaining;
      if (typeof rem === 'number' && (lowest === null || rem < lowest.rem)) lowest = { id:a.id, rem:rem, limit:a.state.limit };
    });
    var codex = getApp('codex');
    var agy = getApp('antigravity');
    var activeTel = [speedSample(codex), speedSample(agy)].filter(Boolean).sort(function(a,b){
      return Number(b.live) - Number(a.live) || b.stamp - a.stamp;
    })[0];
    var live = activeTel && activeTel.live;
    var readable = openApps.filter(function(a){return Number.isFinite(a.state.remaining);}).length;
    var net = p.network || { latencyLabel:'未探测', verdictHeadline:'点击查看诊断' };
    var pref = p.preferences || {};

    var html = '<div class=""kpi-grid"">';
    html += '<div class=""card""><div class=""kpi-title"">已检测应用</div><div class=""kpi-val mono"">' + openApps.length + ' / 9</div><div class=""kpi-sub"">' + ('额度可读 ' + readable + ' · 任务接入 ' + (codex && codex.open && codex.state.tasksState === 'ready' ? 1 : 0)) + '</div></div>';
    html += '<div class=""card""><div class=""kpi-title"">最低剩余额度</div><div class=""kpi-val mono"" style=""color:' + (lowest ? qColor(lowest.rem) : 'var(--ink-3)') + '"">' + (lowest ? Number(lowest.rem.toFixed(2)) + '%' : '—') + '</div><div class=""kpi-sub"">' + (lowest ? esc(APP_NAMES[lowest.id] || lowest.id) + (lowest.limit ? ' · ' + esc(lowest.limit.label) + ' ' + esc(fmtReset(lowest.limit.resetsAt)) : '') : '暂无已就绪额度') + '</div></div>';
    html += '<div class=""card""><div class=""kpi-title"">' + (live ? '实时输出速率' : '上次输出速率') + '</div><div class=""kpi-val mono"" style=""color:' + (live ? 'var(--green)' : 'var(--ink-3)') + '"">' + (activeTel ? Number(activeTel.t.tokensPerSecond || 0).toFixed(1) + ' tok/s' : '—') + '</div><div class=""kpi-sub"">' + (activeTel ? (APP_NAMES[activeTel.id] + (live ? ' · 峰值 ' + Number(activeTel.t.peakTokensPerSecond || activeTel.t.tokensPerSecond).toFixed(1) : (activeTel.stamp ? ' · ' + new Date(activeTel.stamp).toLocaleString() : ''))) : '等待模型输出') + '</div></div>';
    html += '<div class=""card"" style=""cursor:pointer"" id=""netKpi""><div class=""kpi-title"">双链路网络</div><div class=""kpi-val mono"" style=""color:' + (pref.floatingNetworkMonitor === false ? 'var(--ink-3)' : layerColor(net.physicalStatus)) + '"">' + esc(pref.floatingNetworkMonitor === false ? '已关闭' : (net.latencyLabel || '检测中')) + '</div><div class=""kpi-sub"">' + esc(pref.floatingNetworkMonitor === false ? '可在偏好中开启监测' : (net.verdictHeadline || net.summary || '')) + '</div></div>';
    html += '</div>';

    // 近 7 天多 AI 账单横条
    var r7 = filterReqs('all', '7d');
    var e7 = filterErrs('all', '7d');
    var tok7 = 0, cost7 = 0, save7 = 0;
    r7.forEach(function(r){ tok7 += Number(r.totalTokens || 0); cost7 += Number(r.estimatedCostUSD || 0); save7 += Number(r.cacheSavingsUSD || 0); });
    if (!isPrivacy()) html += '<button class=""strip-btn"" id=""goUsageStrip""><div style=""min-width:0;flex:1""><div style=""font-size:13px;font-weight:600"">多 AI 统一额度与账单（近 7 天只读统计）</div><div class=""mono"" style=""font-size:11px;color:var(--ink-2);margin-top:3px;line-height:1.45"">共 ' + r7.length + ' 步本地请求 · 消耗 ' + fmtTok(tok7) + ' tok · 折合估算 ' + fmtUsd(cost7) + (save7 > 0.01 ? '（缓存省 ' + fmtUsd(save7) + '）' : '') + ' · 异常 ' + e7.length + ' 条</div></div><span style=""color:var(--green);font-weight:600;font-size:12px;white-space:nowrap;flex-shrink:0"">进入账单中心 →</span></button>';

    var list = state.showAllApps ? apps : (openApps.length ? openApps : apps.slice(0, 1));
    html += '<div><div class=""section-head""><h2>应用额度与遥测总墙</h2><label style=""font-size:12px;color:var(--ink-2);cursor:pointer""><input type=""checkbox"" id=""showAllToggle"" ' + (state.showAllApps ? 'checked' : '') + '/> 显示全部 9 款应用</label></div><div class=""grid-2"">';
    list.forEach(function(a){
      var st = a.state || {};
      var wins = st.quotaWindows || [];
      var appReqs = filterReqs(a.id, '7d');
      var aTok = 0, aCost = 0;
      appReqs.forEach(function(r){ aTok += Number(r.totalTokens || 0); aCost += Number(r.estimatedCostUSD || 0); });
      html += '<div class=""card""><div style=""display:flex;justify-content:space-between;align-items:center;margin-bottom:10px"">';
      html += '<div><strong>' + esc(APP_NAMES[a.id] || a.id) + '</strong> <span class=""pill ' + (a.open ? 'green' : '') + '"">' + (a.open ? '运行中' : '未打开') + '</span><div style=""font-size:11px;color:var(--ink-3);margin-top:2px"">' + esc(st.sourceLabel || (a.id === 'codex' ? 'Codex 只读' : '只读来源')) + '</div></div>';
      html += '<div class=""mono"" style=""font-size:18px;font-weight:700;color:' + (typeof st.remaining === 'number' ? qColor(st.remaining) : 'var(--ink-3)') + '"">' + (typeof st.remaining === 'number' ? Number(st.remaining.toFixed(2)) + '%' : '—') + '</div></div>';
      if (wins.length) {
        wins.slice(0, 3).forEach(function(w){
          var rem = Number(w.remaining.toFixed(2));
          html += '<div style=""margin-bottom:7px""><div style=""display:flex;justify-content:space-between;font-size:11px""><span style=""color:var(--ink-2)"">' + esc(w.label) + '</span><span class=""mono""><span style=""color:var(--ink-3);margin-right:6px"">' + esc(fmtReset(w.resetsAt)) + '</span><strong style=""color:' + qColor(rem) + '"">' + rem + '%</strong></span></div><div class=""bar-track""><div class=""bar-fill"" style=""width:' + Math.max(2, rem) + '%;background:' + qColor(rem) + '""></div></div></div>';
        });
      } else {
        html += '<div style=""font-size:11px;color:var(--ink-3);margin-bottom:6px"">' + esc(st.notice || (a.canRead ? '暂未读取到有效额度窗口' : '此应用当前仅识别打开状态')) + '</div>';
      }
      html += '<div class=""overview-card-foot"">';
      html += '<span class=""mono"" style=""color:var(--ink-2)"">' + (aTok > 0 ? ('近 7 天 ' + fmtTok(aTok) + ' tok · 约 ' + fmtUsd(aCost)) : '只读账单视图') + '</span>';
      html += '<button class=""link-btn"" data-jump-usage=""' + a.id + '"">账单与额度 →</button></div>';
      html += '</div>';
    });
    html += '</div></div>';

    var tasks = (codex && codex.state && codex.state.tasks) || [];
    html += '<div><div class=""section-head""><h2>Codex 重点任务速览</h2><button class=""btn sm"" id=""goTasksBtn"">查看全部任务 →</button></div>';
    if (!tasks.length) {
      html += '<div class=""empty""><strong>暂无活跃 Codex 任务</strong>打开 Codex 桌面端发起对话后，状态与输出速率会实时同步到这里。</div>';
    } else {
      html += '<div style=""display:flex;flex-direction:column;gap:8px"">' + tasks.slice(0, 4).map(renderTaskRow).join('') + '</div>';
    }
    html += '</div>';
    return html;
  }

  function renderUsage() {
    if (isPrivacy()) return '<div class=""empty"">' + tr('演示隐私已隐藏账单、项目和用量明细，请在总览查看剩余额度。','Billing and project details are hidden. See Overview for quota.') + '</div>';
    var u = getUsage();
    var summaries = u.appSummaries || [];
    var reqs = filterReqs(state.usageApp, state.usageRange);
    var errs = filterErrs(state.usageApp, state.usageRange);
    var html = '';

    // 顶部子页签独立单行 + 右侧重扫
    html += '<div class=""filters""><div class=""seg"">';
    USAGE_TABS.forEach(function(t){
      var badge = (t.id === 'errors' && errs.length > 0) ? ' <span class=""pill red"" style=""margin-left:4px"">' + errs.length + '</span>' : '';
      html += '<button class=""seg-btn' + (state.usageTab === t.id ? ' active' : '') + '"" data-utab=""' + t.id + '"">' + t.label + badge + '</button>';
    });
    html += '</div><button class=""btn"" id=""rescanUsageBtn"">重扫本地日志</button></div>';

    // 第二行：AI 应用筛选胶囊 + 时间范围
    html += '<div class=""filters""><div class=""hscroll"" style=""flex:1"">';
    html += '<button class=""filter-btn' + (state.usageApp === 'all' ? ' active' : '') + '"" data-uapp=""all"">全部 AI</button>';
    getApps().forEach(function(a){
      var rem = a.state && typeof a.state.remaining === 'number' ? ' · ' + Math.round(a.state.remaining) + '%' : '';
      html += '<button class=""filter-btn' + (state.usageApp === a.id ? ' active' : '') + '"" data-uapp=""' + a.id + '"">' + esc(APP_NAMES[a.id] || a.id) + rem + '</button>';
    });
    html += '</div>';
    if (state.usageTab !== 'quota' && state.usageTab !== 'pricing') {
      html += '<div class=""seg"">';
      TIME_RANGES.forEach(function(r){
        html += '<button class=""seg-btn' + (state.usageRange === r.id ? ' active' : '') + '"" data-urange=""' + r.id + '"">' + r.label + '</button>';
      });
      html += '</div>';
    }
    html += '</div>';

    // 单选应用能力分级条
    if (state.usageApp !== 'all') {
      var curSum = summaries.filter(function(s){ return s.id === state.usageApp; })[0];
      if (curSum) {
        var pillCls = curSum.capability === 'fullLocalAndQuota' ? 'green' : (curSum.capability === 'windowOnly' ? '' : 'blue');
        html += '<div class=""row-card"" style=""padding:8px 12px""><div class=""row-left""><span class=""pill ' + pillCls + '"">' + esc(curSum.capabilityBadge) + '</span><span style=""font-size:11.5px;color:var(--ink-2)"">' + esc(curSum.capabilityNote) + '</span></div></div>';
      }
    }

    if (state.usageTab === 'overview') html += renderUsageOverview(reqs, errs, summaries);
    else if (state.usageTab === 'quota') html += renderUsageQuota(summaries);
    else if (state.usageTab === 'requests') html += renderUsageRequests(reqs);
    else if (state.usageTab === 'errors') html += renderUsageErrors(errs);
    else html += renderUsagePricing(u);
    return html;
  }

  function renderUsageOverview(reqs, errs, summaries) {
    var totalTok = 0, uncached = 0, cached = 0, outTok = 0, cost = 0, savings = 0, spOut = 0, spSec = 0;
    reqs.forEach(function(r){
      totalTok += Number(r.totalTokens || 0);
      uncached += Number(r.uncachedInputTokens || 0);
      cached += Number(r.cachedInputTokens || 0);
      outTok += Number(r.outputTokens || 0);
      cost += Number(r.estimatedCostUSD || 0);
      savings += Number(r.cacheSavingsUSD || 0);
      if (r.durationSeconds && r.durationSeconds > 0.05 && r.outputTokens > 0) {
        spOut += Number(r.outputTokens); spSec += Number(r.durationSeconds);
      }
    });
    var cachePct = (uncached + cached) > 0 ? Math.round(cached * 100 / (uncached + cached)) : null;
    var avgTps = spSec > 0.1 ? (spOut / spSec) : null;

    var html = '<div class=""kpi-grid"">';
    html += '<div class=""card""><div class=""kpi-title"">总 Token 消耗</div><div class=""kpi-val mono"">' + fmtTok(totalTok) + '</div><div class=""kpi-sub"">输入 ' + fmtTok(uncached) + ' · 缓存 ' + fmtTok(cached) + ' · 输出 ' + fmtTok(outTok) + '</div></div>';
    html += '<div class=""card""><div class=""kpi-title"">折合 API 费用（估算）</div><div class=""kpi-val mono"" style=""color:var(--green)"">' + fmtUsd(cost) + '</div><div class=""kpi-sub"">' + (savings > 0.005 ? '缓存已节省约 ' + fmtUsd(savings) : '按自定义单价离线估算') + '</div></div>';
    html += '<div class=""card""><div class=""kpi-title"">请求步数与均速</div><div class=""kpi-val mono"">' + reqs.length + '</div><div class=""kpi-sub"">' + (avgTps ? '平均 ' + avgTps.toFixed(1) + ' tok/s' : '等待更多步级采样') + '</div></div>';
    html += '<div class=""card""><div class=""kpi-title"">缓存命中与异常</div><div class=""kpi-val mono"" style=""color:' + (errs.length ? 'var(--amber)' : 'var(--green)') + '"">' + (cachePct !== null ? cachePct + '%' : '—') + '</div><div class=""kpi-sub"">' + (errs.length ? '错误/告警 ' + errs.length + ' 条' : '期间无记录异常') + '</div></div>';
    html += '</div>';

    // 每日柱状图
    var days = state.usageRange === '30d' ? 30 : 14;
    var dayMap = {}, dayKeys = [];
    var today = new Date(); today.setHours(0,0,0,0);
    for (var d = days - 1; d >= 0; d--) {
      var dt = new Date(today.getTime() - d * 86400000);
      var k = dt.getFullYear() + '-' + String(dt.getMonth()+1).padStart(2,'0') + '-' + String(dt.getDate()).padStart(2,'0');
      var lbl = String(dt.getMonth()+1).padStart(2,'0') + '/' + String(dt.getDate()).padStart(2,'0');
      dayKeys.push(k);
      dayMap[k] = { lbl:lbl, tok:0, cost:0, cnt:0 };
    }
    reqs.forEach(function(r){
      var dt = new Date(r.timestampMs);
      var k = dt.getFullYear() + '-' + String(dt.getMonth()+1).padStart(2,'0') + '-' + String(dt.getDate()).padStart(2,'0');
      if (dayMap[k]) { dayMap[k].tok += Number(r.totalTokens || 0); dayMap[k].cost += Number(r.estimatedCostUSD || 0); dayMap[k].cnt++; }
    });
    var maxDayTok = 1, peakDay = null;
    dayKeys.forEach(function(k){ if (dayMap[k].tok > maxDayTok) { maxDayTok = dayMap[k].tok; peakDay = dayMap[k]; } });
    html += '<div class=""card""><div class=""section-head""><h2>每日 Token 消耗趋势（近 ' + days + ' 天）</h2><span class=""mono"" style=""font-size:11px;color:var(--ink-2)"">' + (peakDay && peakDay.tok > 0 ? ('峰值 ' + peakDay.lbl + '：' + fmtTok(peakDay.tok) + ' tok（约 ' + fmtUsd(peakDay.cost) + '）') : '暂无采样') + '</span></div><div class=""bars"">';
    dayKeys.forEach(function(k, idx){
      var b = dayMap[k];
      var h = b.tok > 0 ? Math.max(5, Math.round(b.tok / maxDayTok * 72)) : 2;
      var showLbl = days <= 14 || idx % 5 === 0 || idx === dayKeys.length - 1;
      html += '<div class=""bar-col"" title=""' + b.lbl + '：' + fmtTok(b.tok) + ' tok · ' + fmtUsd(b.cost) + ' · ' + b.cnt + ' 次""><div class=""bar-stick' + (b.tok > 0 ? '' : ' zero') + '"" style=""height:' + h + 'px""></div><div class=""bar-lbl mono"">' + (showLbl ? b.lbl : '') + '</div></div>';
    });
    html += '</div></div>';

    // 分 AI 卡片墙（全部 AI 模式）
    if (state.usageApp === 'all' && summaries.length) {
      html += '<div><div class=""section-head""><h2>各 AI 应用账单与额度一览</h2><span style=""font-size:11px;color:var(--ink-3)"">点击卡片切换至该应用详情</span></div><div class=""grid-3"">';
      summaries.forEach(function(s){
        var app = getApp(s.id);
        var rem = app && app.state && typeof app.state.remaining === 'number' ? Math.round(app.state.remaining) : null;
        var aReqs = filterReqs(s.id, state.usageRange);
        var aTok = 0, aCost = 0;
        aReqs.forEach(function(r){ aTok += Number(r.totalTokens || 0); aCost += Number(r.estimatedCostUSD || 0); });
        html += '<div class=""card"" style=""cursor:pointer"" data-uapp=""' + s.id + '""><div style=""display:flex;justify-content:space-between;align-items:center;margin-bottom:8px""><div><strong>' + esc(APP_NAMES[s.id] || s.id) + '</strong><div style=""font-size:10px;color:var(--ink-3)"">' + esc(s.planLabel || s.capabilityBadge) + '</div></div><div class=""mono"" style=""font-weight:700;color:' + (rem !== null ? qColor(rem) : 'var(--ink-3)') + '"">' + (rem !== null ? rem + '%' : '—') + '</div></div>';
        if (s.hasLocalEvents) {
          html += '<div class=""mono"" style=""display:flex;justify-content:space-between;font-size:12px""><span>' + fmtTok(aTok) + ' tok</span><strong style=""color:var(--green)"">' + fmtUsd(aCost) + '</strong></div>';
        } else {
          html += '<div style=""font-size:11px;color:var(--ink-3)"">' + esc(s.capabilityBadge) + '</div>';
        }
        html += '</div>';
      });
      html += '</div></div>';
    }

    // 按模型拆解
    var mMap = {}, mList = [];
    reqs.forEach(function(r){
      var key = r.appId + '::' + (r.modelName || '未知模型');
      if (!mMap[key]) {
        mMap[key] = { appId:r.appId, model:r.modelName || '未知模型', cnt:0, unc:0, cac:0, out:0, tok:0, cost:0, matchKind:r.matchKind || 'exact', matchedRuleName:r.matchedRuleName || '' };
        mList.push(mMap[key]);
      }
      var m = mMap[key];
      m.cnt++; m.unc += Number(r.uncachedInputTokens||0); m.cac += Number(r.cachedInputTokens||0); m.out += Number(r.outputTokens||0); m.tok += Number(r.totalTokens||0); m.cost += Number(r.estimatedCostUSD||0);
    });
    mList.sort(function(a,b){ return b.cost - a.cost || b.tok - a.tok; });
    html += '<div><div class=""section-head""><h2>按模型消耗与估算费用</h2><button class=""link-btn"" data-utab=""pricing"">调整模型单价 →</button></div>';
    if (!mList.length) {
      html += '<div class=""empty""><strong>当前范围暂无本地模型 Token 记录</strong>仅只读解析 Codex、Antigravity 与 Claude Code 本地纯数值遥测日志，绝不读取对话正文。</div>';
    } else {
      html += '<div style=""display:flex;flex-direction:column;gap:6px"">';
      mList.slice(0, 20).forEach(function(m){
        var hit = (m.unc + m.cac) > 0 ? Math.round(m.cac * 100 / (m.unc + m.cac)) + '%' : '—';
        var isFb = m.matchKind && m.matchKind !== 'exact' && m.matchKind !== 'prefix';
        var fbTag = m.matchKind === 'tierFallback' ? '同档估算' : (m.matchKind === 'familyFallback' ? '同系估算' : '兜底估算');
        html += '<div class=""row-card""><div class=""row-left""><div style=""min-width:0""><div class=""row-title"">' + esc(m.model) + ' <span class=""pill"">' + esc(APP_NAMES[m.appId] || m.appId) + '</span>' + (isFb ? ' <span class=""pill amber"">' + esc(fbTag + (m.matchedRuleName ? ' · ' + m.matchedRuleName : '')) + '</span>' : '') + '</div><div class=""row-meta mono""><span>' + m.cnt + ' 次请求</span><span>输入 ' + fmtTok(m.unc) + '</span><span>缓存 ' + fmtTok(m.cac) + '</span><span>输出 ' + fmtTok(m.out) + '</span><span>命中 ' + hit + '</span></div></div></div><div style=""text-align:right"" class=""mono""><div style=""font-weight:700;color:var(--green)"">' + fmtUsd(m.cost) + '</div><div style=""font-size:11px;color:var(--ink-2)"">' + fmtTok(m.tok) + ' tok</div></div></div>';
      });
      html += '</div>';
    }
    html += '</div>';
    return html;
  }

  function renderUsageQuota(summaries) {
    var targets = state.usageApp === 'all'
      ? summaries.filter(function(s){ return s.capability !== 'windowOnly'; })
      : summaries.filter(function(s){ return s.id === state.usageApp; });
    var unsupported = state.usageApp === 'all'
      ? summaries.filter(function(s){ return s.capability === 'windowOnly'; })
      : [];

    var html = '';
    targets.forEach(function(s){
      var app = getApp(s.id) || { id:s.id, open:false, canRead:false, canAuthorize:false, state:{} };
      var st = app.state || {};
      var wins = s.windowAttributions || [];
      html += '<div class=""card"" style=""margin-bottom:2px""><div style=""display:flex;justify-content:space-between;align-items:center;gap:10px;margin-bottom:12px"">';
      html += '<div><strong style=""font-size:15px"">' + esc(APP_NAMES[s.id] || s.id) + '</strong> <span class=""pill ' + (app.open ? 'green' : '') + '"">' + (app.open ? '运行中' : '未打开') + '</span> <span class=""pill blue"">' + esc(s.capabilityBadge) + '</span><div style=""font-size:11px;color:var(--ink-3);margin-top:3px"">' + esc(st.sourceLabel || '') + (st.notice ? ' · ' + esc(st.notice) : '') + '</div></div>';
      html += '<div style=""display:flex;align-items:center;gap:8px"">';
      if (s.planLabel) html += '<span class=""pill"" style=""font-size:11px;padding:4px 10px"">' + esc(s.planLabel) + '</span>';
      if (app.canRead) html += '<button class=""btn sm"" data-app-cmd=""refresh"" data-app-id=""' + s.id + '"">刷新额度</button>';
      html += '</div></div>';

      if (!wins.length) {
        html += '<div class=""card-el"" style=""display:flex;justify-content:space-between;align-items:center;gap:10px""><span style=""font-size:12px;color:var(--ink-2)"">' + esc(st.notice || '打开该应用并启用只读读取后，会自动显示实时额度窗口。') + '</span>';
        if (s.id === 'antigravity' && st.readMode === 'off') html += '<button class=""btn accent sm"" data-app-cmd=""resume-auto"" data-app-id=""antigravity"">启用 agy CLI</button>';
        else if (app.canAuthorize && st.readMode === 'off') html += '<button class=""btn accent sm"" data-app-cmd=""authorize"" data-app-id=""' + s.id + '"">官方只读授权</button>';
        html += '</div>';
      } else {
        // 按模型组归类（如 Antigravity 的 Gemini 模型 / Claude & GPT 模型）
        var grpOrder = [], grpMap = {};
        wins.forEach(function(w){
          var g = w.modelGroupLabel || '';
          if (!grpMap[g]) { grpOrder.push(g); grpMap[g] = []; }
          grpMap[g].push(w);
        });
        grpOrder.forEach(function(g){
          if (g) html += '<div style=""font-size:12px;font-weight:600;color:var(--ink-2);margin:8px 0 6px"">' + esc(g) + '</div>';
          html += '<div class=""grid-2"" style=""margin-bottom:8px"">';
          grpMap[g].forEach(function(w){
            var pct = typeof w.remainingPercent === 'number' ? w.remainingPercent : Number(w.remaining || 0);
            var usedPct = typeof w.usedPercent === 'number' ? w.usedPercent : Math.max(0, Math.min(100, 100 - pct));
            var isComp = !!w.isUnthrottledCompanion;
            var isFull = !isComp && pct >= 99.95 && !w.resetsAtMs;
            var barColor = isComp ? 'var(--blue)' : (pct <= 5 ? 'var(--red)' : (pct <= 20 ? 'var(--amber)' : 'var(--blue)'));
            var useActiveProj = !!w.hasMultiModelCalibration && w.activeModelFullCostUSD != null && w.activeModelFullTokens != null;
            var dispFullTok = useActiveProj ? w.activeModelFullTokens : w.estimatedFullTokens;
            var dispFullUsd = useActiveProj ? w.activeModelFullCostUSD : w.estimatedFullCostUSD;
            var dispRemTok = useActiveProj ? (w.activeModelRemainingTokens != null ? w.activeModelRemainingTokens : w.estimatedRemainingTokens) : w.estimatedRemainingTokens;
            var dispRemUsd = useActiveProj ? (w.activeModelRemainingCostUSD != null ? w.activeModelRemainingCostUSD : w.estimatedRemainingCostUSD) : w.estimatedRemainingCostUSD;
            var actTag = w.activeModelName ? shortDomModel(w.activeModelName) : '';
            var fullBadgeLbl = (useActiveProj && actTag) ? (actTag + ' 满额') : '预估满额';
            var hasEst = !isComp && dispFullTokensValid(dispFullTok, dispFullUsd);
            var fbModels = Array.isArray(w.fallbackModels) ? w.fallbackModels : [];
            var hasFb = fbModels.length > 0;
            var estTip = '';
            if (hasEst) {
              if (useActiveProj && w.activeModelName) {
                estTip = '本窗口存在多模型共用扣额，按当前活跃模型 ' + w.activeModelName + ' 独立扣额权重折算 100% 满额：约 ' + fmtTok(dispFullTok) + ' Token / ' + fmtUsd(dispFullUsd) + (dispRemUsd != null ? ('；若继续使用 ' + w.activeModelName + '，当前剩余 ' + pct.toFixed(1) + '% 预计可用约 ' + fmtTok(dispRemTok) + ' / ' + fmtUsd(dispRemUsd)) : '') + (w.estimatedFullCostUSD != null ? ('（本周期已用 ' + usedPct.toFixed(1) + '% 的混合均摊外推为 ' + fmtTok(w.estimatedFullTokens) + ' / ' + fmtUsd(w.estimatedFullCostUSD) + '）') : '') + (hasFb ? '。注意：' + fbModels.join('、') + ' 尚未收录精确单价。' : '。');
              } else {
                estTip = '按本周期已用 ' + usedPct.toFixed(1) + '%（' + fmtTok(w.totalTokens) + ' / ' + fmtUsd(w.estimatedCostUSD) + '）反推 100% 满额：约 ' + fmtTok(dispFullTok) + ' Token / ' + fmtUsd(dispFullUsd) + (dispRemUsd != null ? '；按当前剩余约 ' + fmtTok(dispRemTok) + ' / ' + fmtUsd(dispRemUsd) : '') + (hasFb ? '。注意：' + fbModels.join('、') + ' 尚未收录精确单价，当前按同档位/兜底规则估算，可点击前往同步公开价目。' : '。');
              }
            } else {
              estTip = '按本周期已用反推 100% 满额（本周期消耗满 1% 且至少 3 次请求后显示）';
            }
            var fbPill = hasFb ? '<button class=""pill amber"" data-utab=""pricing"" title=""' + esc('部分模型尚未收录精确单价（' + fbModels.join('、') + '），点击前往同步公开价目或调整单价') + '"" style=""border:none;cursor:pointer;font-size:9.5px"">含估算单价</button>' : '';
            html += '<div class=""card-el""><div style=""display:flex;justify-content:space-between;align-items:center;gap:6px""><span style=""display:inline-flex;align-items:center;gap:6px;min-width:0""><span style=""font-size:12px;color:var(--ink-2)"">' + esc(w.windowLabel) + '</span>' + fbPill + '</span>' + (isComp ? '<span class=""pill green"">Pro 无限流</span>' : '<strong class=""mono"" style=""font-size:15px;color:' + (pct <= 5 ? 'var(--red)' : 'var(--ink)') + '"">' + pct.toFixed(1) + '%</strong>') + '</div>';
            html += '<div class=""bar-track"" style=""height:6px;margin:8px 0""><div class=""bar-fill"" style=""width:' + Math.max(3, Math.min(100, pct)) + '%;background:' + barColor + '""></div></div>';
            var leftMeta = '';
            if (isComp) {
              leftMeta = '<span style=""color:var(--ink-3)"">无 5h 满额上限</span>';
            } else if (!w.hasLocalTokenData) {
              leftMeta = '<span style=""color:var(--ink-3)"">仅额度快照 · 无本地 Token 日志</span>';
            } else if (isFull) {
              leftMeta = '<span style=""color:var(--ink-3)"">-  -</span>';
            } else if (hasEst) {
              var badgeBg = useActiveProj ? 'rgba(59,130,246,0.14)' : 'var(--subtle)';
              var badgeFg = useActiveProj ? 'var(--blue)' : 'var(--ink-3)';
              leftMeta = '<span title=""' + esc(estTip) + '"" style=""display:inline-flex;align-items:center;gap:6px;white-space:nowrap""><span style=""font-size:10px;padding:1px 5px;border-radius:999px;background:' + badgeBg + ';color:' + badgeFg + '"">' + esc(fullBadgeLbl) + '</span><strong style=""color:var(--ink);font-weight:600"">' + fmtTok(dispFullTok) + '</strong><strong style=""color:' + (hasFb ? 'var(--amber)' : 'var(--ink)') + ';font-weight:600"">' + fmtUsd(dispFullUsd) + '</strong></span>';
            } else {
              leftMeta = '<span title=""' + esc(estTip) + '"" style=""display:inline-flex;align-items:center;gap:5px;color:var(--ink-3)""><span style=""font-size:10px;padding:1px 5px;border-radius:999px;background:var(--subtle)"">预估满额</span><span>—</span></span>';
            }
            var rightMeta = isComp ? '近 5h 窗口' : (w.resetsAtMs ? fmtReset(w.resetsAtMs) : (isFull ? '满额未计时' : ''));
            html += '<div class=""mono"" style=""display:flex;justify-content:space-between;align-items:center;font-size:11px;color:var(--ink-3)""><span>' + leftMeta + '</span><span>' + esc(rightMeta) + '</span></div>';
            if (w.hasLocalTokenData && !isFull) {
              var usedPrefix = isComp ? '近 5h 已用 ' : '本周期已用 ';
              var remLbl = (useActiveProj && actTag) ? (' · 按 ' + actTag + ' 约剩 ') : ' · 约剩 ';
              var usedText = (w.totalTokens > 0)
                ? (usedPrefix + fmtTok(w.totalTokens) + ' · ' + fmtUsd(w.estimatedCostUSD) + (dispRemUsd != null ? (remLbl + fmtUsd(dispRemUsd)) : ''))
                : (usedPrefix + '0');
              var reqText = w.requestCount > 0 ? (w.requestCount + ' 次请求') : '';
              html += '<div class=""mono"" style=""display:flex;justify-content:space-between;font-size:10.5px;color:var(--ink-3);margin-top:4px""><span>' + esc(usedText) + '</span><span>' + esc(reqText) + '</span></div>';
              var winCalCaps = Array.isArray(w.modelCapacities) ? w.modelCapacities.filter(function(c){ return c && c.isCalibrated; }) : [];
              if (!isComp && winCalCaps.length >= 2) {
                var refStr = winCalCaps.slice(0, 3).map(function(c){ return shortDomModel(c.modelName) + ' ' + fmtUsd(c.estimatedFullCostUSD); }).join(' · ');
                html += '<div class=""mono"" style=""font-size:9.8px;color:var(--ink-3);margin-top:3px"">' + esc('单模型满额参考：' + refStr) + '</div>';
              }
            }
            html += '</div>';
          });
          html += '</div>';
        });
      }

      if (s.quotaTrend && s.quotaTrend.length >= 2) {
        html += '<div class=""card-el"" style=""margin-top:8px""><div style=""display:flex;justify-content:space-between;font-size:11px;color:var(--ink-3)""><span>本地记录的主窗口剩余率变化 (%)</span><span>' + s.quotaTrend.length + ' 个采样点</span></div>' + sparkSvg(s.quotaTrend, 'var(--green)') + '</div>';
      }
      if (s.weeklyQuotaSeries && s.weeklyQuotaSeries.length) {
        html += renderWeeklyQuotaHistory(s.id, s.weeklyQuotaSeries);
      } else if (s.hasLocalEvents && wins.some(function(w){ return !w.isUnthrottledCompanion && Math.abs((w.durationMs || 0) - 7 * 86400000) <= 86400000; })) {
        html += '<div class=""card-el"" style=""margin-top:8px;font-size:11px;color:var(--ink-3)"">每日预估周额度：本周期消耗满 1% 且 ≥ 3 次请求后将自动按日归档（最长保留 365 天），便于持续观察周额度是否被动态调整或削减。</div>';
      }
      html += '</div>';
    });

    if (unsupported.length) {
      html += '<div><div style=""font-size:12px;font-weight:600;color:var(--ink-2);margin-bottom:8px"">仅识别窗口状态的应用（暂未接入只读额度接口）</div><div class=""kpi-grid"">';
      unsupported.forEach(function(u){
        var app = getApp(u.id);
        html += '<div class=""card"" style=""padding:10px 12px""><strong>' + esc(APP_NAMES[u.id] || u.id) + '</strong><div style=""font-size:11px;color:var(--ink-3);margin-top:3px"">' + (app && app.open ? '运行中 · 未接入额度' : '未打开') + '</div></div>';
      });
      html += '</div></div>';
    }
    return html;
  }

  function dispFullTokensValid(tok, usd) {
    return tok != null && usd != null && Number(tok) > 0 && Number(usd) > 0;
  }
  function fmtSignedPct(v) {
    if (v == null || isNaN(v)) return '—';
    var n = Number(v);
    if (Math.abs(n) < 0.05) return '0.0%';
    return (n > 0 ? '+' : '') + n.toFixed(1) + '%';
  }
  function deltaToneColor(v) {
    if (v == null || isNaN(v)) return 'var(--ink-3)';
    if (v <= -15) return 'var(--red)';
    if (v <= -5) return 'var(--amber)';
    if (v >= 15) return 'var(--green)';
    return 'var(--ink-2)';
  }
  function shortDomModel(raw) {
    var s = String(raw || '').trim();
    if (/^gemini 4 /i.test(s)) return s.slice(9);
    if (/^gemini /i.test(s)) return s.slice(7);
    if (/^claude /i.test(s)) return s.slice(7);
    return s;
  }
  function resolveWeeklyRulerView(series, selectedRefKey) {
    var caps = Array.isArray(series.modelCapacities) ? series.modelCapacities : [];
    var calList = caps.filter(function(c){ return c && c.isCalibrated; });
    var isMulti = !!series.isMultiModelPool && calList.length > 0;
    var pts = series.points || [];
    var costByDate = {}, tokByDate = {};
    if (!isMulti) {
      pts.forEach(function(pt){ costByDate[pt.dateKey] = pt.estimatedFullCostUSD; tokByDate[pt.dateKey] = pt.estimatedFullTokens; });
      return {
        isMultiModelNormalized: false,
        refKey: series.defaultReferenceModelKey || series.baselineDominantModelKey || null,
        refName: series.defaultReferenceModelName || series.baselineDominantModel || null,
        baseCost: series.baselineCostUSD,
        baseTok: series.baselineTokens,
        latestCost: series.latestCostUSD,
        latestTok: series.latestTokens,
        costByDate: costByDate,
        tokByDate: tokByDate,
        calList: calList,
        uncalList: caps.filter(function(c){ return c && !c.isCalibrated && Number(c.observedQuotaBurn || 0) >= 0.01; })
      };
    }
    var chosen = null;
    var targetKeys = [selectedRefKey, series.defaultReferenceModelKey];
    for (var t = 0; t < targetKeys.length && !chosen; t++) {
      var tk = String(targetKeys[t] || '').toLowerCase();
      if (!tk) continue;
      for (var i = 0; i < calList.length; i++) {
        if (String(calList[i].modelKey || '').toLowerCase() === tk) { chosen = calList[i]; break; }
      }
    }
    if (!chosen) chosen = calList[0];
    var priorCaps = Array.isArray(series.baselineModelCapacities) ? series.baselineModelCapacities : [];
    var priorMatch = null;
    for (var p = 0; p < priorCaps.length; p++) {
      if (priorCaps[p] && priorCaps[p].isCalibrated && String(priorCaps[p].modelKey || '').toLowerCase() === String(chosen.modelKey || '').toLowerCase()) {
        priorMatch = priorCaps[p]; break;
      }
    }
    var refBaseCost = priorMatch ? Number(priorMatch.estimatedFullCostUSD || 0) : Number(chosen.estimatedFullCostUSD || 0);
    var refBaseTok = priorMatch ? Number(priorMatch.estimatedFullTokens || 0) : Number(chosen.estimatedFullTokens || 0);
    pts.forEach(function(pt){
      if (pt.costEfficiencyRatio != null && refBaseCost > 0) {
        costByDate[pt.dateKey] = Number(pt.costEfficiencyRatio) * refBaseCost;
        var etaT = pt.tokenEfficiencyRatio != null ? Number(pt.tokenEfficiencyRatio) : Number(pt.costEfficiencyRatio);
        tokByDate[pt.dateKey] = Math.round(etaT * refBaseTok);
      } else {
        costByDate[pt.dateKey] = pt.estimatedFullCostUSD;
        tokByDate[pt.dateKey] = pt.estimatedFullTokens;
      }
    });
    var lastPt = pts.length ? pts[pts.length - 1] : null;
    return {
      isMultiModelNormalized: true,
      refKey: chosen.modelKey,
      refName: chosen.modelName,
      baseCost: refBaseCost > 0 ? refBaseCost : series.baselineCostUSD,
      baseTok: refBaseTok > 0 ? refBaseTok : series.baselineTokens,
      latestCost: lastPt ? costByDate[lastPt.dateKey] : series.latestCostUSD,
      latestTok: lastPt ? tokByDate[lastPt.dateKey] : series.latestTokens,
      costByDate: costByDate,
      tokByDate: tokByDate,
      calList: calList,
      uncalList: caps.filter(function(c){ return c && !c.isCalibrated && Number(c.observedQuotaBurn || 0) >= 0.01; })
    };
  }
  function formatPointMixLabel(pt) {
    var slices = Array.isArray(pt.modelSlices) ? pt.modelSlices.filter(function(s){ return s && Number(s.share || 0) >= 0.08; }) : [];
    if (slices.length >= 2) {
      return slices.slice(0, 2).map(function(s){ return shortDomModel(s.modelName) + ' ' + Math.round(Number(s.share) * 100) + '%'; }).join(' · ');
    }
    if (slices.length === 1) {
      return shortDomModel(slices[0].modelName) + ' ' + Math.round(Number(slices[0].share) * 100) + '%';
    }
    if (pt.dominantModel) {
      var sh = pt.dominantModelShare != null ? (' ' + Math.round(Number(pt.dominantModelShare) * 100) + '%') : '';
      return shortDomModel(pt.dominantModel) + sh;
    }
    return '';
  }
  function renderWeeklyQuotaHistory(appId, seriesList) {
    var selKey = state.weeklySeriesByApp[appId];
    var active = seriesList[0];
    for (var i = 0; i < seriesList.length; i++) {
      if (seriesList[i].id === selKey) { active = seriesList[i]; break; }
    }
    var showTok = state.weeklyMetric === 'tokens';
    var resolved = resolveWeeklyRulerView(active, state.weeklyRefModelBySeries[active.id]);
    var pts = active.points || [];
    var recent = pts.slice(Math.max(0, pts.length - 30));
    var expanded = !!state.weeklyExpandedApps[appId];
    var rowsRev = pts.slice().reverse();
    var visibleRows = expanded ? rowsRev : rowsRev.slice(0, 5);
    var latestPt = pts.length ? pts[pts.length - 1] : null;
    var suppressColor = active.status === 'modelMixShift' || active.status === 'lowConfidence' || active.status === 'unverifiedPricing';

    var statusPill = '';
    if (active.status === 'cut') statusPill = '<span class=""pill red"">疑似削减 ' + esc(fmtSignedPct(active.vsBaselineCostPct)) + '</span>';
    else if (active.status === 'raised') statusPill = '<span class=""pill green"">疑似上调 ' + esc(fmtSignedPct(active.vsBaselineCostPct)) + '</span>';
    else if (active.status === 'stable') statusPill = '<span class=""pill green"">基本稳定 ' + esc(fmtSignedPct(active.vsBaselineCostPct)) + '</span>';
    else if (active.status === 'modelMixShift') statusPill = '<span class=""pill amber"">模型切换 · 改用 ' + esc(shortDomModel(active.latestDominantModel || '新模型')) + '</span>';
    else if (active.status === 'unverifiedPricing') statusPill = '<span class=""pill amber"">含估算单价 · 暂不判定</span>';
    else if (active.status === 'lowConfidence') {
      if (latestPt && latestPt.isLowConfidence) {
        var errTxt = latestPt.roundingUncertaintyPct != null ? (' · ±' + Number(latestPt.roundingUncertaintyPct).toFixed(0) + '% 误差') : '';
        statusPill = '<span class=""pill amber"">低样本（已用 ' + Number(latestPt.usedPercent || 0).toFixed(1) + '%' + errTxt + '）</span>';
      } else {
        statusPill = '<span class=""pill amber"">尚缺高样本基线 · 暂不判定</span>';
      }
    } else statusPill = '<span class=""pill"">已记录 ' + pts.length + ' 天 · 持续观察</span>';

    var latestStr = showTok ? (resolved.latestTok != null ? fmtTok(resolved.latestTok) : '—') : (resolved.latestCost != null ? fmtUsd(resolved.latestCost) : '—');
    var baseVal = showTok ? resolved.baseTok : resolved.baseCost;
    var baseStr = baseVal != null ? (showTok ? fmtTok(baseVal) : fmtUsd(baseVal)) : '—';
    var latestTitle = (resolved.isMultiModelNormalized && resolved.refName)
      ? ('最新等效（' + shortDomModel(resolved.refName) + '）')
      : '最新预估';
    var baseTitle = (resolved.isMultiModelNormalized && resolved.refName)
      ? ('同模型基线（' + shortDomModel(resolved.refName) + '）')
      : ((active.baselineMatchedSameModel && active.baselineDominantModel) ? ('同模型基线（' + shortDomModel(active.baselineDominantModel) + '）') : '近期基线（中位数）');
    var vsBase = showTok ? active.vsBaselineTokensPct : active.vsBaselineCostPct;
    var vsPrev = showTok ? active.vsPreviousDayTokensPct : active.vsPreviousDayCostPct;
    var vsCycle = showTok ? active.vsPreviousCycleTokensPct : active.vsPreviousCycleCostPct;

    var html = '<div class=""card-el"" style=""margin-top:10px;border-color:' + (active.status === 'cut' ? 'var(--red)' : 'var(--border)') + '"">';
    html += '<div style=""display:flex;justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap;margin-bottom:8px"">';
    html += '<div style=""display:flex;align-items:center;gap:8px;flex-wrap:wrap""><strong style=""font-size:12.5px"">每日预估周额度记录</strong>' + statusPill + '</div>';
    html += '<div class=""seg""><button class=""seg-btn' + (!showTok ? ' active' : '') + '"" data-wmetric=""cost"">折合满额 ($)</button><button class=""seg-btn' + (showTok ? ' active' : '') + '"" data-wmetric=""tokens"">满额 Token</button></div></div>';

    if (seriesList.length > 1) {
      html += '<div style=""display:flex;gap:6px;flex-wrap:wrap;margin-bottom:8px"">';
      seriesList.forEach(function(item){
        var act = item.id === active.id;
        html += '<button class=""filter-btn' + (act ? ' active' : '') + '"" data-wseries-app=""' + esc(appId) + '"" data-wseries-key=""' + esc(item.id) + '"">' + esc(item.title) + '（' + (item.points ? item.points.length : 0) + ' 天）</button>';
      });
      html += '</div>';
    }

    if (resolved.isMultiModelNormalized && resolved.calList.length) {
      html += '<div style=""display:flex;align-items:center;gap:6px;flex-wrap:wrap;margin-bottom:8px""><span style=""font-size:10.5px;color:var(--ink-3)"">单模型满周参考</span>';
      resolved.calList.forEach(function(cap){
        var sel = String(resolved.refKey || '').toLowerCase() === String(cap.modelKey || '').toLowerCase();
        var capVal = showTok ? (fmtTok(cap.estimatedFullTokens) + ' tok') : fmtUsd(cap.estimatedFullCostUSD);
        var capTip = '若满周 100% 全用 ' + cap.modelName + '，预计可用约 ' + fmtUsd(cap.estimatedFullCostUSD) + ' / ' + fmtTok(cap.estimatedFullTokens) + ' Token（点击切换图表折算标尺）';
        html += '<button class=""filter-btn' + (sel ? ' active' : '') + '"" style=""font-size:10.5px;padding:3px 9px"" title=""' + esc(capTip) + '"" data-wref-series=""' + esc(active.id) + '"" data-wref-model=""' + esc(cap.modelKey) + '"">' + esc(shortDomModel(cap.modelName) + ' ≈ ' + capVal) + '</button>';
      });
      resolved.uncalList.slice(0, 2).forEach(function(cap){
        html += '<span class=""pill"" style=""font-size:10px;color:var(--ink-3)"">' + esc(shortDomModel(cap.modelName) + ' 积累中') + '</span>';
      });
      html += '</div>';
    }

    html += '<div style=""display:flex;gap:8px;flex-wrap:wrap;margin-bottom:8px"">';
    html += '<div class=""card"" style=""padding:6px 10px""><div style=""font-size:10px;color:var(--ink-3)"">' + esc(latestTitle) + '</div><div class=""mono"" style=""font-size:13px;font-weight:700"">' + esc(latestStr) + '</div></div>';
    html += '<div class=""card"" style=""padding:6px 10px""><div style=""font-size:10px;color:var(--ink-3)"">' + esc(baseTitle) + '</div><div class=""mono"" style=""font-size:13px;font-weight:700;color:var(--ink-2)"">' + esc(baseStr) + '</div></div>';
    html += '<div class=""card"" style=""padding:6px 10px""><div style=""font-size:10px;color:var(--ink-3)"">较基线</div><div class=""mono"" style=""font-size:13px;font-weight:700;color:' + (suppressColor ? 'var(--ink-2)' : deltaToneColor(vsBase)) + '"">' + esc(fmtSignedPct(vsBase)) + '</div></div>';
    html += '<div class=""card"" style=""padding:6px 10px""><div style=""font-size:10px;color:var(--ink-3)"">较前一日</div><div class=""mono"" style=""font-size:13px;font-weight:700;color:' + (suppressColor ? 'var(--ink-2)' : deltaToneColor(vsPrev)) + '"">' + esc(fmtSignedPct(vsPrev)) + '</div></div>';
    if (vsCycle != null) {
      html += '<div class=""card"" style=""padding:6px 10px""><div style=""font-size:10px;color:var(--ink-3)"">较上周期</div><div class=""mono"" style=""font-size:13px;font-weight:700;color:' + (suppressColor ? 'var(--ink-2)' : deltaToneColor(vsCycle)) + '"">' + esc(fmtSignedPct(vsCycle)) + '</div></div>';
    }
    html += '</div>';

    var ctxNote = '';
    if (active.status === 'modelMixShift') {
      var shareS = active.latestDominantModelShare != null ? ('（' + Math.round(Number(active.latestDominantModelShare) * 100) + '%）') : '';
      ctxNote = '当前切换至 ' + (active.latestDominantModel || '当前模型') + shareS + '，该模型尚在积累独立扣额基线；共用池不同模型扣额权重不同，待该模型累计消耗满 5% 周额度并达高样本阈值后再判定增减。';
    } else if (active.status === 'unverifiedPricing') {
      ctxNote = '本周期包含尚未收录精确单价的模型，暂不判定额度削减或上调，可在「模型单价」同步或校对。';
    } else if (active.status === 'lowConfidence' && latestPt && latestPt.isLowConfidence) {
      var eS = latestPt.roundingUncertaintyPct != null ? ('，整数取整误差约 ±' + Number(latestPt.roundingUncertaintyPct).toFixed(1) + '%') : '';
      ctxNote = '当前周期仅用 ' + Number(latestPt.usedPercent || 0).toFixed(1) + '%（< 10% 低样本阈值' + eS + '），消耗满 10% 后自动参与增减判定。';
    } else if ((active.status === 'cut' || active.status === 'raised' || active.status === 'stable') && resolved.isMultiModelNormalized && resolved.refName) {
      ctxNote = '已按各模型实测扣额权重解算独立满额，并统一折算为 ' + resolved.refName + ' 等效标尺（点击上方模型胶囊可切换标尺），消除混用与切换模型造成的假性波动。';
    }
    if (ctxNote) {
      html += '<div style=""font-size:10.5px;color:var(--ink-2);background:var(--subtle);padding:6px 9px;border-radius:7px;margin-bottom:8px"">' + esc(ctxNote) + '</div>';
    }

    var maxV = Math.max(1, Number(baseVal || 0));
    recent.forEach(function(pt){
      var dispC = resolved.costByDate[pt.dateKey] != null ? resolved.costByDate[pt.dateKey] : pt.estimatedFullCostUSD;
      var dispT = resolved.tokByDate[pt.dateKey] != null ? resolved.tokByDate[pt.dateKey] : pt.estimatedFullTokens;
      var v = showTok ? Number(dispT || 0) : Number(dispC || 0);
      if (v > maxV) maxV = v;
    });
    maxV = maxV * 1.12;
    html += '<div class=""card"" style=""padding:8px;margin-bottom:8px""><div style=""display:flex;align-items:flex-end;gap:6px;height:86px"">';
    recent.forEach(function(pt){
      var dispC = resolved.costByDate[pt.dateKey] != null ? resolved.costByDate[pt.dateKey] : pt.estimatedFullCostUSD;
      var dispT = resolved.tokByDate[pt.dateKey] != null ? resolved.tokByDate[pt.dateKey] : pt.estimatedFullTokens;
      var v = showTok ? Number(dispT || 0) : Number(dispC || 0);
      var h = Math.max(5, Math.round((v / maxV) * 64));
      var dB = showTok ? pt.deltaVsBaselineTokensPct : pt.deltaVsBaselineCostPct;
      var col = pt.isLowConfidence ? 'var(--amber)' : ((pt.isModelMixMismatch || pt.hasFallbackPricing || active.status === 'modelMixShift') ? 'var(--blue)' : (dB != null && dB <= -15 ? 'var(--red)' : (dB != null && dB >= 15 ? 'var(--green)' : 'var(--blue)')));
      var mixLbl = formatPointMixLabel(pt);
      var domTip = mixLbl ? (' · 构成 ' + mixLbl) : '';
      var rawTip = resolved.isMultiModelNormalized ? ('（混用实推 ' + fmtUsd(pt.estimatedFullCostUSD) + '）') : '';
      var tip = pt.dateKey + '：' + (resolved.isMultiModelNormalized && resolved.refName ? ('按 ' + resolved.refName + ' 等效 ') : '预估满额 ') + fmtUsd(dispC) + ' / ' + fmtTok(dispT) + ' tok' + rawTip + '（已用 ' + Number(pt.usedPercent || 0).toFixed(1) + '%，' + (pt.requestCount || 0) + ' 次请求' + domTip + '）';
      html += '<div title=""' + esc(tip) + '"" style=""flex:1;display:flex;flex-direction:column;align-items:center;gap:3px;min-width:0"">';
      html += '<div style=""width:100%;max-width:28px;height:' + h + 'px;border-radius:4px 4px 2px 2px;background:' + col + ';opacity:' + (pt.isLowConfidence ? '0.5' : '0.88') + '""></div>';
      html += '<span class=""mono"" style=""font-size:9px;color:var(--ink-3)"">' + esc(pt.dateLabel || '') + '</span></div>';
    });
    html += '</div></div>';

    html += '<div style=""display:flex;justify-content:space-between;align-items:center;font-size:10.5px;color:var(--ink-3);margin-bottom:6px""><span>按日归档明细（共 ' + pts.length + ' 天 · 本地保留 365 天）</span>';
    if (rowsRev.length > 5) {
      html += '<button class=""btn sm"" data-wexpand=""' + esc(appId) + '"">' + (expanded ? '收起明细' : '展开全部 ' + rowsRev.length + ' 天') + '</button>';
    }
    html += '</div><div style=""display:flex;flex-direction:column;gap:4px"">';
    visibleRows.forEach(function(pt){
      var dispC = resolved.costByDate[pt.dateKey] != null ? resolved.costByDate[pt.dateKey] : pt.estimatedFullCostUSD;
      var dispT = resolved.tokByDate[pt.dateKey] != null ? resolved.tokByDate[pt.dateKey] : pt.estimatedFullTokens;
      var d = showTok ? (pt.deltaVsBaselineTokensPct != null ? pt.deltaVsBaselineTokensPct : pt.deltaVsPreviousTokensPct) : (pt.deltaVsBaselineCostPct != null ? pt.deltaVsBaselineCostPct : pt.deltaVsPreviousCostPct);
      var badges = '';
      var mixLbl = formatPointMixLabel(pt);
      if (mixLbl) {
        badges += ' <span class=""pill' + (pt.isModelMixMismatch ? ' blue' : '') + '"">' + esc(mixLbl) + '</span>';
      }
      if (pt.marginalModelKey && pt.dominantModelKey && String(pt.marginalModelKey).toLowerCase() !== String(pt.dominantModelKey).toLowerCase() && Number(pt.marginalModelShare || 0) >= 0.55 && pt.marginalModelName) {
        badges += ' <span class=""pill blue"">' + esc('当日 ' + shortDomModel(pt.marginalModelName)) + '</span>';
      }
      if (pt.isQuotaRefill) badges += ' <span class=""pill blue"">额度重置</span>';
      else if (pt.isNewCycle) badges += ' <span class=""pill blue"">新周期</span>';
      if (pt.isLowConfidence) badges += ' <span class=""pill amber"">低样本</span>';
      if (pt.hasFallbackPricing) badges += ' <span class=""pill amber"">估算价</span>';
      if (pt.sampleSource === 'backfill') badges += ' <span class=""pill"">回填</span>';
      var showRawHint = resolved.isMultiModelNormalized && Number(pt.estimatedFullCostUSD || 0) > 0 && (Math.abs(dispC - Number(pt.estimatedFullCostUSD)) / Number(pt.estimatedFullCostUSD) >= 0.08);
      var rawHintHtml = showRawHint ? ('<span style=""color:var(--ink-3);font-size:10px;white-space:nowrap"">' + esc('实推 ' + fmtUsd(pt.estimatedFullCostUSD)) + '</span>') : '';
      var rowDeltaCol = (pt.isModelMixMismatch || pt.isLowConfidence || pt.hasFallbackPricing) ? 'var(--ink-2)' : deltaToneColor(d);
      html += '<div class=""row-card"" style=""padding:6px 10px;flex-wrap:wrap;row-gap:5px""><div class=""row-left"" style=""flex-wrap:wrap;gap:5px;min-width:190px""><span class=""mono"" style=""font-size:11px;color:var(--ink-2);white-space:nowrap;min-width:74px"">' + esc(pt.dateKey) + '</span>' + badges + '</div>';
      html += '<div class=""mono"" style=""display:flex;align-items:center;gap:10px;font-size:11px;white-space:nowrap;margin-left:auto"">' + rawHintHtml + '<strong style=""color:var(--ink)"">' + esc(fmtUsd(dispC)) + '</strong><span style=""color:var(--ink-2)"">' + esc(fmtTok(dispT)) + ' tok</span><strong style=""color:' + rowDeltaCol + ';min-width:48px;text-align:right"">' + esc(fmtSignedPct(d)) + '</strong><span style=""color:var(--ink-3);font-size:10px"">已用 ' + Number(pt.usedPercent || 0).toFixed(1) + '% · ' + (pt.requestCount || 0) + '次</span></div></div>';
    });
    html += '</div></div>';
    return html;
  }

  function renderUsageRequests(reqs) {
    var q = state.reqQuery.trim().toLowerCase();
    var rows = reqs.filter(function(r){
      if (state.reqStatus === 'success' && r.status !== 'success') return false;
      if (state.reqStatus === 'error' && r.status === 'success' && !(r.retries > 0)) return false;
      if (q) {
        var hay = ((r.modelName || '') + ' ' + (r.projectLabel || '') + ' ' + (APP_NAMES[r.appId] || '')).toLowerCase();
        if (hay.indexOf(q) < 0) return false;
      }
      return true;
    });
    var html = '<div class=""filters""><div class=""filter-pills"">';
    [{id:'all',lbl:'全部 ('+reqs.length+')'},{id:'success',lbl:'成功'},{id:'error',lbl:'错误 / 重试'}].forEach(function(f){
      html += '<button class=""filter-btn' + (state.reqStatus === f.id ? ' active' : '') + '"" data-rstat=""' + f.id + '"">' + f.lbl + '</button>';
    });
    html += '</div><input class=""search"" id=""reqSearch"" placeholder=""搜索模型 / 项目…"" value=""' + esc(state.reqQuery) + '""/></div>';

    if (!rows.length) {
      html += '<div class=""empty""><strong>暂无匹配的本地请求事件</strong>仅解析 Codex、Antigravity 与 Claude Code 本地纯数值日志，绝不读取对话正文。</div>';
    } else {
      html += '<div style=""display:flex;flex-direction:column;gap:6px"">';
      rows.slice(0, state.reqLimit).forEach(function(r){
        html += '<div class=""row-card""><div class=""row-left""><div style=""min-width:0""><div class=""row-title"">' + esc(r.modelName) + ' <span class=""pill"">' + esc(APP_NAMES[r.appId] || r.appId) + '</span>' + (r.projectLabel ? ' <span class=""pill blue"">' + esc(r.projectLabel) + '</span>' : '') + (r.status !== 'success' ? ' <span class=""pill red"">' + esc(r.status) + '</span>' : '') + (r.retries > 0 ? ' <span class=""pill amber"">重试 ' + r.retries + '</span>' : '') + '</div>';
        html += '<div class=""row-meta mono""><span>' + fmtDateTime(r.timestampMs) + '</span><span>输入 ' + fmtTok(r.uncachedInputTokens) + '</span>' + (r.cachedInputTokens > 0 ? '<span>缓存 ' + fmtTok(r.cachedInputTokens) + '</span>' : '') + '<span>输出 ' + fmtTok(r.outputTokens) + '</span>' + (r.tokensPerSecond ? '<span style=""color:var(--green)"">' + Number(r.tokensPerSecond).toFixed(1) + ' tok/s</span>' : '') + '</div></div></div>';
        html += '<div style=""text-align:right"" class=""mono""><div style=""font-weight:700;color:var(--green)"">' + fmtUsd(r.estimatedCostUSD) + '</div><div style=""font-size:11px;color:var(--ink-2)"">' + fmtTok(r.totalTokens) + ' tok</div></div></div>';
      });
      html += '</div>';
      if (rows.length > state.reqLimit) {
        html += '<div style=""text-align:center""><button class=""btn"" id=""loadMoreReqs"">加载更多（已显示 ' + state.reqLimit + ' / ' + rows.length + ' 条）</button></div>';
      }
    }
    return html;
  }

  function renderUsageErrors(errs) {
    var rows = errs.filter(function(e){
      if (state.errSeverity === 'error') return e.severity === 'error';
      if (state.errSeverity === 'warning') return e.severity === 'warning';
      return true;
    });
    var cats = {};
    errs.forEach(function(e){ cats[e.category] = (cats[e.category] || 0) + 1; });
    var catKeys = Object.keys(cats).sort(function(a,b){ return cats[b] - cats[a]; }).slice(0, 6);

    var html = '<div class=""filters""><div class=""filter-pills"">';
    [{id:'all',lbl:'全部 ('+errs.length+')'},{id:'error',lbl:'仅错误'},{id:'warning',lbl:'仅告警 / 重试'}].forEach(function(f){
      html += '<button class=""filter-btn' + (state.errSeverity === f.id ? ' active' : '') + '"" data-esev=""' + f.id + '"">' + f.lbl + '</button>';
    });
    html += '</div><span style=""font-size:11px;color:var(--ink-3)"">仅提取脱敏错误分类与模块名，不含对话正文或凭据</span></div>';
    if (catKeys.length) {
      html += '<div style=""display:flex;gap:6px;flex-wrap:wrap"">' + catKeys.map(function(k){ return '<span class=""pill amber"">' + esc(k) + ' · ' + cats[k] + '</span>'; }).join('') + '</div>';
    }
    if (!rows.length) {
      html += '<div class=""empty""><strong>当前范围无异常错误事件</strong>当 Codex 出现任务中止、限流/HTTP 重试或 Antigravity 出现模型报错时，会在此脱敏展示。</div>';
    } else {
      html += '<div style=""display:flex;flex-direction:column;gap:6px"">';
      rows.slice(0, 120).forEach(function(e){
        html += '<div class=""row-card""><div class=""row-left""><span class=""dot ' + (e.severity === 'error' ? 'red' : 'amber') + '""></span><div style=""min-width:0""><div class=""row-title"">' + esc(e.category) + ' <span class=""pill blue"">' + esc(APP_NAMES[e.appId] || e.appId) + '</span> <span class=""pill"">' + esc(e.source) + '</span>' + (e.modelName ? ' <span style=""font-size:11px;color:var(--ink-2)"">' + esc(e.modelName) + '</span>' : '') + '</div><div class=""row-meta"">' + esc(e.detail) + '</div></div></div><div class=""mono"" style=""font-size:11px;color:var(--ink-3);white-space:nowrap"">' + fmtDateTime(e.timestampMs) + '</div></div>';
      });
      html += '</div>';
    }
    return html;
  }

  function renderUsagePricing(u) {
    var rules = (u && u.pricingRules) || [];
    var uncat = (u && u.uncataloguedModels) || [];
    var prefs = (state.payload && state.payload.preferences) || {};
    var autoSync = prefs.pricingAutoSync !== false;
    var syncState = prefs.pricingSyncState || 'idle';
    var syncMsg = prefs.pricingSyncMessage || '';
    var isSyncing = syncState === 'syncing';
    var q = state.priceQuery.trim().toLowerCase();
    var list = rules.filter(function(r){
      if (!q) return true;
      return (r.id + ' ' + r.displayName + ' ' + r.provider).toLowerCase().indexOf(q) >= 0;
    });

    var syncStatusText = '';
    if (isSyncing) syncStatusText = '<span style=""color:var(--blue)"">正在同步公开价目…</span>';
    else if (syncState === 'failed' && syncMsg) syncStatusText = '<span style=""color:var(--amber)"">同步未完成：' + esc(syncMsg) + '</span>';
    else if (syncState === 'synced' && syncMsg) syncStatusText = '<span style=""color:var(--green)"">' + esc(syncMsg) + '</span>';
    else if (u && u.remoteSyncedAtMs && u.remoteRuleCount > 0) syncStatusText = '<span style=""color:var(--ink-3)"">已缓存公开目录 ' + u.remoteRuleCount + ' 条 · ' + fmtDateTime(u.remoteSyncedAtMs) + '</span>';
    else syncStatusText = '<span style=""color:var(--ink-3)"">当前使用内置价目表（含同档位自动降级）</span>';

    var html = '<div class=""card"" style=""padding:12px;display:flex;flex-direction:column;gap:10px"">';
    html += '<div style=""display:flex;justify-content:space-between;align-items:center;gap:10px;flex-wrap:wrap""><div style=""font-size:11.5px;color:var(--ink-2);flex:1;min-width:220px"">价格单位为 USD / 百万 Token（输出含思考 Token，自动叠加 >272K 长上下文与 Fast 阶梯）。全部折合费用为本地离线估算，仅供参考。</div><div style=""display:flex;gap:8px;flex-wrap:wrap""><button class=""btn sm"" id=""syncPricingBtn""' + (isSyncing ? ' disabled' : '') + '>' + (isSyncing ? '同步中…' : '同步公开价目') + '</button><button class=""btn accent sm"" id=""toggleAddPrice"">' + (state.showAddPrice ? '收起新增' : '新增自定义模型') + '</button><button class=""btn sm"" id=""resetPriceBtn"">恢复默认价目</button></div></div>';
    html += '<div style=""display:flex;justify-content:space-between;align-items:center;gap:10px;flex-wrap:wrap;font-size:11px""><label style=""display:inline-flex;align-items:center;gap:6px;color:var(--ink-2);cursor:pointer""><input type=""checkbox"" id=""autoSyncPricingChk""' + (autoSync ? ' checked' : '') + '/>发现未收录新模型时自动静默同步公开价目（24h 冷却，纯只读 GET）</label><span>' + syncStatusText + '</span></div></div>';

    if (uncat.length) {
      html += '<div class=""card-el"" style=""border-color:var(--amber);display:flex;flex-direction:column;gap:8px""><div style=""display:flex;justify-content:space-between;align-items:center;gap:8px""><strong style=""font-size:12px;color:var(--amber)"">检测到 ' + uncat.length + ' 个尚未收录精确单价的新模型（当前按同档位最新规则估算）</strong><button class=""btn accent sm"" id=""syncPricingBannerBtn""' + (isSyncing ? ' disabled' : '') + '>' + (isSyncing ? '同步中…' : '一键同步公开价目') + '</button></div>';
      uncat.forEach(function(item){
        var fb = item.fallbackRule || {};
        var tag = item.matchKind === 'tierFallback' ? '同档估算' : (item.matchKind === 'familyFallback' ? '同系估算' : '兜底估算');
        html += '<div class=""row-card"" style=""padding:8px 10px""><div class=""row-left""><div style=""min-width:0""><div class=""row-title mono"">' + esc(item.rawModelName) + ' <span class=""pill"">' + esc(APP_NAMES[item.appId] || item.appId) + '</span> <span class=""pill amber"">' + esc(tag + ' → ' + (fb.displayName || fb.id || '默认')) + '</span></div><div class=""row-meta mono""><span>' + item.requestCount + ' 次请求</span><span>' + fmtTok(item.totalTokens) + ' tok</span><span>暂按 $' + (fb.inputPerMillion || 0) + ' / $' + (fb.cachedInputPerMillion || 0) + ' / $' + (fb.outputPerMillion || 0) + '</span></div></div></div><button class=""btn sm"" data-prefill-id=""' + esc(item.id) + '"" data-prefill-name=""' + esc(item.rawModelName) + '"" data-prefill-prov=""' + esc(item.inferredProvider || '自定义') + '"" data-prefill-in=""' + (fb.inputPerMillion || 2) + '"" data-prefill-cache=""' + (fb.cachedInputPerMillion || 0.2) + '"" data-prefill-cw=""' + (fb.cacheWritePerMillion || 0) + '"" data-prefill-out=""' + (fb.outputPerMillion || 10) + '"">快速建规</button></div>';
      });
      html += '</div>';
    }

    if (state.showAddPrice) {
      var pf = state.prefillPrice || {};
      html += '<div class=""card-el"" style=""border-color:var(--green)""><div style=""font-size:12.5px;font-weight:600;margin-bottom:8px"">添加自定义模型匹配规则</div>';
      html += '<div style=""display:flex;gap:8px;flex-wrap:wrap;margin-bottom:8px""><input class=""inp"" id=""newPriceId"" value=""' + esc(pf.id || '') + '"" placeholder=""匹配前缀 (如 gpt-6.4-astra)""/><input class=""inp"" id=""newPriceName"" value=""' + esc(pf.name || '') + '"" placeholder=""展示名称""/><input class=""inp"" id=""newPriceProv"" value=""' + esc(pf.prov || 'OpenAI') + '"" placeholder=""厂商""/></div>';
      html += '<div style=""display:flex;gap:8px;flex-wrap:wrap;align-items:center""><input class=""inp inp-sm"" id=""newPriceIn"" value=""' + esc(pf.inp != null ? String(pf.inp) : '2.0') + '"" placeholder=""输入""/><input class=""inp inp-sm"" id=""newPriceCache"" value=""' + esc(pf.cac != null ? String(pf.cac) : '0.2') + '"" placeholder=""缓存读""/><input class=""inp inp-sm"" id=""newPriceCW"" value=""' + esc(pf.cw != null ? String(pf.cw) : '0') + '"" placeholder=""缓存写""/><input class=""inp inp-sm"" id=""newPriceOut"" value=""' + esc(pf.outp != null ? String(pf.outp) : '10.0') + '"" placeholder=""输出""/><button class=""btn accent sm"" id=""saveNewPriceBtn"">保存规则</button></div></div>';
    }

    html += '<div class=""filters""><input class=""search"" id=""priceSearch"" style=""width:270px"" placeholder=""搜索模型或厂商（OpenAI / Google / Anthropic）…"" value=""' + esc(state.priceQuery) + '""/><span style=""font-size:11px;color:var(--ink-3)"">共 ' + list.length + ' 条单价规则</span></div>';
    html += '<div style=""display:flex;flex-direction:column;gap:6px"">';
    list.forEach(function(r){
      var editing = state.editingPriceId === r.id;
      var srcBadge = r.isCustom ? ' <span class=""pill green"">自定义</span>' : (r.isUserOverride ? ' <span class=""pill amber"">已手改</span>' : (r.source === 'remote' ? ' <span class=""pill blue"">公开同步</span>' : ''));
      var lcNote = (r.longContextThreshold && r.longContextThreshold > 0) ? (' · >' + Math.round(r.longContextThreshold / 1000) + 'K 上下文 ' + (r.longContextInputMultiplier || 1) + '×/' + (r.longContextOutputMultiplier || 1) + '×') : '';
      html += '<div class=""card"" style=""padding:10px 12px""><div style=""display:flex;justify-content:space-between;align-items:center;gap:10px""><div><div style=""font-weight:600;font-size:12.5px"">' + esc(r.displayName) + ' <span class=""pill blue"">' + esc(r.provider) + '</span>' + srcBadge + '</div><div class=""mono"" style=""font-size:10.5px;color:var(--ink-3);margin-top:2px"">匹配键：' + esc(r.id) + esc(lcNote) + '</div></div>';
      html += '<div style=""display:flex;align-items:center;gap:12px"" class=""mono"">';
      html += '<div style=""text-align:right""><div style=""font-size:10px;color:var(--ink-3)"">输入</div><div>$' + r.inputPerMillion + '</div></div>';
      html += '<div style=""text-align:right""><div style=""font-size:10px;color:var(--ink-3)"">缓存读</div><div>$' + r.cachedInputPerMillion + '</div></div>';
      if (r.cacheWritePerMillion > 0) html += '<div style=""text-align:right""><div style=""font-size:10px;color:var(--ink-3)"">缓存写</div><div>$' + r.cacheWritePerMillion + '</div></div>';
      html += '<div style=""text-align:right""><div style=""font-size:10px;color:var(--ink-3)"">输出</div><div>$' + r.outputPerMillion + '</div></div>';
      html += '<button class=""btn sm"" data-edit-price=""' + esc(r.id) + '"">' + (editing ? '取消' : '编辑') + '</button>';
      if (r.isCustom && r.id !== 'default') html += '<button class=""btn sm"" data-del-price=""' + esc(r.id) + '"">删除</button>';
      else if (r.isUserOverride) html += '<button class=""btn sm"" data-revert-price=""' + esc(r.id) + '"">还原</button>';
      html += '</div></div>';
      if (editing) {
        html += '<div style=""display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin-top:10px;padding-top:8px;border-top:1px solid var(--border)"">';
        html += '<label style=""font-size:11px;color:var(--ink-2)"">输入 <input class=""inp inp-sm"" id=""epIn"" value=""' + r.inputPerMillion + '""/></label>';
        html += '<label style=""font-size:11px;color:var(--ink-2)"">缓存读 <input class=""inp inp-sm"" id=""epCache"" value=""' + r.cachedInputPerMillion + '""/></label>';
        html += '<label style=""font-size:11px;color:var(--ink-2)"">缓存写 <input class=""inp inp-sm"" id=""epCW"" value=""' + r.cacheWritePerMillion + '""/></label>';
        html += '<label style=""font-size:11px;color:var(--ink-2)"">输出 <input class=""inp inp-sm"" id=""epOut"" value=""' + r.outputPerMillion + '""/></label>';
        html += '<button class=""btn accent sm"" id=""applyPriceEdit"" data-pid=""' + esc(r.id) + '"" data-pname=""' + esc(r.displayName) + '"" data-pprov=""' + esc(r.provider) + '"">应用并重算</button></div>';
      }
      html += '</div>';
    });
    html += '</div>';
    return html;
  }

  function renderTaskRow(t) {
    var stText = t.state === 'attention' ? '需处理' : (t.state === 'running' ? '执行中' : (t.state === 'completed' ? '已完成' : '暂不可用'));
    var pillCls = t.state === 'attention' ? 'amber' : (t.state === 'running' ? 'green' : (t.state === 'completed' ? 'blue' : ''));
    return '<div class=""row-card""><div class=""row-left""><div style=""min-width:0""><div class=""row-title"">' + esc(t.title) + '</div><div class=""row-meta""><span class=""pill ' + pillCls + '"">' + stText + '</span>' + (typeof t.tokPerSecond === 'number' ? '<span class=""mono"" style=""color:var(--green)"">' + t.tokPerSecond.toFixed(1) + ' tok/s</span>' : '') + '</div></div></div><div style=""display:flex;gap:6px""><button class=""btn sm"" data-watch=""' + esc(t.id) + '"" data-watched=""' + (t.watched ? '1' : '0') + '"">' + (t.watched ? '★ 已关注' : '☆ 关注') + '</button><button class=""btn sm"" data-open-task=""' + esc(t.id) + '"">打开对话</button></div></div>';
  }

  function renderTasks() {
    var codex = getApp('codex');
    var all = (codex && codex.state && codex.state.tasks) || [];
    var q = state.taskQuery.trim().toLowerCase();
    var filtered = all.filter(function(t){
      if (state.taskFilter === 'attention' && t.state !== 'attention') return false;
      if (state.taskFilter === 'running' && t.state !== 'running') return false;
      if (state.taskFilter === 'watched' && !t.watched) return false;
      if (state.taskFilter === 'completed' && t.state !== 'completed') return false;
      if (q && String(t.title || '').toLowerCase().indexOf(q) < 0) return false;
      return true;
    });
    var filters = [
      { id:'all', label:'全部 ('+all.length+')' },
      { id:'attention', label:'需处理 ('+all.filter(function(t){return t.state==='attention';}).length+')' },
      { id:'running', label:'执行中 ('+all.filter(function(t){return t.state==='running';}).length+')' },
      { id:'watched', label:'已关注 ('+all.filter(function(t){return t.watched;}).length+')' },
      { id:'completed', label:'已完成 ('+all.filter(function(t){return t.state==='completed';}).length+')' }
    ];
    var html = '<div class=""filters""><div class=""filter-pills"">';
    filters.forEach(function(f){
      html += '<button class=""filter-btn' + (state.taskFilter === f.id ? ' active' : '') + '"" data-tf=""' + f.id + '"">' + f.label + '</button>';
    });
    html += '</div><input class=""search"" id=""taskSearch"" placeholder=""搜索对话标题…"" value=""' + esc(state.taskQuery) + '"" /></div>';
    if (!filtered.length) {
      html += '<div class=""empty""><strong>' + (all.length ? '没有匹配的任务' : '暂无 Codex 任务记录') + '</strong>切换筛选条件或确认 Codex 桌面端已打开。</div>';
    } else {
      html += '<div style=""display:flex;flex-direction:column;gap:8px"">' + filtered.map(renderTaskRow).join('') + '</div>';
    }
    return html;
  }

  function renderProbeCard(title, m) {
    m = m || { status:'probing', label:'检测中', latencyMs:null, lossPercent:0, targetLabel:'—' };
    return '<div class=""card-el""><div style=""display:flex;justify-content:space-between;align-items:center""><span style=""font-size:11px;color:var(--ink-2)"">' + esc(title) + '</span><span class=""pill ' + layerPill(m.status) + '"">' + esc(m.label || '检测中') + '</span></div><div class=""mono"" style=""font-size:17px;font-weight:700;margin:6px 0 3px"">' + (typeof m.latencyMs === 'number' ? Math.round(m.latencyMs) + ' ms' : '—') + '</div><div style=""font-size:10px;color:var(--ink-3);white-space:nowrap;overflow:hidden;text-overflow:ellipsis"">丢包 ' + (m.lossPercent || 0) + '% · ' + esc(m.targetLabel || '—') + '</div></div>';
  }

  function renderTelemetryCard(title, tel) {
    var sample = speedSample(getApp(title === 'Codex' ? 'codex' : 'antigravity'));
    var live = sample && sample.live;
    if (tel && !live) title += ' · 上次';
    var html = '<div class=""card""><div class=""section-head""><h2>' + esc(title) + '</h2><span class=""mono"" style=""font-weight:700;color:' + (live ? 'var(--green)' : 'var(--ink-3)') + '"">' + (tel ? Number(tel.tokensPerSecond || 0).toFixed(1) + ' tok/s' : '暂无采样') + '</span></div>';
    if (tel) {
      var ctxPct = (tel.contextUsedTokens && tel.contextWindowTokens) ? Math.round(tel.contextUsedTokens * 100 / tel.contextWindowTokens) + '%' : '—';
      var cacheDenom = tel.totalInputTokens || tel.contextUsedTokens;
      var cachePct = (cacheDenom && tel.cachedInputTokens) ? Math.round(tel.cachedInputTokens * 100 / cacheDenom) + '%' : '—';
      html += '<div class=""kpi-grid"">';
      html += '<div><div class=""kpi-title"">均值</div><div class=""mono"" style=""font-size:14px;font-weight:600"">' + (tel.averageTokensPerSecond ? Number(tel.averageTokensPerSecond).toFixed(1) : '—') + '</div></div>';
      html += '<div><div class=""kpi-title"">峰值</div><div class=""mono"" style=""font-size:14px;font-weight:600"">' + (tel.peakTokensPerSecond ? Number(tel.peakTokensPerSecond).toFixed(1) : '—') + '</div></div>';
      html += '<div><div class=""kpi-title"">上下文</div><div class=""mono"" style=""font-size:14px;font-weight:600"">' + ctxPct + '</div></div>';
      html += '<div><div class=""kpi-title"">缓存命中</div><div class=""mono"" style=""font-size:14px;font-weight:600"">' + cachePct + '</div></div>';
      html += '</div>' + sparkSvg(tel.recentSpeeds || [], 'var(--green)');
    } else {
      html += '<div style=""font-size:11.5px;color:var(--ink-3)"">仅只读解析纯数值计数器与时间戳，待有新输出后自动展示趋势。</div>';
    }
    html += '</div>';
    return html;
  }

  function renderDiagnostics() {
    var p = state.payload || {};
    var net = p.network || { verdictHeadline:'正在探测双链路网络…', verdictDetail:'', isFastCadence:false, incidents:[] };
    var pref = p.preferences || {};
    var html = '<div class=""card""><div class=""section-head""><div><strong style=""font-size:15px"">' + esc(net.verdictHeadline || '双链路网络') + '</strong> <span class=""pill ' + (net.isFastCadence ? 'amber' : 'blue') + '"">' + (net.isFastCadence ? '高频抓拍 3s' : '常规轮询 12s') + '</span><div style=""font-size:12px;color:var(--ink-2);margin-top:3px"">' + esc(net.verdictDetail || net.summary || '') + '</div></div>';
    html += '<div style=""display:flex;gap:6px""><button class=""btn sm"" id=""probeNetBtn""' + (pref.floatingNetworkMonitor === false ? ' disabled' : '') + '>立即探测</button><button class=""btn sm"" id=""resetNetBtn""' + (net.resetInProgress ? ' disabled' : '') + '>' + (net.resetInProgress ? '复位中…' : '离线复位') + '</button><button class=""btn sm"" id=""openNetHistBtn"">历史目录</button></div></div>';
    if (net.resetNotice) {
      html += '<div style=""font-size:12px;color:var(--amber);background:rgba(255,194,38,0.12);padding:8px 10px;border-radius:8px;margin-bottom:10px"">' + esc(net.resetNotice) + '</div>';
    }
    html += '<div class=""kpi-grid"" style=""margin-bottom:10px"">' + renderProbeCard('本地网关', net.gateway) + renderProbeCard('物理直连公网', net.directPublic) + renderProbeCard('本地 DNS', net.localDNS) + renderProbeCard('代理 / VPN 通道', net.proxyChannel) + '</div>';
    html += '<div class=""grid-2"" style=""margin-bottom:10px""><div class=""card-el""><div style=""font-size:11px;color:var(--ink-3)"">物理接口</div><div style=""font-weight:600;margin-top:3px"">' + esc(net.interfaceSubtitle || '—') + '</div><div style=""font-size:11px;color:var(--ink-2);margin-top:2px"">' + esc(net.interfaceDetail || '—') + '</div></div>';
    html += '<div class=""card-el""><div style=""font-size:11px;color:var(--ink-3)"">代理配置</div><div style=""font-weight:600;margin-top:3px"">' + esc(net.proxySummary || '直连模式') + '</div><div style=""font-size:11px;color:var(--ink-2);margin-top:2px"">' + esc(net.dnsSummary || '—') + (net.checkedAt ? ' · 最近 ' + net.checkedAt : '') + '</div></div></div>';
    html += '<div class=""grid-2""><div class=""card-el""><div style=""font-size:11px;color:var(--ink-2)"">物理直连延迟趋势 (ms)</div>' + sparkSvg(net.directHistoryMs || net.historyMs || [], 'var(--green)') + '</div><div class=""card-el""><div style=""font-size:11px;color:var(--ink-2)"">代理通道延迟趋势 (ms)</div>' + sparkSvg(net.proxyHistoryMs || [], 'var(--cyan)') + '</div></div></div>';

    var codex = getApp('codex'), agy = getApp('antigravity');
    html += '<div><div class=""section-head""><h2>AI 输出速率与上下文遥测</h2></div><div class=""grid-2"">' + renderTelemetryCard('Codex', codex && codex.state && codex.state.telemetry) + renderTelemetryCard('Antigravity', agy && agy.state && agy.state.telemetry) + '</div></div>';

    var incs = net.incidents || [];
    html += '<div><div class=""section-head""><h2>近期网络异常与恢复记录</h2></div>';
    if (!incs.length) {
      html += '<div class=""empty""><strong>暂无异常波动事件</strong>监测到断网、高丢包、DNS 异常或代理通道超时时，会在此按时间线记录。</div>';
    } else {
      html += '<div style=""display:flex;flex-direction:column;gap:6px"">';
      incs.slice(0, 10).forEach(function(ev){
        var dotCls = ev.severity === 'critical' ? 'red' : (ev.severity === 'warning' ? 'amber' : (ev.severity === 'recovered' ? 'green' : 'blue'));
        html += '<div class=""row-card"" style=""padding:8px 12px""><div class=""row-left""><span class=""dot ' + dotCls + '""></span><span class=""mono"" style=""font-size:11px;color:var(--ink-3)"">' + esc(ev.timeLabel || '') + '</span><strong style=""font-size:12px"">' + esc(ev.title) + '</strong><span style=""font-size:11px;color:var(--ink-2);overflow:hidden;text-overflow:ellipsis;white-space:nowrap"">' + esc(ev.detail) + '</span></div></div>';
      });
      html += '</div>';
    }
    html += '</div>';
    return html;
  }

  function renderApps() {
    var p = state.payload || {};
    var apps = getApps();
    var html = '<div style=""font-size:12px;color:var(--ink-2)"">按浮窗展示顺序排列；点击右侧 ↑ / ↓ 可直接调整桌面悬浮轨中的排位（已与 macOS 对齐）。</div><div style=""display:flex;flex-direction:column;gap:8px"">';
    apps.forEach(function(a, idx){
      var st = a.state || {};
      var actions = '';
      if (a.id === 'codex') {
        actions += '<button class=""btn sm"" id=""toggleCodexPauseBtn"">' + (p.codexPaused ? '恢复读取' : '暂停读取') + '</button>';
        actions += '<button class=""btn sm"" data-app-cmd=""refresh"" data-app-id=""codex"">刷新</button>';
      } else if (a.id === 'antigravity') {
        if (st.readMode === 'off') {
          actions += '<button class=""btn accent sm"" data-app-cmd=""resume-auto"" data-app-id=""antigravity"">启用 agy CLI</button>';
        } else {
          actions += '<button class=""btn sm"" data-app-cmd=""refresh"" data-app-id=""antigravity"">刷新</button>';
          actions += '<button class=""btn sm"" data-app-cmd=""disconnect-account"" data-app-id=""antigravity"">停止读取</button>';
        }
      } else if (a.canAuthorize) {
        if (st.authState === 'authorizing' || st.quotaState === 'authorizing') {
          actions += '<button class=""btn sm"" data-app-cmd=""cancel-authorization"" data-app-id=""' + a.id + '"">取消授权</button>';
        } else if (st.authState === 'connected' || (st.readMode && st.readMode !== 'off')) {
          actions += '<button class=""btn sm"" data-app-cmd=""refresh"" data-app-id=""' + a.id + '"">刷新</button>';
          actions += '<button class=""btn sm"" data-app-cmd=""disconnect-account"" data-app-id=""' + a.id + '"">清除凭据</button>';
        } else {
          actions += '<button class=""btn accent sm"" data-app-cmd=""authorize"" data-app-id=""' + a.id + '"">官方只读授权</button>';
        }
      }
      var orderBtns = '<button class=""btn sm"" data-move-app=""' + a.id + '"" data-delta=""-1""' + (idx === 0 ? ' disabled' : '') + '>↑</button><button class=""btn sm"" data-move-app=""' + a.id + '"" data-delta=""1""' + (idx === apps.length - 1 ? ' disabled' : '') + '>↓</button>';
      html += '<div class=""row-card""><div class=""row-left""><span class=""mono"" style=""width:18px;color:var(--ink-3);font-size:11px"">' + (idx + 1) + '</span><div style=""min-width:0""><div class=""row-title"">' + esc(APP_NAMES[a.id] || a.id) + ' <span class=""pill ' + (a.open ? 'green' : '') + '"">' + (a.open ? '已打开' : '未打开') + '</span> ' + (typeof st.remaining === 'number' ? '<span class=""pill blue"">剩余 ' + Math.round(st.remaining) + '%</span>' : (!a.canRead ? '<span class=""pill"">仅窗口识别</span>' : '')) + '</div><div class=""row-meta""><span>' + esc(st.sourceLabel || (a.canRead ? '只读额度支持' : '仅窗口识别')) + '</span>' + (st.notice ? '<span>· ' + esc(st.notice) + '</span>' : '') + '</div></div></div><div style=""display:flex;gap:6px;align-items:center"">' + actions + orderBtns + '</div></div>';
    });
    html += '</div>';
    return html;
  }

  function renderPreferences() {
    var p = state.payload || {};
    var pref = p.preferences || {};
    var theme = (pref.controlCenterTheme === 'light' || pref.controlCenterTheme === 'follow') ? pref.controlCenterTheme : 'dark';
    var hex = (pref.floatingSurfaceHex || '#000000').toUpperCase();
    var appsPerPage = Number(pref.appsPerPage || 3);

    var html = '<div class=""seg"" style=""margin-bottom:14px"">';
    html += '<button class=""seg-btn' + (state.prefTab === 'appearance' ? ' active' : '') + '"" data-pref-tab=""appearance"">' + tr('外观与浮窗', 'Appearance & Rail') + '</button>';
    html += '<button class=""seg-btn' + (state.prefTab === 'behavior' ? ' active' : '') + '"" data-pref-tab=""behavior"">' + tr('窗口、热键与专注', 'Window, Hotkeys & Focus') + '</button>';
    html += '<button class=""seg-btn' + (state.prefTab === 'system' ? ' active' : '') + '"" data-pref-tab=""system"">' + tr('启动、备份与更新', 'Startup, Backup & Updates') + '</button>';
    html += '</div>';

    if (state.prefTab === 'appearance') {
      html += '<div class=""card""><div class=""section-head""><h2>' + tr('控制中心与浮窗外观', 'Control Center & Rail Appearance') + '</h2></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">' + tr('界面主题', 'Panel Theme') + '</div><div class=""setting-sub"">' + tr('支持暗版、亮版或自动跟随下方浮窗自定义底色（四层对比度与撞色自适应）', 'Dark, Light, or Follow Floating Rail with 4-layer contrast solver') + '</div></div><div class=""seg""><button class=""seg-btn' + (theme === 'dark' ? ' active' : '') + '"" data-set-theme=""dark"">' + tr('暗版', 'Dark') + '</button><button class=""seg-btn' + (theme === 'light' ? ' active' : '') + '"" data-set-theme=""light"">' + tr('亮版', 'Light') + '</button><button class=""seg-btn' + (theme === 'follow' ? ' active' : '') + '"" data-set-theme=""follow"">' + tr('跟随浮窗', 'Follow Rail') + '</button></div></div>';
      html += '<div class=""setting-row"" style=""display:block""><div style=""display:flex;justify-content:space-between;align-items:center;gap:10px""><div><div class=""setting-title"">' + tr('浮窗底色', 'Rail Surface Color') + '</div><div class=""setting-sub"">' + tr('6 套预设色或自由取色，按 WCAG 实时求解对比度与撞色避让', 'Presets or custom color with real-time WCAG contrast') + '</div></div><div style=""display:flex;align-items:center;gap:8px""><span class=""pill mono"">' + esc(hex) + '</span><input type=""color"" id=""customSurfaceColor"" value=""' + esc(hex) + '"" style=""width:26px;height:22px;border:none;background:none;cursor:pointer""/><button class=""btn sm"" id=""resetSurfaceBtn""' + (hex === '#000000' ? ' disabled' : '') + '>' + tr('恢复纯黑', 'Reset') + '</button></div></div>';
      html += '<div class=""swatches"">';
      COLOR_PRESETS.forEach(function(c){
        html += '<button class=""swatch-btn' + (c.hex === hex ? ' active' : '') + '"" data-surface-hex=""' + c.hex + '""><span class=""swatch-dot"" style=""background:' + c.hex + '""></span>' + c.name + '</button>';
      });
      html += '</div>' + renderFloatingPreviewStrip(hex) + '</div></div>';

      html += '<div class=""card""><div class=""section-head""><h2>' + tr('桌面悬浮轨交互与布局', 'Floating Rail Behavior & Layout') + '</h2></div>';
      var curScale = Number(pref.scale || 1);
      var scaleOptions = [1, 1.25, 1.5, 2];
      html += '<div class=""setting-row""><div><div class=""setting-title"">' + tr('浮窗大小', 'Rail Size') + '</div><div class=""setting-sub"">' + tr('调整桌面悬浮轨与展开气泡缩放比例', 'Adjust floating rail & bubble display scale') + '</div></div><div class=""seg"">';
      scaleOptions.forEach(function(sc){
        var activeSc = Math.abs(curScale - sc) < 0.01;
        html += '<button class=""seg-btn' + (activeSc ? ' active' : '') + '"" data-set-scale=""' + sc + '"">' + Math.round(sc * 100) + '%</button>';
      });
      html += '</div></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">显示桌面悬浮轨浮窗</div><div class=""setting-sub"">关闭后仅保留系统托盘图标与本控制中心</div></div><button class=""btn sm"" data-pref=""toggle-floating-visible"" data-val=""' + (!(pref.floatingVisible !== false)) + '"">' + (pref.floatingVisible !== false ? '已开启' : '已隐藏') + '</button></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">浮窗始终置顶</div><div class=""setting-sub"">保持悬浮轨显示在其他常规窗口上方</div></div><button class=""btn sm"" data-pref=""always-on-top"" data-val=""' + (!pref.alwaysOnTop) + '"">' + (pref.alwaysOnTop ? '已开启' : '已关闭') + '</button></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">贴边自动吸附</div><div class=""setting-sub"">拖动浮窗到屏幕边缘松手时自动贴边收起</div></div><button class=""btn sm"" data-pref=""auto-dock"" data-val=""' + (!pref.autoDock) + '"">' + (pref.autoDock ? '已开启' : '已关闭') + '</button></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">活体品牌图腾动效</div><div class=""setting-sub"">随输出速率与任务状态驱动 6 态动效与需处理暖黄点</div></div><button class=""btn sm"" data-pref=""toggle-living-motion"" data-val=""' + (!(pref.livingMotion !== false)) + '"">' + (pref.livingMotion !== false ? '已开启' : '已关闭') + '</button></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">双链路网络连通性监测</div><div class=""setting-sub"">持续以 12s/3s 自适应探测网关、公网直连、DNS 与代理通道</div></div><button class=""btn sm"" data-pref=""toggle-network-monitor"" data-val=""' + (!(pref.floatingNetworkMonitor !== false)) + '"">' + (pref.floatingNetworkMonitor !== false ? '已开启' : '已关闭') + '</button></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">浮窗每页显示应用数量</div><div class=""setting-sub"">支持 1–9 自定义，超出时自动分页</div></div><div style=""display:flex;align-items:center;gap:6px""><button class=""btn sm"" id=""decPageBtn""' + (appsPerPage <= 1 ? ' disabled' : '') + '>−</button><span class=""mono"" style=""min-width:40px;text-align:center;font-weight:600"">' + appsPerPage + ' 个</span><button class=""btn sm"" id=""incPageBtn""' + (appsPerPage >= 9 ? ' disabled' : '') + '>+</button></div></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">固定展开态 / 停靠位置</div><div class=""setting-sub"">快速切换固定展开、停靠侧或恢复默认位置</div></div><div style=""display:flex;gap:6px""><button class=""btn sm"" data-pref=""pin"" data-val=""' + (!pref.pinned) + '"">' + (pref.pinned ? '已固定' : '自动收起') + '</button><button class=""btn sm"" data-pref=""side"" data-val=""left"">左侧</button><button class=""btn sm"" data-pref=""side"" data-val=""right"">右侧</button><button class=""btn sm"" id=""resetPosBtn"">重置位置</button></div></div></div>';
    } else if (state.prefTab === 'behavior') {
      var visMode = pref.floatingVisibilityMode || 'alwaysShow';
      var dispMode = pref.floatingDisplayMode || 'primaryScreen';
      var appLang = pref.appLanguage || 'system';
      var focus = pref.focusProfile || 'standard';
      html += '<div class=""card""><div class=""section-head""><h2>' + tr('全屏避让与多显示器', 'Fullscreen & Multi-Display') + '</h2></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">' + tr('浮窗可见性与全屏避让', 'Fullscreen Avoidance') + '</div><div class=""setting-sub"">' + tr('全屏视频/游戏/演示时自动隐藏桌面浮条', 'Automatically hide floating rail when foreground app is fullscreen') + '</div></div><div class=""seg""><button class=""seg-btn' + (visMode === 'alwaysShow' ? ' active' : '') + '"" data-pref=""set-visibility-mode"" data-val=""alwaysShow"">' + tr('始终显示', 'Always') + '</button><button class=""seg-btn' + (visMode === 'autoHideOnFullscreen' ? ' active' : '') + '"" data-pref=""set-visibility-mode"" data-val=""autoHideOnFullscreen"">' + tr('全屏自动避让', 'Hide Fullscreen') + '</button><button class=""seg-btn' + (visMode === 'autoHideAlways' ? ' active' : '') + '"" data-pref=""set-visibility-mode"" data-val=""autoHideAlways"">' + tr('智能自动隐藏', 'Auto-Hide') + '</button></div></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">' + tr('多显示器策略', 'Multi-Display') + '</div><div class=""setting-sub"">' + tr('选择主屏固定、跟随鼠标或指定显示器', 'Pin to primary screen, follow mouse, or specific display') + '</div></div><div class=""seg""><button class=""seg-btn' + (dispMode === 'primaryScreen' ? ' active' : '') + '"" data-pref=""set-display-mode"" data-val=""primaryScreen"">' + tr('固定主屏', 'Primary') + '</button><button class=""seg-btn' + (dispMode === 'followMouse' ? ' active' : '') + '"" data-pref=""set-display-mode"" data-val=""followMouse"">' + tr('跟随鼠标', 'Follow Mouse') + '</button><button class=""seg-btn' + (dispMode === 'specificScreen' ? ' active' : '') + '"" data-pref=""set-display-mode"" data-val=""specificScreen"">' + tr('指定显示器', 'Specific') + '</button></div></div></div>';
      html += '<div class=""card""><div class=""section-head""><h2>' + tr('专注隐私、语言与全局快捷键', 'Focus Profiles, Language & Hotkeys') + '</h2></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">' + tr('专注与演示隐私模式（Focus Profiles）', 'Focus & Privacy Profiles') + '</div><div class=""setting-sub"">' + tr('演示隐私模式自动脱敏账单美元金额与 Token 明细，适合录屏/投屏', 'Presentation Privacy masks USD costs & token counts for screen sharing') + '</div></div><div class=""seg""><button class=""seg-btn' + (focus === 'standard' ? ' active' : '') + '"" data-pref=""set-focus-profile"" data-val=""standard"">' + tr('标准视图', 'Standard') + '</button><button class=""seg-btn' + (focus === 'minimal' ? ' active' : '') + '"" data-pref=""set-focus-profile"" data-val=""minimal"">' + tr('极简专注', 'Minimal') + '</button><button class=""seg-btn' + (focus === 'presentationPrivacy' ? ' active' : '') + '"" data-pref=""set-focus-profile"" data-val=""presentationPrivacy"">' + tr('演示隐私', 'Privacy') + '</button></div></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">' + tr('界面语言', 'Interface Language') + '</div><div class=""setting-sub"">' + tr('支持跟随系统或手动切换简体中文 / English', 'Follow system locale or switch Chinese / English') + '</div></div><div class=""seg""><button class=""seg-btn' + (appLang === 'system' ? ' active' : '') + '"" data-pref=""set-language"" data-val=""system"">' + tr('跟随系统', 'System') + '</button><button class=""seg-btn' + (appLang === 'zh-Hans' ? ' active' : '') + '"" data-pref=""set-language"" data-val=""zh-Hans"">简体中文</button><button class=""seg-btn' + (appLang === 'en' ? ' active' : '') + '"" data-pref=""set-language"" data-val=""en"">English</button></div></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">' + tr('全局快捷键（Alt+H / Alt+P / Alt+N）', 'Global Hotkeys (Alt+H / Alt+P / Alt+N)') + '</div><div class=""setting-sub"">' + tr('Alt+H 开关控制中心 · Alt+P 显隐浮窗 · Alt+N 跳转待处理任务', 'Alt+H Toggle Hub · Alt+P Toggle Rail · Alt+N Priority Task') + '</div></div><button class=""btn sm"" data-pref=""toggle-hotkeys"" data-val=""' + (!(pref.hotKeysEnabled !== false)) + '"">' + (pref.hotKeysEnabled !== false ? tr('已开启', 'Enabled') : tr('已关闭', 'Disabled')) + '</button></div></div>';
    } else {
      html += '<div class=""card""><div class=""section-head""><h2>' + tr('启动行为、配置迁移与软件更新', 'Startup, Backup & Native Updates') + '</h2></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">' + tr('手动打开软件时显示控制中心', 'Show Control Center on Manual Launch') + '</div><div class=""setting-sub"">' + tr('双击桌面图标启动 HaloDock 时弹出主界面（关闭后退回后台常驻）', 'Open Control Center when launched manually') + '</div></div><button class=""btn sm"" data-pref=""toggle-open-on-launch"" data-val=""' + (!(pref.openControlCenterOnLaunch !== false)) + '"">' + (pref.openControlCenterOnLaunch !== false ? tr('已开启', 'Enabled') : tr('已关闭', 'Disabled')) + '</button></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">' + tr('登录自启时静默常驻后台', 'Silent Background Launch at Login') + '</div><div class=""setting-sub"">' + tr('开机后台启动时仅常驻浮条与系统托盘，不自动弹出控制中心大窗口', 'Stay quiet in tray and rail when launched in background') + '</div></div><button class=""btn sm"" data-pref=""toggle-silent-login"" data-val=""' + (!(pref.silentLoginLaunch !== false)) + '"">' + (pref.silentLoginLaunch !== false ? tr('已开启', 'Enabled') : tr('已关闭', 'Disabled')) + '</button></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">' + tr('配置 JSON 导出 / 导入迁移', 'Config JSON Export & Import') + '</div><div class=""setting-sub"">' + esc(pref.configTransferNotice || tr('自动剔除敏感凭据，导入前自动备份当前设置', 'Credentials excluded; auto-backs up before import')) + '</div></div><div style=""display:flex;gap:6px""><button class=""btn sm"" data-pref=""export-config"" data-val=""1"">' + tr('导出 JSON', 'Export') + '</button><button class=""btn sm"" data-pref=""import-config"" data-val=""1"">' + tr('导入迁移', 'Import') + '</button></div></div>';
      html += '<div class=""setting-row""><div><div class=""setting-title"">' + tr('检查更新（GitHub Releases）', 'Check for Updates (GitHub Releases)') + '</div><div class=""setting-sub"">' + esc(pref.updateMessage || tr('按需访问 GitHub 检查新版本，不主动联网', 'On-demand update check')) + '</div></div><div style=""display:flex;gap:6px"">' + (pref.updateState === 'available' ? '<button class=""btn sm primary"" data-pref=""open-release-page"" data-val=""1"">' + tr('前往下载 v' + (pref.updateLatestVersion || ''), 'Download v' + (pref.updateLatestVersion || '')) + '</button>' : '') + '<button class=""btn sm"" data-pref=""check-updates"" data-val=""1""' + (pref.updateState === 'checking' ? ' disabled' : '') + '>' + tr('检查更新', 'Check Updates') + '</button></div></div></div>';
      html += '<div class=""card""><div class=""section-head""><h2>100% 只读与隐私边界</h2></div><div style=""display:flex;flex-direction:column;gap:6px;font-size:12px;color:var(--ink-2)""><div>✓ 零注入、零侵入：不修改任何宿主 AI 应用或其运行进程。</div><div>✓ 不读正文：账单与遥测仅解析本地纯数值计数器与时间戳，绝不读取聊天、代码或提示词。</div><div>✓ 零新增云端请求：统一账单视图仅离线聚合本地日志与已有额度快照，不抓取第三方私有账单接口。</div><div>✓ 本机加密：仅保存用户主动授权的只读令牌（Windows DPAPI），不上传任何第三方服务器。</div></div></div>';
    }
    return html;
  }

  function renderFloatingPreviewStrip(hex) {
    function c01(v){ return Math.min(1, Math.max(0, v)); }
    function pHex(raw){
      var s = String(raw || '#000000').trim().replace(/^#/, '');
      if (s.length === 3) s = s[0]+s[0]+s[1]+s[1]+s[2]+s[2];
      if (!/^[0-9a-fA-F]{6}$/.test(s)) return { r:0, g:0, b:0 };
      var n = parseInt(s, 16);
      return { r:((n>>16)&255)/255, g:((n>>8)&255)/255, b:(n&255)/255 };
    }
    function toHex(c){
      var f = function(v){ var h = Math.round(c01(v)*255).toString(16); return h.length < 2 ? '0'+h : h; };
      return ('#' + f(c.r) + f(c.g) + f(c.b)).toUpperCase();
    }
    function lum(c){
      var l = function(v){ return v <= 0.03928 ? v/12.92 : Math.pow((v+0.055)/1.055, 2.4); };
      return 0.2126*l(c.r) + 0.7152*l(c.g) + 0.0722*l(c.b);
    }
    function cr(a, b){ var la = lum(a), lb = lum(b); return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05); }
    function mix(a, b, t){ var w = c01(t); return { r:a.r+(b.r-a.r)*w, g:a.g+(b.g-a.g)*w, b:a.b+(b.b-a.b)*w }; }
    function toHsl(c){
      var mx = Math.max(c.r, c.g, c.b), mn = Math.min(c.r, c.g, c.b), d = mx - mn, l = (mx + mn) * 0.5;
      if (d <= 0.0001) return { h:0, s:0, l:l };
      var s = d / (1 - Math.abs(2*l - 1));
      var h = mx === c.r ? 60 * (((c.g - c.b)/d) % 6) : (mx === c.g ? 60 * ((c.b - c.r)/d + 2) : 60 * ((c.r - c.g)/d + 4));
      if (h < 0) h += 360;
      return { h:h, s:c01(s), l:c01(l) };
    }
    function fromHsl(h, s, l){
      var hue = ((h%360)+360)%360, sat = c01(s), lig = c01(l);
      if (sat <= 0.0001) return { r:lig, g:lig, b:lig };
      var c = (1 - Math.abs(2*lig - 1)) * sat, x = c * (1 - Math.abs((hue/60)%2 - 1)), m = lig - c/2;
      var r1=0, g1=0, b1=0;
      if (hue < 60){ r1=c; g1=x; } else if (hue < 120){ r1=x; g1=c; } else if (hue < 180){ g1=c; b1=x; }
      else if (hue < 240){ g1=x; b1=c; } else if (hue < 300){ r1=x; b1=c; } else { r1=c; b1=x; }
      return { r:c01(r1+m), g:c01(g1+m), b:c01(b1+m) };
    }
    function hDist(a, b){ var d = Math.abs(a - b) % 360; return Math.min(d, 360 - d); }
    function solveL(bg, base, minC, dark){
      if (cr(bg, base) >= minC) return base;
      var hsl = toHsl(base);
      function run(pd){
        var lo = pd ? 0.06 : hsl.l, hi = pd ? hsl.l : 0.96, best = fromHsl(hsl.h, hsl.s, pd ? 0.06 : 0.96);
        for (var i=0;i<14;i++){ var mid=(lo+hi)*0.5, cand=fromHsl(hsl.h, hsl.s, mid); if (cr(bg, cand)>=minC){ best=cand; if(pd)lo=mid; else hi=mid; } else { if(pd)hi=mid; else lo=mid; } }
        return best;
      }
      var p = run(dark); if (cr(bg, p) >= minC) return p;
      var a = run(!dark); return cr(bg, p) >= cr(bg, a) ? p : a;
    }
    function resolveSem(bg, base, fb, hm, minC, dark){
      var bh = toHsl(bg), sh = toHsl(base);
      var dist = Math.sqrt(Math.pow(bg.r-base.r,2)+Math.pow(bg.g-base.g,2)+Math.pow(bg.b-base.b,2));
      if (bh.s >= 0.26 && bh.l > 0.06 && bh.l < 0.94 && hDist(bh.h, sh.h) < hm && (cr(bg, base) < 4.5 || dist < 0.36)) {
        return { hex: toHex(solveL(bg, fb, Math.max(minC, 4.2), dark)), shifted: true };
      }
      return { hex: toHex(solveL(bg, base, minC, dark)), shifted: false };
    }
    var bg = pHex(hex), light = lum(bg) >= 0.22, bh = toHsl(bg);
    var white = { r:1, g:1, b:1 }, darkInk = { r:17/255, g:24/255, b:39/255 };
    var ink = light ? darkInk : white;
    var toward = light ? darkInk : white;
    var track = toHex(mix(bg, toward, light ? 0.15 : 0.20));
    var innerTrack = toHex(mix(bg, toward, light ? 0.11 : 0.15));
    var outline = toHex(mix(bg, toward, light ? 0.16 : 0.14));
    var g = resolveSem(bg, pHex(light ? '#059669' : '#00E68C'), pHex(light ? '#0369A1' : '#7DD3FC'), 38, 4.0, light);
    var a = resolveSem(bg, pHex(light ? '#C26704' : '#FFC226'), pHex(light ? '#4F46E5' : '#A5B4FC'), 40, 3.6, light);
    var r = resolveSem(bg, pHex(light ? '#DC2626' : '#FF4F42'), pHex(light ? '#581C87' : '#FEF08A'), 36, 4.0, light);
    var agyBacked = cr(bg, pHex('#2F80FF')) < 2.2 || (bh.s >= 0.26 && hDist(bh.h, 217) < 38 && cr(bg, pHex('#2F80FF')) < 3.4);
    var claudeCanon = pHex('#E07A5F');
    var claudeBacked = cr(bg, claudeCanon) < 2.2 || (bh.s >= 0.26 && hDist(bh.h, toHsl(claudeCanon).h) < 38 && cr(bg, claudeCanon) < 3.4);
    var claudeCol = claudeBacked ? claudeCanon : solveL(bg, pHex(light ? '#C85A3F' : '#E07A5F'), 3.4, light);
    var backFill = toHex(light ? mix(darkInk, bg, 0.12) : mix(white, bg, 0.08));
    var shifted = g.shifted || a.shifted || r.shifted;
    var backed = agyBacked || claudeBacked;
    var inkHex = toHex(ink);

    function ringSvg(outerPct, outerCol, innerPct, innerCol, label, labelCol, isBacked) {
      var bgCircle = isBacked ? '<circle cx=""16"" cy=""16"" r=""8"" fill=""' + backFill + '""/>' : '';
      return '<svg width=""32"" height=""32"" viewBox=""0 0 32 32""><circle cx=""16"" cy=""16"" r=""13"" fill=""none"" stroke=""' + track + '"" stroke-width=""2.6""/><circle cx=""16"" cy=""16"" r=""13"" fill=""none"" stroke=""' + outerCol + '"" stroke-width=""2.6"" stroke-linecap=""round"" stroke-dasharray=""' + (outerPct*0.816).toFixed(1) + ' 82"" transform=""rotate(-90 16 16)""/>' + (innerPct != null ? '<circle cx=""16"" cy=""16"" r=""9.5"" fill=""none"" stroke=""' + innerTrack + '"" stroke-width=""2""/><circle cx=""16"" cy=""16"" r=""9.5"" fill=""none"" stroke=""' + innerCol + '"" stroke-width=""2"" stroke-linecap=""round"" stroke-dasharray=""' + (innerPct*0.596).toFixed(1) + ' 60"" transform=""rotate(-90 16 16)""/>' : '') + bgCircle + '<text x=""16"" y=""19"" text-anchor=""middle"" font-size=""8.5"" font-weight=""700"" fill=""' + labelCol + '"">' + label + '</text></svg>';
    }

    var pill = '<div style=""display:inline-flex;align-items:center;gap:12px;padding:7px 14px;border-radius:999px;background:' + esc(hex) + ';border:1px solid ' + outline + '"">';
    pill += '<div style=""display:flex;flex-direction:column;align-items:center;gap:2px"">' + ringSvg(92, g.hex, 72, a.hex, 'W', inkHex, false) + '<span class=""mono"" style=""font-size:9px;color:' + inkHex + '"">直 45ms</span></div>';
    pill += '<span style=""width:1px;height:30px;background:' + outline + '""></span>';
    pill += '<div style=""display:flex;flex-direction:column;align-items:center;gap:2px"">' + ringSvg(96, g.hex, null, null, 'O', inkHex, false) + '<span class=""mono"" style=""font-size:9px;font-weight:600;color:' + g.hex + '"">56.7 tok/s</span></div>';
    pill += '<div style=""display:flex;flex-direction:column;align-items:center;gap:2px"">' + ringSvg(98, g.hex, 12, r.hex, 'A', '#2F80FF', agyBacked) + '<span class=""mono"" style=""font-size:9px;font-weight:600;color:' + r.hex + '"">周 1%</span></div>';
    pill += '<div style=""display:flex;flex-direction:column;align-items:center;gap:2px"">' + ringSvg(42, a.hex, null, null, 'C', toHex(claudeCol), claudeBacked) + '<span class=""mono"" style=""font-size:9px;color:' + inkHex + '"">42%</span></div>';
    pill += '</div>';

    var badges = '<span class=""pill blue"">' + (light ? '浅底深墨' : '深底亮字') + '</span>' + (shifted ? ' <span class=""pill green"">已避让撞色环</span>' : '') + (backed ? ' <span class=""pill amber"">撞色标已托底</span>' : '');
    var note = shifted ? '检测到底色与语义环同色相，已自动切换高对比避让色。' : (backed ? '检测到部分彩色品牌标接近底色，已自动添加轻柔对比圆托。' : '文字、进度环、品牌标与轨道已通过对比度校准。');
    return '<div style=""display:flex;align-items:center;gap:12px;margin-top:10px;flex-wrap:wrap"">' + pill + '<div style=""min-width:160px;flex:1""><div>' + badges + '</div><div style=""font-size:10.5px;color:var(--ink-3);margin-top:4px"">' + note + '</div></div></div>';
  }

  function bindEvents() {
    var showAll = document.getElementById('showAllToggle');
    if (showAll) showAll.onchange = function(){ state.showAllApps = showAll.checked; render(); };
    var goTasks = document.getElementById('goTasksBtn');
    if (goTasks) goTasks.onclick = function(){ state.section = 'tasks'; render(); };
    var goUsageStrip = document.getElementById('goUsageStrip');
    if (goUsageStrip) goUsageStrip.onclick = function(){ state.section = 'usage'; state.usageApp = 'all'; state.usageTab = 'quota'; render(); };
    var netKpi = document.getElementById('netKpi');
    if (netKpi) netKpi.onclick = function(){ state.section = 'diagnostics'; render(); };
    var probeBtn = document.getElementById('probeNetBtn');
    if (probeBtn) probeBtn.onclick = function(){ post({ type: 'probe-network' }); };
    var resetNetBtn = document.getElementById('resetNetBtn');
    if (resetNetBtn) resetNetBtn.onclick = function(){ post({ type: 'offline-network-reset' }); };
    var openNetHistBtn = document.getElementById('openNetHistBtn');
    if (openNetHistBtn) openNetHistBtn.onclick = function(){ post({ type: 'open-network-history' }); };
    var rescanBtn = document.getElementById('rescanUsageBtn');
    if (rescanBtn) rescanBtn.onclick = function(){ post({ type: 'refresh-usage' }); };

    var search = document.getElementById('taskSearch');
    if (search) search.oninput = function(){ state.taskQuery = search.value; render(true); };
    var reqSearch = document.getElementById('reqSearch');
    if (reqSearch) reqSearch.oninput = function(){ state.reqQuery = reqSearch.value; render(true); };
    var priceSearch = document.getElementById('priceSearch');
    if (priceSearch) priceSearch.oninput = function(){ state.priceQuery = priceSearch.value; render(true); };
    var loadMore = document.getElementById('loadMoreReqs');
    if (loadMore) loadMore.onclick = function(){ state.reqLimit += 60; render(); };

    document.querySelectorAll('[data-jump-usage]').forEach(function(b){
      b.onclick = function(){ state.section = 'usage'; state.usageApp = b.getAttribute('data-jump-usage'); state.usageTab = 'quota'; render(); };
    });
    document.querySelectorAll('[data-utab]').forEach(function(b){
      b.onclick = function(){ state.usageTab = b.getAttribute('data-utab'); render(); };
    });
    document.querySelectorAll('[data-urange]').forEach(function(b){
      b.onclick = function(){ state.usageRange = b.getAttribute('data-urange'); render(); };
    });
    document.querySelectorAll('[data-uapp]').forEach(function(b){
      b.onclick = function(){ state.usageApp = b.getAttribute('data-uapp'); state.reqLimit = 60; render(); };
    });
    document.querySelectorAll('[data-rstat]').forEach(function(b){
      b.onclick = function(){ state.reqStatus = b.getAttribute('data-rstat'); render(); };
    });
    document.querySelectorAll('[data-esev]').forEach(function(b){
      b.onclick = function(){ state.errSeverity = b.getAttribute('data-esev'); render(); };
    });
    document.querySelectorAll('[data-wmetric]').forEach(function(b){
      b.onclick = function(){ state.weeklyMetric = b.getAttribute('data-wmetric'); render(); };
    });
    document.querySelectorAll('[data-wseries-app]').forEach(function(b){
      b.onclick = function(){ state.weeklySeriesByApp[b.getAttribute('data-wseries-app')] = b.getAttribute('data-wseries-key'); render(); };
    });
    document.querySelectorAll('[data-wref-series]').forEach(function(b){
      b.onclick = function(){ state.weeklyRefModelBySeries[b.getAttribute('data-wref-series')] = b.getAttribute('data-wref-model'); render(); };
    });
    document.querySelectorAll('[data-wexpand]').forEach(function(b){
      b.onclick = function(){ var id = b.getAttribute('data-wexpand'); state.weeklyExpandedApps[id] = !state.weeklyExpandedApps[id]; render(); };
    });

    var syncPricingBtn = document.getElementById('syncPricingBtn');
    if (syncPricingBtn) syncPricingBtn.onclick = function(){ post({ type:'sync-pricing-catalog' }); };
    var syncPricingBannerBtn = document.getElementById('syncPricingBannerBtn');
    if (syncPricingBannerBtn) syncPricingBannerBtn.onclick = function(){ post({ type:'sync-pricing-catalog' }); };
    var autoSyncChk = document.getElementById('autoSyncPricingChk');
    if (autoSyncChk) autoSyncChk.onchange = function(){ post({ type:'set-pricing-auto-sync', value: !!autoSyncChk.checked }); };
    document.querySelectorAll('[data-prefill-id]').forEach(function(b){
      b.onclick = function(){
        state.prefillPrice = {
          id: b.getAttribute('data-prefill-id') || '',
          name: b.getAttribute('data-prefill-name') || '',
          prov: b.getAttribute('data-prefill-prov') || '自定义',
          inp: b.getAttribute('data-prefill-in') || '2.0',
          cac: b.getAttribute('data-prefill-cache') || '0.2',
          cw: b.getAttribute('data-prefill-cw') || '0',
          outp: b.getAttribute('data-prefill-out') || '10.0'
        };
        state.showAddPrice = true;
        render();
      };
    });
    var toggleAddPrice = document.getElementById('toggleAddPrice');
    if (toggleAddPrice) toggleAddPrice.onclick = function(){ state.showAddPrice = !state.showAddPrice; if (!state.showAddPrice) state.prefillPrice = null; render(); };
    var resetPriceBtn = document.getElementById('resetPriceBtn');
    if (resetPriceBtn) resetPriceBtn.onclick = function(){ state.editingPriceId = null; post({ type:'reset-price-rules' }); };
    var saveNewPrice = document.getElementById('saveNewPriceBtn');
    if (saveNewPrice) saveNewPrice.onclick = function(){
      var id = (document.getElementById('newPriceId').value || '').trim();
      if (!id) return;
      post({
        type:'add-price-rule',
        id: id,
        displayName: (document.getElementById('newPriceName').value || '').trim() || id,
        provider: (document.getElementById('newPriceProv').value || '').trim() || '自定义',
        inputPerMillion: parseFloat(document.getElementById('newPriceIn').value) || 0,
        cachedInputPerMillion: parseFloat(document.getElementById('newPriceCache').value) || 0,
        cacheWritePerMillion: parseFloat(document.getElementById('newPriceCW').value) || 0,
        outputPerMillion: parseFloat(document.getElementById('newPriceOut').value) || 0
      });
      state.showAddPrice = false;
      state.prefillPrice = null;
      render();
    };
    document.querySelectorAll('[data-edit-price]').forEach(function(b){
      b.onclick = function(){
        var id = b.getAttribute('data-edit-price');
        state.editingPriceId = state.editingPriceId === id ? null : id;
        render();
      };
    });
    document.querySelectorAll('[data-del-price]').forEach(function(b){
      b.onclick = function(){ post({ type:'delete-price-rule', id:b.getAttribute('data-del-price') }); };
    });
    document.querySelectorAll('[data-revert-price]').forEach(function(b){
      b.onclick = function(){ post({ type:'revert-price-rule', id:b.getAttribute('data-revert-price') }); };
    });
    var applyEdit = document.getElementById('applyPriceEdit');
    if (applyEdit) applyEdit.onclick = function(){
      post({
        type:'update-price-rule',
        id: applyEdit.getAttribute('data-pid'),
        displayName: applyEdit.getAttribute('data-pname'),
        provider: applyEdit.getAttribute('data-pprov'),
        inputPerMillion: parseFloat(document.getElementById('epIn').value) || 0,
        cachedInputPerMillion: parseFloat(document.getElementById('epCache').value) || 0,
        cacheWritePerMillion: parseFloat(document.getElementById('epCW').value) || 0,
        outputPerMillion: parseFloat(document.getElementById('epOut').value) || 0
      });
      state.editingPriceId = null;
      render();
    };

    document.querySelectorAll('[data-tf]').forEach(function(b){
      b.onclick = function(){ state.taskFilter = b.getAttribute('data-tf'); render(); };
    });
    document.querySelectorAll('[data-watch]').forEach(function(b){
      b.onclick = function(){ post({ type:'watch', applicationId:'codex', id:b.getAttribute('data-watch'), watched: b.getAttribute('data-watched') !== '1' }); };
    });
    document.querySelectorAll('[data-open-task]').forEach(function(b){
      b.onclick = function(){ post({ type:'open-task', applicationId:'codex', id:b.getAttribute('data-open-task') }); };
    });
    document.querySelectorAll('[data-app-cmd]').forEach(function(b){
      b.onclick = function(){ post({ type:b.getAttribute('data-app-cmd'), applicationId:b.getAttribute('data-app-id') }); };
    });
    document.querySelectorAll('[data-move-app]').forEach(function(b){
      b.onclick = function(){ post({ type:'move-app-order', applicationId:b.getAttribute('data-move-app'), delta:Number(b.getAttribute('data-delta')) }); };
    });
    var pauseCodex = document.getElementById('toggleCodexPauseBtn');
    if (pauseCodex) pauseCodex.onclick = function(){ post({ type:'toggle-codex-pause' }); };

    document.querySelectorAll('[data-pref-tab]').forEach(function(b){
      b.onclick = function(){ state.prefTab = b.getAttribute('data-pref-tab'); render(); };
    });
    document.querySelectorAll('[data-set-theme]').forEach(function(b){
      b.onclick = function(){ post({ type:'set-theme', value:b.getAttribute('data-set-theme') }); };
    });
    document.querySelectorAll('[data-surface-hex]').forEach(function(b){
      b.onclick = function(){ post({ type:'set-surface-hex', value:b.getAttribute('data-surface-hex') }); };
    });
    document.querySelectorAll('[data-set-scale]').forEach(function(b){
      b.onclick = function(){ post({ type:'set-scale', value:Number(b.getAttribute('data-set-scale')) }); };
    });
    var colorInp = document.getElementById('customSurfaceColor');
    if (colorInp) colorInp.onchange = function(){ post({ type:'set-surface-hex', value:colorInp.value }); };
    var resetSurface = document.getElementById('resetSurfaceBtn');
    if (resetSurface) resetSurface.onclick = function(){ post({ type:'reset-surface-color' }); };
    var decPage = document.getElementById('decPageBtn');
    if (decPage) decPage.onclick = function(){
      var cur = Number((state.payload && state.payload.preferences && state.payload.preferences.appsPerPage) || 3);
      post({ type:'set-apps-per-page', value: Math.max(1, cur - 1) });
    };
    var incPage = document.getElementById('incPageBtn');
    if (incPage) incPage.onclick = function(){
      var cur = Number((state.payload && state.payload.preferences && state.payload.preferences.appsPerPage) || 3);
      post({ type:'set-apps-per-page', value: Math.min(9, cur + 1) });
    };
    var resetPos = document.getElementById('resetPosBtn');
    if (resetPos) resetPos.onclick = function(){ post({ type:'reset-floating-position' }); };

    document.querySelectorAll('[data-pref]').forEach(function(b){
      b.onclick = function(){
        var k = b.getAttribute('data-pref'), raw = b.getAttribute('data-val');
        var val = raw === 'true' ? true : (raw === 'false' ? false : raw);
        post({ type: k, value: val });
      };
    });
  }

  var CC_CSS_VARS = ['--bg','--sidebar','--card','--card-el','--subtle','--subtle-hover','--border','--border-strong','--shadow','--ink','--ink-2','--ink-3','--green','--accent-fg','--blue','--cyan','--amber','--red','--teal','--track'];

  function applyControlCenterTheme(themeMode, floatingHex) {
    var root = document.documentElement;
    if (themeMode !== 'follow') {
      CC_CSS_VARS.forEach(function(k){ root.style.removeProperty(k); });
      root.setAttribute('data-theme', themeMode === 'light' ? 'light' : 'dark');
      return;
    }
    var hex = String(floatingHex || '#000000').trim().toUpperCase();
    if (hex === '#000000') {
      CC_CSS_VARS.forEach(function(k){ root.style.removeProperty(k); });
      root.setAttribute('data-theme', 'dark');
      return;
    }
    if (hex === '#F8FAFC' || hex === '#FFFFFF') {
      CC_CSS_VARS.forEach(function(k){ root.style.removeProperty(k); });
      root.setAttribute('data-theme', 'light');
      return;
    }
    function c01(v){ return Math.min(1, Math.max(0, v)); }
    function pHex(raw){
      var s = String(raw || '#000000').trim().replace(/^#/, '');
      if (s.length === 3) s = s[0]+s[0]+s[1]+s[1]+s[2]+s[2];
      if (!/^[0-9a-fA-F]{6}$/.test(s)) return { r:0, g:0, b:0 };
      var n = parseInt(s, 16);
      return { r:((n>>16)&255)/255, g:((n>>8)&255)/255, b:(n&255)/255 };
    }
    function toHex(c){
      var f = function(v){ var h = Math.round(c01(v)*255).toString(16); return h.length < 2 ? '0'+h : h; };
      return ('#' + f(c.r) + f(c.g) + f(c.b)).toUpperCase();
    }
    function lum(c){
      var l = function(v){ return v <= 0.03928 ? v/12.92 : Math.pow((v+0.055)/1.055, 2.4); };
      return 0.2126*l(c.r) + 0.7152*l(c.g) + 0.0722*l(c.b);
    }
    function cr(a, b){ var la = lum(a), lb = lum(b); return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05); }
    function mix(a, b, t){ var w = c01(t); return { r:a.r+(b.r-a.r)*w, g:a.g+(b.g-a.g)*w, b:a.b+(b.b-a.b)*w }; }
    function toHsl(c){
      var mx = Math.max(c.r, c.g, c.b), mn = Math.min(c.r, c.g, c.b), d = mx - mn, l = (mx + mn) * 0.5;
      if (d <= 0.0001) return { h:0, s:0, l:l };
      var s = d / (1 - Math.abs(2*l - 1));
      var h = mx === c.r ? 60 * (((c.g - c.b)/d) % 6) : (mx === c.g ? 60 * ((c.b - c.r)/d + 2) : 60 * ((c.r - c.g)/d + 4));
      if (h < 0) h += 360;
      return { h:h, s:c01(s), l:c01(l) };
    }
    function fromHsl(h, s, l){
      var hue = ((h%360)+360)%360, sat = c01(s), lig = c01(l);
      if (sat <= 0.0001) return { r:lig, g:lig, b:lig };
      var c = (1 - Math.abs(2*lig - 1)) * sat, x = c * (1 - Math.abs((hue/60)%2 - 1)), m = lig - c/2;
      var r1=0, g1=0, b1=0;
      if (hue < 60){ r1=c; g1=x; } else if (hue < 120){ r1=x; g1=c; } else if (hue < 180){ g1=c; b1=x; }
      else if (hue < 240){ g1=x; b1=c; } else if (hue < 300){ r1=x; b1=c; } else { r1=c; b1=x; }
      return { r:c01(r1+m), g:c01(g1+m), b:c01(b1+m) };
    }
    function hDist(a, b){ var d = Math.abs(a - b) % 360; return Math.min(d, 360 - d); }
    function solveL(bg, base, minC, dark){
      if (cr(bg, base) >= minC) return base;
      var hsl = toHsl(base);
      function run(pd){
        var lo = pd ? 0.06 : hsl.l, hi = pd ? hsl.l : 0.96, best = fromHsl(hsl.h, hsl.s, pd ? 0.06 : 0.96);
        for (var i=0;i<14;i++){ var mid=(lo+hi)*0.5, cand=fromHsl(hsl.h, hsl.s, mid); if (cr(bg, cand)>=minC){ best=cand; if(pd)lo=mid; else hi=mid; } else { if(pd)hi=mid; else lo=mid; } }
        return best;
      }
      var p = run(dark); if (cr(bg, p) >= minC) return p;
      var a = run(!dark); return cr(bg, p) >= cr(bg, a) ? p : a;
    }
    function resolveSem(bg, base, fb, hm, minC, dark){
      var bh = toHsl(bg), sh = toHsl(base);
      var dist = Math.sqrt(Math.pow(bg.r-base.r,2)+Math.pow(bg.g-base.g,2)+Math.pow(bg.b-base.b,2));
      if (bh.s >= 0.26 && bh.l > 0.06 && bh.l < 0.94 && hDist(bh.h, sh.h) < hm && (cr(bg, base) < 4.5 || dist < 0.36)) {
        return solveL(bg, fb, Math.max(minC, 4.2), dark);
      }
      return solveL(bg, base, minC, dark);
    }
    var base = pHex(hex), light = lum(base) >= 0.22, bh = toHsl(base);
    var white = { r:1, g:1, b:1 }, black = { r:0, g:0, b:0 }, darkAnchor = { r:17/255, g:24/255, b:39/255 };
    var wBg, sBg, cBg, ceBg;
    if (light) {
      wBg = bh.s > 0.60 ? fromHsl(bh.h, Math.min(bh.s, 0.55), Math.max(bh.l, 0.84)) : base;
      sBg = mix(wBg, darkAnchor, 0.055);
      cBg = mix(wBg, white, 0.68);
      ceBg = mix(cBg, wBg, 0.45);
    } else {
      wBg = (bh.s > 0.62 || bh.l > 0.22) ? fromHsl(bh.h, Math.min(bh.s, 0.58), Math.min(Math.max(bh.l, 0.07), 0.16)) : base;
      sBg = mix(wBg, black, 0.22);
      cBg = mix(wBg, white, 0.065);
      ceBg = mix(wBg, white, 0.115);
    }
    var toward = light ? darkAnchor : white;
    var ink = light ? (cr(cBg, darkAnchor) >= 7.0 ? darkAnchor : black) : white;
    var muted = mix(cBg, ink, 0.64);
    if (cr(cBg, muted) < 4.5) {
      var lo=0.64, hi=1.0;
      for (var i=0;i<12;i++){ var mid=(lo+hi)*0.5; if (cr(cBg, mix(cBg, ink, mid)) >= 4.5) hi=mid; else lo=mid; }
      muted = mix(cBg, ink, hi);
    }
    var gCol = resolveSem(cBg, pHex(light ? '#059669' : '#00E68C'), pHex(light ? '#0369A1' : '#7DD3FC'), 38, 4.0, light);
    var aCol = resolveSem(cBg, pHex(light ? '#C26704' : '#FFC226'), pHex(light ? '#4F46E5' : '#A5B4FC'), 40, 3.6, light);
    var rCol = resolveSem(cBg, pHex(light ? '#DC2626' : '#FF4F42'), pHex(light ? '#581C87' : '#FEF08A'), 36, 4.0, light);
    var cyCol = resolveSem(cBg, pHex(light ? '#0284C7' : '#38BDF8'), pHex(light ? '#065F46' : '#6EE7B7'), 36, 3.8, light);
    var bCol = solveL(cBg, pHex(light ? '#2563EB' : '#3B82F6'), 3.6, light);
    var tCol = resolveSem(cBg, pHex(light ? '#0D9488' : '#5ED6B9'), pHex(light ? '#0369A1' : '#7DD3FC'), 36, 3.8, light);
    var accentFg = cr(gCol, white) >= cr(gCol, black) ? '#FFFFFF' : '#05070A';

    root.setAttribute('data-theme', light ? 'light' : 'dark');
    root.style.setProperty('--bg', toHex(wBg));
    root.style.setProperty('--sidebar', toHex(sBg));
    root.style.setProperty('--card', toHex(cBg));
    root.style.setProperty('--card-el', toHex(ceBg));
    root.style.setProperty('--subtle', toHex(mix(cBg, toward, light ? 0.055 : 0.075)));
    root.style.setProperty('--subtle-hover', toHex(mix(cBg, toward, light ? 0.10 : 0.14)));
    root.style.setProperty('--border', toHex(mix(wBg, toward, light ? 0.11 : 0.10)));
    root.style.setProperty('--border-strong', toHex(mix(wBg, toward, light ? 0.18 : 0.17)));
    root.style.setProperty('--shadow', light ? '0 2px 6px rgba(0,0,0,0.045)' : 'none');
    root.style.setProperty('--ink', toHex(ink));
    root.style.setProperty('--ink-2', toHex(mix(cBg, ink, light ? 0.72 : 0.70)));
    root.style.setProperty('--ink-3', toHex(muted));
    root.style.setProperty('--green', toHex(gCol));
    root.style.setProperty('--accent-fg', accentFg);
    root.style.setProperty('--blue', toHex(bCol));
    root.style.setProperty('--cyan', toHex(cyCol));
    root.style.setProperty('--amber', toHex(aCol));
    root.style.setProperty('--red', toHex(rCol));
    root.style.setProperty('--teal', toHex(tCol));
    root.style.setProperty('--track', toHex(mix(cBg, toward, light ? 0.15 : 0.20)));
  }

  function render(preserveFocus) {
    var activeEl = preserveFocus ? document.activeElement : null;
    var activeId = activeEl && activeEl.id ? activeEl.id : null;
    var selStart = (activeEl && typeof activeEl.selectionStart === 'number') ? activeEl.selectionStart : null;

    var p = state.payload || {};
    var pref = p.preferences || {};
    var theme = (pref.controlCenterTheme === 'light' || pref.controlCenterTheme === 'follow') ? pref.controlCenterTheme : 'dark';
    var surfaceHex = (pref.floatingSurfaceHex || '#000000').toUpperCase();
    applyControlCenterTheme(theme, surfaceHex);
    document.getElementById('themeToggleBtn').textContent = theme === 'dark' ? tr('亮版', 'Light') : (theme === 'light' ? tr('跟随浮窗', 'Follow Rail') : tr('暗版', 'Dark'));

    var sec = SECTIONS.filter(function(s){ return s.id === state.section; })[0] || SECTIONS[0];
    document.getElementById('pageTitle').textContent = isEn() ? sec.titleEn : sec.title;
    document.getElementById('pageSub').textContent = isEn() ? sec.subEn : sec.sub;
    document.getElementById('versionLabel').textContent = (p.version ? 'v' + p.version + ' · ' : '') + tr('只读控制中心', 'Read-Only Hub');
    var codex = getApp('codex');
    var cDot = document.getElementById('codexDot');
    cDot.className = 'dot ' + (p.codexPaused ? 'amber' : (codex && codex.open ? 'green' : ''));
    document.getElementById('codexStatus').textContent = p.codexPaused ? '已暂停只读轮询' : (codex && codex.open ? 'Codex 已连接 · 只读' : '等待 Codex 启动');
    var fVis = pref.floatingVisible !== false;
    document.getElementById('widgetDot').className = 'dot ' + (fVis ? 'blue' : '');
    document.getElementById('widgetStatus').textContent = fVis ? '桌面浮窗运行中' : '桌面浮窗已隐藏';
    document.getElementById('toggleWidgetBtn').textContent = fVis ? '隐藏浮窗' : '显示浮窗';
    var nb = document.getElementById('noticeBanner');
    var notice = codex && codex.state && codex.state.notice;
    if (isPrivacy()) notice = tr('演示隐私', 'Presentation privacy');
    if (notice) { nb.textContent = notice; nb.style.display = 'inline-block'; } else { nb.style.display = 'none'; }

    renderNav();
    var body = '';
    if (state.section === 'overview') body = renderOverview();
    else if (state.section === 'usage') body = renderUsage();
    else if (state.section === 'tasks') body = renderTasks();
    else if (state.section === 'diagnostics') body = renderDiagnostics();
    else if (state.section === 'apps') body = renderApps();
    else body = renderPreferences();
    document.getElementById('content').innerHTML = body;
    bindEvents();

    if (activeId) {
      var nextEl = document.getElementById(activeId);
      if (nextEl && typeof nextEl.focus === 'function') {
        nextEl.focus();
        if (selStart !== null && typeof nextEl.setSelectionRange === 'function') {
          try { nextEl.setSelectionRange(selStart, selStart); } catch(e) {}
        }
      }
    }
  }

  document.getElementById('refreshBtn').onclick = function(){
    post({ type:'refresh', applicationId:'codex' });
    post({ type:'refresh-usage' });
  };
  document.getElementById('themeToggleBtn').onclick = function(){
    var raw = state.payload && state.payload.preferences && state.payload.preferences.controlCenterTheme;
    var next = raw === 'dark' || !raw ? 'light' : (raw === 'light' ? 'follow' : 'dark');
    post({ type:'set-theme', value: next });
  };
  document.getElementById('toggleWidgetBtn').onclick = function(){
    var cur = !(state.payload && state.payload.preferences && state.payload.preferences.floatingVisible === false);
    post({ type:'toggle-floating-visible', value: !cur });
  };

  if (window.chrome && window.chrome.webview) {
    window.chrome.webview.addEventListener('message', function(ev){
      var msg = ev.data;
      if (typeof msg === 'string') { try { msg = JSON.parse(msg); } catch(e) { return; } }
      if (msg && msg.type === 'state') {
        state.payload = msg.payload;
        if (isPrivacy()) {
          state.taskQuery = ''; state.reqQuery = '';
          state.editingPriceId = null; state.showAddPrice = false;
        }
        var editingInput = document.activeElement && (document.activeElement.tagName === 'INPUT');
        if (!editingInput || state.editingPriceId === null && !state.showAddPrice) {
          render(editingInput);
        }
      } else if (msg && msg.type === 'navigate') {
        if (msg.section) state.section = msg.section;
        if (msg.appId) { state.usageApp = msg.appId; state.usageTab = 'quota'; }
        render();
      }
    });
  }
  render();
  post({ type: 'ready' });
})();
</script>
</body>
</html>";
  }
}
