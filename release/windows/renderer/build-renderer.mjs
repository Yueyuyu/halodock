import assert from 'node:assert/strict';
import {readFile,readdir,writeFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {resolve} from 'node:path';
import {build,createServer} from 'vite';
import react from '@vitejs/plugin-react';
import {createElement} from 'react';
import {renderToStaticMarkup} from 'react-dom/server';

// 只在由 build-installer 创建的固定提交导出目录中运行。没有 publicDir、开发服务器、机器人适配器或源码映射。
const root=resolve('systems/pulse-desktop'), out=resolve('public-renderer');

const TELEMETRY_CSS=`
[data-ui-system="pulse-desktop"] .pd-summary { gap:4px; }
[data-ui-system="pulse-desktop"] .pd-summary[data-has-speed="true"] { height:72px; }
[data-ui-system="pulse-desktop"] .pd-speed { font:600 10.5px/13px var(--pd-font); font-variant-numeric:tabular-nums; color:var(--pd-green); white-space:nowrap; }
[data-ui-system="pulse-desktop"] .pd-task-speed { margin-left:6px; font-weight:500; font-variant-numeric:tabular-nums; color:var(--pd-green); }
[data-ui-system="pulse-desktop"] .pd-telemetry { border-top:1px solid var(--pd-line); margin-top:12px; padding-top:10px; }
[data-ui-system="pulse-desktop"] .pd-telemetry-toggle { width:100%; display:flex; align-items:center; justify-content:space-between; gap:6px; background:none; border:0; padding:2px 0; color:#fff; font-size:12px; }
[data-ui-system="pulse-desktop"] .pd-telemetry-speed { display:inline-flex; align-items:center; gap:6px; font-size:13px; font-weight:600; font-variant-numeric:tabular-nums; color:var(--pd-green); }
[data-ui-system="pulse-desktop"] .pd-telemetry-muted { display:inline-flex; align-items:center; gap:6px; font-size:12px; color:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-telemetry-right { display:inline-flex; align-items:center; gap:6px; font-variant-numeric:tabular-nums; }
[data-ui-system="pulse-desktop"] .pd-telemetry-ctx { font-size:12px; color:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-telemetry-ctx-warn { font-size:12px; color:var(--pd-amber); }
[data-ui-system="pulse-desktop"] .pd-telemetry-chevron { font-size:10px; color:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-telemetry-details { display:flex; flex-direction:column; gap:8px; margin-top:8px; }
[data-ui-system="pulse-desktop"] .pd-telemetry-grid { display:flex; justify-content:space-between; gap:8px; }
[data-ui-system="pulse-desktop"] .pd-telemetry-grid > div { display:flex; flex-direction:column; gap:2px; min-width:0; }
[data-ui-system="pulse-desktop"] .pd-telemetry-grid span { font-size:11px; color:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-telemetry-grid strong { font:500 12px var(--pd-font); font-variant-numeric:tabular-nums; color:#fff; white-space:nowrap; }
[data-ui-system="pulse-desktop"] .pd-telemetry-spark { width:100%; height:24px; display:block; }
[data-ui-system="pulse-desktop"] .pd-telemetry-bar > div:first-child,
[data-ui-system="pulse-desktop"] .pd-telemetry-row { display:flex; justify-content:space-between; gap:6px; font-size:12px; }
[data-ui-system="pulse-desktop"] .pd-telemetry-bar span,
[data-ui-system="pulse-desktop"] .pd-telemetry-row span { color:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-telemetry-bar strong,
[data-ui-system="pulse-desktop"] .pd-telemetry-row strong { font:500 12px var(--pd-font); font-variant-numeric:tabular-nums; color:#fff; }
`;

const publicSlotPlugin={name:'pulse-public-slots',enforce:'pre',transform(code,id){
  const norm=id.replaceAll('\\','/');

  if(norm.endsWith('/desktop/live-state.js')){
    const target="return {...value,remaining:value.quotaState==='ready'?value.remaining:null};";
    assert.ok(code.includes(target),'Pinned live-state return changed');
    return "import {sanitizeTelemetry} from '../web/PublicTelemetry.jsx';\n"+code.replace(
      target,
      "return {...value,remaining:value.quotaState==='ready'?value.remaining:null,telemetry:sanitizeTelemetry(value.telemetry)};"
    );
  }

  if(norm.endsWith('/desktop/account-state.js')){
    const winMap="quotaWindows:windows.map(window=>({label:window.label,remaining:window.remaining,resetLabel:quotaResetLabel(window.resetsAt)})),";
    const endMarker="authorizationBlocked:state.authorizationBlocked===true,readMode:state.readMode??'auto'};";
    assert.ok(code.includes(winMap)&&code.includes(endMarker),'Pinned account-state changed');
    return "import {sanitizeTelemetry} from '../web/PublicTelemetry.jsx';\n"+code
      .replace(winMap,"quotaWindows:windows.map(window=>({label:window.label,remaining:window.remaining,resetLabel:window.resetsAt===null&&window.remaining===100?'满额，开始使用后计时':quotaResetLabel(window.resetsAt)})),")
      .replace("resetLabel:quotaResetLabel(windows[0]?.resetsAt),","resetLabel:windows[0]?.resetsAt===null&&windows[0]?.remaining===100?'满额，开始使用后计时':quotaResetLabel(windows[0]?.resetsAt),")
      .replace(endMarker,"authorizationBlocked:state.authorizationBlocked===true,readMode:state.readMode??'auto',telemetry:state.readMode==='off'?null:sanitizeTelemetry(state.telemetry)};");
  }

  if(norm.endsWith('/desktop/application-state.js')){
    const codexPush="applications.push({id:entry.id,name:'Codex',iconMode:entry.iconMode,remaining:state.remaining,tasks:state.tasks,quotaState:state.quotaState,taskState:state.tasksState,resetLabel:quotaResetLabel(state.resetsAt),sourceLabel:'本机实时 · 只读',notice:state.notice});";
    assert.ok(code.includes(codexPush),'Pinned application-state changed');
    return code.replace(
      codexPush,
      "applications.push({id:entry.id,name:'Codex',iconMode:entry.iconMode,remaining:state.remaining,tasks:state.tasks,quotaState:state.quotaState,taskState:state.tasksState,resetLabel:quotaResetLabel(state.resetsAt),sourceLabel:'本机实时 · 只读',notice:state.notice,telemetry:state.telemetry??null});"
    );
  }

  if(norm.endsWith('/web/components.css')){
    return code+TELEMETRY_CSS;
  }

  if(norm.endsWith('/web/PulseDock.jsx')){
    let next=code;
    // 1. Task row inline tok/s badge
    const taskMeta="<span className=\"pd-task-meta\">{task.state === 'unavailable' ? taskLabels.unavailable : task.detail || taskLabels[task.state]}</span>";
    assert.ok(next.includes(taskMeta),'Pinned task meta slot changed');
    next=next.replace(
      taskMeta,
      "<span className=\"pd-task-meta\">{task.state === 'unavailable' ? taskLabels.unavailable : task.detail || taskLabels[task.state]}{typeof task.tokPerSecond==='number'&&Number.isFinite(task.tokPerSecond)&&<span className=\"pd-task-speed\">{task.tokPerSecond.toFixed(1)} tok/s</span>}</span>"
    );

    // 2. Dynamic Option A slot heights & rail height (64px width untouched; 72px when entry has speed, 58px otherwise)
    const railCalc="const railHeight=(attached?150:102)+(Math.min(entries.length,3)-1)*76+(pageCount>1?32:0);\n  const panelOffset=(selectedIndex%3)*76;";
    assert.ok(next.includes(railCalc),'Pinned railHeight calc changed');
    next=next.replace(
      railCalc,
      `const endPad=attached?46:22;
  const slotTops=[]; let slotCursor=endPad;
  for(let i=0;i<visibleEntries.length;i++){
    slotTops.push(slotCursor);
    const hasSpd=Boolean(visibleEntries[i].telemetry&&Number.isFinite(visibleEntries[i].telemetry.tokensPerSecond));
    slotCursor+=(hasSpd?72:58)+(i+1<visibleEntries.length?18:0);
  }
  const railHeight=slotCursor+endPad+(pageCount>1?32:0);
  const panelOffset=Math.max(0,(slotTops[selectedIndex%3]??endPad)-endPad);`
    );

    // 3. Outer rail Option A green tok/s line right under percentage
    const summaryStart="return <button key={entry.id} type=\"button\" className=\"pd-summary\" data-application={entry.id} data-tone={quotaTone(entryValue)} style={{top:(attached?46:22)+index*76}}";
    const valueSpan="<span className=\"pd-value\">{entryValue===null?'—':`${entryValue}%`}</span>";
    assert.ok(next.includes(summaryStart)&&next.includes(valueSpan),'Pinned summary slot changed');
    next=next
      .replace(summaryStart,"const hasSpd=Boolean(entry.telemetry&&Number.isFinite(entry.telemetry.tokensPerSecond));\n          return <button key={entry.id} type=\"button\" className=\"pd-summary\" data-application={entry.id} data-tone={quotaTone(entryValue)} data-has-speed={hasSpd?'true':undefined} style={{top:slotTops[index]??((attached?46:22)+index*76)}}")
      .replace(valueSpan,"<span className=\"pd-value\">{entryValue===null?'—':`${entryValue}%`}</span>{hasSpd&&<span className=\"pd-speed\">{entry.telemetry.tokensPerSecond.toFixed(1)}/s</span>}");

    // 4. Replace private account slot with PublicTelemetrySection + PublicAccountControls
    const start=next.indexOf('{(selected.canRead||selected.canAuthorize)&&onApplicationAccountAction&&<div className="pd-account"');
    const end=next.indexOf("{taskState !== 'ready' &&",start);
    assert.ok(start>=0&&end>start,'Pinned account slot changed');
    return "import {PublicAccountControls} from './PublicAccountControls.jsx';\nimport {PublicTelemetrySection} from './PublicTelemetry.jsx';\n"+
      next.slice(0,start)+
      '<PublicTelemetrySection appId={selected.id} telemetry={selected.telemetry}/>'+
      '<PublicAccountControls entry={selected} disabled={disabled} action={onApplicationAccountAction}/>'+
      next.slice(end);
  }
}};

const config={configFile:false,publicDir:false,base:'./',plugins:[publicSlotPlugin,react()],logLevel:'warn'};
await build({...config,root:resolve(root,'desktop'),mode:'production',build:{
  outDir:out,emptyOutDir:true,assetsInlineLimit:0,sourcemap:false,modulePreload:{polyfill:false},
  rollupOptions:{output:{entryFileNames:'assets/desktop.js',assetFileNames:asset=>
    asset.names.some(name=>name.endsWith('.css'))?'assets/desktop.css':'assets/[name][extname]'}},
}});
const assets=['antigravity.svg','claude.svg','cursor.svg','desktop.css','desktop.js','grok.svg','kimi.svg','openai.svg'];
assert.deepEqual((await readdir(out)).sort(),['assets','index.html']);
assert.deepEqual((await readdir(resolve(out,'assets'))).sort(),assets);
const html=await readFile(resolve(out,'index.html'),'utf8');
for (const name of ['desktop.js','desktop.css']) assert.ok(html.includes('./assets/'+name),name);
const js=await readFile(resolve(out,'assets/desktop.js'),'utf8');
assert.doesNotMatch(js,/grok-bot-engine|original-data\.js|pulse-local\/|__pulse-local__|mountPulseBot|sourceMappingURL|只读复用桌面登录/);
const hashes={};
for(const name of ['index.html',...assets.map(asset=>'assets/'+asset)]) {
  hashes[name]=createHash('sha256').update(await readFile(resolve(out,name))).digest('hex');
}
await writeFile(resolve(out,'PUBLIC-BRAND.json'),JSON.stringify({schemaVersion:1,distribution:'public-brand',files:hashes},null,2));

// SSR 使用真正发布的组件及固定快照，不打开窗口。测试品牌图标、同意门禁与双端一致的 tok/s 外轨与气泡遥测。
const server=await createServer({...config,root,server:{middlewareMode:true,hmr:false},appType:'custom'});
try {
  const {PulseDesktopDock,requestPublicAccountAction}=await server.ssrLoadModule('/web/index.js');
  for (const [id,name,brandIcon] of [['codex','Codex','/openai.svg'],['antigravity','Antigravity','/antigravity.svg'],['zcode','ZCode',null]]) {
    const markup=renderToStaticMarkup(createElement(PulseDesktopDock,{mode:'expanded',onApplicationIconChange(){},
      applications:[{id,name,brandIcon,brandLabel:'Z',iconMode:'brand',tasks:[],quotaState:'unavailable',taskState:'unsupported'}]}));
    assert.ok(markup.includes('data-source="pulse-brand"')&&markup.includes('data-application="'+id+'"'));
    assert.ok(brandIcon?markup.includes(brandIcon):markup.includes('pd-brand-label'));
    assert.doesNotMatch(markup,/图标样式|机器人|pulse-upstream/);
  }
  const sent=[];
  requestPublicAccountAction('cursor','resume-auto',()=>true,(...action)=>sent.push(action));
  requestPublicAccountAction('antigravity','resume-auto',()=>false,(...action)=>sent.push(action));
  requestPublicAccountAction('claude','authorize',()=>false,(...action)=>sent.push(action));
  assert.equal(sent.length,0);
  requestPublicAccountAction('antigravity','resume-auto',message=>message.includes('官方 agy CLI'),(...action)=>sent.push(action));
  requestPublicAccountAction('claude','authorize',message=>message.includes('官方网页登录'),(...action)=>sent.push(action));
  assert.deepEqual(sent,[['antigravity','resume-auto'],['claude','authorize']]);
  for(const [id,label,absent] of [['claude','使用官方网页登录','允许官方 CLI 查询'],['antigravity','允许官方 CLI 查询','使用官方网页登录']]){
    const markup=renderToStaticMarkup(createElement(PulseDesktopDock,{mode:'expanded',onApplicationAccountAction(){},applications:[{
      id,name:id,iconMode:'brand',tasks:[],canRead:true,canAuthorize:id==='claude',readMode:'off',quotaState:'unavailable',taskState:'unsupported',authState:'signed-out'}]}));
    assert.ok(markup.includes(label)&&!markup.includes(absent)&&!markup.includes('恢复自动读取'));
  }

  // 验证外轨 Option A tok/s 与气泡内遥测卡片（Codex 与 Antigravity 展示，Grok Bot 不伪造）
  const agyTel={tokensPerSecond:165.9,averageTokensPerSecond:147.4,peakTokensPerSecond:293.6,lastOutputTokens:2064,lastStepDuration:12.4,recentSpeeds:[114.5,156.0,165.9],contextUsedTokens:270843,contextWindowTokens:512000,cachedInputTokens:224269,totalInputTokens:228526};
  const codexTel={tokensPerSecond:66.2,averageTokensPerSecond:60.1,peakTokensPerSecond:78.4,lastOutputTokens:1240,lastStepDuration:18.7,recentSpeeds:[58.1,66.2],contextUsedTokens:64600,contextWindowTokens:258400,cachedInputTokens:61200,totalInputTokens:64600};
  const multiMarkup=renderToStaticMarkup(createElement(PulseDesktopDock,{mode:'expanded',applications:[
    {id:'antigravity',name:'Antigravity',brandIcon:'/antigravity.svg',iconMode:'brand',remaining:93,quotaState:'ready',taskState:'unsupported',tasks:[],telemetry:agyTel},
    {id:'codex',name:'Codex',brandIcon:'/openai.svg',iconMode:'brand',remaining:46,quotaState:'ready',taskState:'ready',tasks:[],telemetry:codexTel},
    {id:'grok-bot',name:'Grok Bot',brandIcon:'/grok.svg',iconMode:'brand',remaining:91,quotaState:'ready',taskState:'unsupported',tasks:[],telemetry:null}
  ]}));
  assert.ok(multiMarkup.includes('165.9/s')&&multiMarkup.includes('66.2/s'),'外轨应展示 Codex 与 Antigravity 绿色速率');
  assert.ok(multiMarkup.includes('165.9 tok/s')&&multiMarkup.includes('上下文 53%'),'展开气泡应展示速率与上下文占比');

  const grokMarkup=renderToStaticMarkup(createElement(PulseDesktopDock,{mode:'expanded',applications:[
    {id:'grok-bot',name:'Grok Bot',brandIcon:'/grok.svg',iconMode:'brand',remaining:91,quotaState:'ready',taskState:'unsupported',tasks:[],telemetry:null}
  ]}));
  assert.doesNotMatch(grokMarkup,/pd-speed|pd-telemetry/,'无速率数据源的 Grok Bot 不得伪造速率');

  console.log('已验证公开 renderer：品牌 SVG / 名称回退，无图标选择器，第三方读取需明确同意，外轨与详情 tok/s 遥测通过。');
} finally {await server.close();}
