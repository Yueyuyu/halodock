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

// 与 macOS 侧完全一致的蓝底主调 Antigravity 图标（无 feGaussianBlur 滤镜偏移，确保暗底与亮底视觉精准一致）。
const ANTIGRAVITY_SVG=`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="64" height="64"><defs><linearGradient id="agBase" x1="12" y1="23" x2="12" y2="1" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#4A9BFF"/><stop offset="55%" stop-color="#2F80FF"/><stop offset="100%" stop-color="#4285F4"/></linearGradient><radialGradient id="agGreen" cx="6.2" cy="8.8" r="7.2" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#34A853" stop-opacity="0.95"/><stop offset="55%" stop-color="#34A853" stop-opacity="0.45"/><stop offset="100%" stop-color="#34A853" stop-opacity="0"/></radialGradient><radialGradient id="agYellow" cx="10.8" cy="2.0" r="6.0" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#FBBC05" stop-opacity="0.98"/><stop offset="52%" stop-color="#FBBC05" stop-opacity="0.45"/><stop offset="100%" stop-color="#FBBC05" stop-opacity="0"/></radialGradient><radialGradient id="agRed" cx="16.4" cy="5.0" r="6.2" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#EA4335" stop-opacity="0.96"/><stop offset="52%" stop-color="#EA4335" stop-opacity="0.42"/><stop offset="100%" stop-color="#EA4335" stop-opacity="0"/></radialGradient><radialGradient id="agBlueCore" cx="12.0" cy="16.5" r="10.2" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#358BFF" stop-opacity="0.88"/><stop offset="60%" stop-color="#358BFF" stop-opacity="0.35"/><stop offset="100%" stop-color="#358BFF" stop-opacity="0"/></radialGradient><clipPath id="agClip"><path d="M21.751 22.607c1.34 1.005 3.35.335 1.508-1.508C17.73 15.74 18.904 1 12.037 1 5.17 1 6.342 15.74.815 21.1c-2.01 2.009.167 2.511 1.507 1.506 5.192-3.517 4.857-9.714 9.715-9.714 4.857 0 4.522 6.197 9.714 9.715z"/></clipPath></defs><g clip-path="url(#agClip)"><rect x="-2" y="0" width="28" height="24" fill="url(#agBase)"/><rect x="-2" y="0" width="28" height="24" fill="url(#agGreen)"/><rect x="-2" y="0" width="28" height="24" fill="url(#agYellow)"/><rect x="-2" y="0" width="28" height="24" fill="url(#agRed)"/><rect x="-2" y="0" width="28" height="24" fill="url(#agBlueCore)"/></g></svg>`;

const TELEMETRY_CSS=`
[data-ui-system="pulse-desktop"] .pd-summary { gap:3px; }
[data-ui-system="pulse-desktop"] .pd-summary[data-has-speed="true"] { height:72px; }
[data-ui-system="pulse-desktop"] .pd-summary[data-dual="true"] { height:70px; }
[data-ui-system="pulse-desktop"] .pd-summary[data-dual="true"][data-has-speed="true"] { height:84px; }
[data-ui-system="pulse-desktop"] .pd-ring[data-dual="true"] .pd-ring-track { stroke-width:2.8px; }
[data-ui-system="pulse-desktop"] .pd-ring[data-dual="true"] .pd-ring-value { stroke-width:2.8px; }
[data-ui-system="pulse-desktop"] .pd-ring-inner-track { fill:none; stroke:rgba(255,255,255,0.14); stroke-width:2.2px; }
[data-ui-system="pulse-desktop"] .pd-ring-inner-value { fill:none; stroke:var(--pd-green); stroke-width:2.2px; stroke-linecap:round; }
[data-ui-system="pulse-desktop"] .pd-ring-inner-value[data-tone="caution"] { stroke:var(--pd-amber); }
[data-ui-system="pulse-desktop"] .pd-ring-inner-value[data-tone="critical"] { stroke:var(--pd-red); }
[data-ui-system="pulse-desktop"] .pd-ring-inner-value[data-tone="spent"] { stroke:var(--pd-spent); }
[data-ui-system="pulse-desktop"] .pd-ring-inner-value[data-tone="unknown"] { stroke:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-ring[data-dual="true"] .pd-bot-host,
[data-ui-system="pulse-desktop"] .pd-ring[data-dual="true"] .pd-bot,
[data-ui-system="pulse-desktop"] .pd-ring[data-dual="true"] .pd-bot img { width:14px !important; height:14px !important; }
[data-ui-system="pulse-desktop"] .pd-dual-values { display:flex; flex-direction:column; align-items:center; gap:1px; width:58px; }
[data-ui-system="pulse-desktop"] .pd-dual-row { display:inline-flex; align-items:baseline; justify-content:center; gap:2.5px; line-height:12.5px; font-variant-numeric:tabular-nums; white-space:nowrap; }
[data-ui-system="pulse-desktop"] .pd-dual-tag { font-size:8.5px; font-weight:500; color:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-dual-pct { font-size:10px; font-weight:500; color:rgba(255,255,255,0.76); }
[data-ui-system="pulse-desktop"] .pd-dual-row[data-emphasis="true"] .pd-dual-pct { font-size:10.5px; font-weight:600; color:#fff; }
[data-ui-system="pulse-desktop"] .pd-dual-row[data-tone="caution"] .pd-dual-pct { color:var(--pd-amber); }
[data-ui-system="pulse-desktop"] .pd-dual-row[data-tone="critical"] .pd-dual-pct { color:var(--pd-red); }
[data-ui-system="pulse-desktop"] .pd-dual-row[data-tone="spent"] .pd-dual-pct { color:var(--pd-spent); }
[data-ui-system="pulse-desktop"] .pd-quota-groups { display:flex; flex-direction:column; gap:14px; }
[data-ui-system="pulse-desktop"] .pd-quota-group { display:flex; flex-direction:column; gap:8px; }
[data-ui-system="pulse-desktop"] .pd-quota-group-head { display:flex; align-items:center; justify-content:space-between; gap:6px; }
[data-ui-system="pulse-desktop"] .pd-quota-group-name { font-size:11.5px; font-weight:600; color:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-quota-group-active { color:#fff; }
[data-ui-system="pulse-desktop"] .pd-group-pin { border:0; border-radius:999px; padding:2px 7px; font-size:10.5px; font-weight:500; background:rgba(255,255,255,0.06); color:var(--pd-muted); cursor:pointer; }
[data-ui-system="pulse-desktop"] .pd-group-pin-auto { background:rgba(255,255,255,0.11); color:#fff; }
[data-ui-system="pulse-desktop"] .pd-group-pin-active { background:rgba(0,230,140,0.16); color:var(--pd-green); }
[data-ui-system="pulse-desktop"] .pd-summary[data-reordering="true"] { background:rgba(255,255,255,0.12); box-shadow:inset 0 0 0 1px rgba(0,230,140,0.65); border-radius:14px; transform:scale(1.04); transition:transform 140ms ease; }
[data-ui-system="pulse-desktop"] .pd-order-btn { width:20px; height:28px; display:inline-flex; align-items:center; justify-content:center; border:0; background:none; color:var(--pd-muted); font-size:12px; font-weight:600; cursor:pointer; padding:0; }
[data-ui-system="pulse-desktop"] .pd-order-btn:hover:not(:disabled) { color:#fff; }
[data-ui-system="pulse-desktop"] .pd-order-btn:disabled { opacity:0.32; cursor:default; }
[data-ui-system="pulse-desktop"] .pd-speed { display:inline-flex; align-items:baseline; justify-content:center; gap:1px; max-width:56px; font:600 9.5px/13px var(--pd-font); font-variant-numeric:tabular-nums; color:var(--pd-green); white-space:nowrap; }
[data-ui-system="pulse-desktop"] .pd-speed-unit { font-size:7.5px; font-weight:500; opacity:0.84; letter-spacing:-0.01em; }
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
    return "import {sanitizeTelemetry,sanitizeQuotaWindows} from '../web/PublicTelemetry.jsx';\n"+code.replace(
      target,
      "return {...value,remaining:value.quotaState==='ready'?value.remaining:null,quotaWindows:value.quotaState==='ready'?sanitizeQuotaWindows(value.quotaWindows,quotaResetLabel):[],telemetry:sanitizeTelemetry(value.telemetry)};"
    );
  }

  if(norm.endsWith('/desktop/account-state.js')){
    const winMap="quotaWindows:windows.map(window=>({label:window.label,remaining:window.remaining,resetLabel:quotaResetLabel(window.resetsAt)})),";
    const endMarker="authorizationBlocked:state.authorizationBlocked===true,readMode:state.readMode??'auto'};";
    assert.ok(code.includes(winMap)&&code.includes(endMarker),'Pinned account-state changed');
    return "import {sanitizeTelemetry,inferGroup,inferShortTag} from '../web/PublicTelemetry.jsx';\n"+code
      .replace(winMap,"quotaWindows:windows.map(window=>({label:window.label,remaining:window.remaining,group:typeof window.group==='string'&&window.group.trim()?window.group.trim().slice(0,36):inferGroup(window.label),shortTag:typeof window.shortTag==='string'&&window.shortTag.trim()?window.shortTag.trim().slice(0,12):inferShortTag(window.label),resetLabel:window.resetsAt===null&&window.remaining===100?'满额，开始使用后计时':quotaResetLabel(window.resetsAt)})),")
      .replace("resetLabel:quotaResetLabel(windows[0]?.resetsAt),","resetLabel:windows[0]?.resetsAt===null&&windows[0]?.remaining===100?'满额，开始使用后计时':quotaResetLabel(windows[0]?.resetsAt),")
      .replace(endMarker,"authorizationBlocked:state.authorizationBlocked===true,readMode:state.readMode??'auto',telemetry:state.readMode==='off'?null:sanitizeTelemetry(state.telemetry)};");
  }

  if(norm.endsWith('/desktop/application-state.js')){
    const codexPush="applications.push({id:entry.id,name:'Codex',iconMode:entry.iconMode,remaining:state.remaining,tasks:state.tasks,quotaState:state.quotaState,taskState:state.tasksState,resetLabel:quotaResetLabel(state.resetsAt),sourceLabel:'本机实时 · 只读',notice:state.notice});";
    assert.ok(code.includes(codexPush),'Pinned application-state changed');
    return code.replace(
      codexPush,
      "applications.push({id:entry.id,name:'Codex',iconMode:entry.iconMode,remaining:state.remaining,quotaLabel:state.quotaWindows?.[0]?.label??'周剩余额度',quotaWindows:state.quotaWindows??[],tasks:state.tasks,quotaState:state.quotaState,taskState:state.tasksState,resetLabel:quotaResetLabel(state.resetsAt),sourceLabel:'本机实时 · 只读',notice:state.notice,telemetry:state.telemetry??null});"
    );
  }

  if(norm.endsWith('/web/components.css')){
    return code+TELEMETRY_CSS;
  }

  if(norm.endsWith('/web/PulseDock.jsx')){
    let next=code;

    // 1. Dual concentric ring support in PulseQuotaRing
    const ringSig="export function PulseQuotaRing({ remaining, state = 'ready', botState = state, mood = 'idle', motionEnabled = true, celebrating = false, persona = 'calm', shape = 'blob', useLogo = false, brandIcon = openai, brandLabel, colorIndex = 0 }) {";
    const ringBody="  const value = state === 'ready' ? quotaValue(remaining) : null;\n  return <span className=\"pd-ring\" data-tone={quotaTone(value)} aria-hidden=\"true\">\n    <svg className=\"pd-ring-svg\" viewBox=\"-2 -2 40 40\"><circle className=\"pd-ring-track\" cx=\"18\" cy=\"18\" r=\"18\" /><circle className=\"pd-ring-value\" cx=\"18\" cy=\"18\" r=\"18\" pathLength=\"100\" strokeDasharray={`${value ?? 0} 100`} transform=\"rotate(-90 18 18)\" /></svg>";
    assert.ok(next.includes(ringSig)&&next.includes(ringBody),'Pinned PulseQuotaRing changed');
    next=next
      .replace(ringSig,"export function PulseQuotaRing({ remaining, secondaryRemaining = null, state = 'ready', botState = state, mood = 'idle', motionEnabled = true, celebrating = false, persona = 'calm', shape = 'blob', useLogo = false, brandIcon = openai, brandLabel, colorIndex = 0 }) {")
      .replace(ringBody,`  const value = state === 'ready' ? quotaValue(remaining) : null;
  const secondaryValue = state === 'ready' && secondaryRemaining !== null && secondaryRemaining !== undefined ? quotaValue(secondaryRemaining) : null;
  const dual = value !== null && secondaryValue !== null;
  return <span className="pd-ring" data-tone={quotaTone(value)} data-dual={dual ? 'true' : undefined} aria-hidden="true">
    <svg className="pd-ring-svg" viewBox="-2 -2 40 40">
      <circle className="pd-ring-track" cx="18" cy="18" r={dual ? 18.5 : 18} />
      <circle className="pd-ring-value" cx="18" cy="18" r={dual ? 18.5 : 18} pathLength="100" strokeDasharray={\`\${value ?? 0} 100\`} transform="rotate(-90 18 18)" />
      {dual && <><circle className="pd-ring-inner-track" cx="18" cy="18" r="13.8" /><circle className="pd-ring-inner-value" data-tone={quotaTone(secondaryValue)} cx="18" cy="18" r="13.8" pathLength="100" strokeDasharray={\`\${secondaryValue} 100\`} transform="rotate(-90 18 18)" /></>}
    </svg>`);

    // 1.5 Apply persisted user app order before selecting & paginating entries
    const entriesDecl="const entries = applications?.length ? applications : [{id:'codex',name:'Codex',remaining,tasks,quotaState,taskState,resetLabel,sourceLabel,notice,iconMode:useLogo?'brand':'robot',persona,shape}];";
    assert.ok(next.includes(entriesDecl),'Pinned entries declaration changed');
    next=next.replace(
      entriesDecl,
      `const [appOrder,setAppOrder]=useState(loadAppOrder);
  const rawEntries = applications?.length ? applications : [{id:'codex',name:'Codex',remaining,tasks,quotaState,taskState,resetLabel,sourceLabel,notice,iconMode:useLogo?'brand':'robot',persona,shape}];
  const entries = applyAppOrder(rawEntries, appOrder);
  const moveEntry = (id, targetIdx) => {
    setAppOrder(prev => {
      const nextOrder = reorderAppOrder(prev, entries, id, targetIdx);
      if (nextOrder !== prev) saveAppOrder(nextOrder);
      return nextOrder;
    });
  };`
    );

    // 2. Task row inline tok/s badge
    const taskMeta="<span className=\"pd-task-meta\">{task.state === 'unavailable' ? taskLabels.unavailable : task.detail || taskLabels[task.state]}</span>";
    assert.ok(next.includes(taskMeta),'Pinned task meta slot changed');
    next=next.replace(
      taskMeta,
      "<span className=\"pd-task-meta\">{task.state === 'unavailable' ? taskLabels.unavailable : task.detail || taskLabels[task.state]}{typeof task.tokPerSecond==='number'&&Number.isFinite(task.tokPerSecond)&&<span className=\"pd-task-speed\">{task.tokPerSecond.toFixed(1)} tok/s</span>}</span>"
    );

    // 3. Pinned model-group state + dynamic slot heights (58 / 70 / 72 / 84)
    const railCalc="const railHeight=(attached?150:102)+(Math.min(entries.length,3)-1)*76+(pageCount>1?32:0);\n  const panelOffset=(selectedIndex%3)*76;";
    assert.ok(next.includes(railCalc),'Pinned railHeight calc changed');
    next=next.replace(
      railCalc,
      `const [pinnedGroups,setPinnedGroups]=useState(loadPinnedGroups);
  const togglePinnedGroup=(appId,group)=>{
    setPinnedGroups(prev=>{
      const nextMap={...prev};
      if(nextMap[appId]===group)delete nextMap[appId];
      else nextMap[appId]=group;
      savePinnedGroups(nextMap);
      return nextMap;
    });
  };
  const selectedDisplay=resolveRailQuota(selected,pinnedGroups[selected.id]);
  const endPad=attached?46:22;
  const slotTops=[]; const slotHeights=[]; let slotCursor=endPad;
  for(let i=0;i<visibleEntries.length;i++){
    slotTops.push(slotCursor);
    const hasSpd=Boolean(visibleEntries[i].telemetry&&Number.isFinite(visibleEntries[i].telemetry.tokensPerSecond));
    const disp=resolveRailQuota(visibleEntries[i],pinnedGroups[visibleEntries[i].id]);
    const slotH=disp.isDual?(hasSpd?84:70):(hasSpd?72:58);
    slotHeights.push(slotH);
    slotCursor+=slotH+(i+1<visibleEntries.length?18:0);
  }
  const lastHasSpeed=visibleEntries.length>0&&Boolean(visibleEntries[visibleEntries.length-1].telemetry&&Number.isFinite(visibleEntries[visibleEntries.length-1].telemetry.tokensPerSecond));
  const bottomExtra=!attached&&pageCount===1&&lastHasSpeed?4:0;
  const railHeight=Math.max(102,slotCursor+endPad+bottomExtra+(pageCount>1?32:0));
  const panelOffset=Math.max(0,(slotTops[selectedIndex%3]??endPad)-endPad);`
    );

    // 3.5 Wire 0.35s long-press reorder hook cleanly alongside useDockDrag
    const dragInit="const drag=useDockDrag(rootRef,onDragStart?event=>{\n    setAttached(false);\n    if(mode==='docked')onModeChange?.('compact');\n    return onDragStart(event);\n  }:undefined);";
    assert.ok(next.includes(dragInit),'Pinned dragInit changed');
    next=next.replace(
      dragInit,
      `const reorder=useRailReorder({
    rootRef,
    enabled:mode!=='docked'&&visibleEntries.length>1,
    visibleEntries,
    page,
    slotTops,
    slotHeights,
    onReorder:(id,targetIdx)=>moveEntry(id,targetIdx),
    onEnterReorder:(id)=>{setSelectedId(id);if(mode==='expanded'&&!pinned)onModeChange?.('compact');}
  });
  const drag=useDockDrag(rootRef,onDragStart?event=>{
    if(reorder.isActive())return false;
    setAttached(false);
    if(mode==='docked')onModeChange?.('compact');
    return onDragStart(event);
  }:undefined);`
    );
    const dockDiv="<div ref={rootRef} {...drag.handlers} className=\"pd-dock\"";
    assert.ok(next.includes(dockDiv),'Pinned dockDiv changed');
    next=next.replace(
      dockDiv,
      "<div ref={rootRef} {...drag.handlers} onPointerDownCapture={e=>{reorder.handlers.onPointerDownCapture(e);drag.handlers.onPointerDownCapture(e);}} onPointerMoveCapture={e=>{reorder.handlers.onPointerMoveCapture(e);if(!reorder.isActive())drag.handlers.onPointerMoveCapture(e);}} onPointerUpCapture={e=>{reorder.handlers.onPointerUpCapture(e);drag.handlers.onPointerUpCapture(e);}} onPointerCancelCapture={e=>{reorder.handlers.onPointerCancelCapture(e);drag.handlers.onPointerCancelCapture(e);}} onClickCapture={e=>{reorder.handlers.onClickCapture(e);drag.handlers.onClickCapture(e);}} className=\"pd-dock\""
    );

    // 4. Outer rail dual concentric ring + 5h/周 two-line labels + compact tok/s (>=100 integer) + reorder highlight
    const summaryStart="return <button key={entry.id} type=\"button\" className=\"pd-summary\" data-application={entry.id} data-tone={quotaTone(entryValue)} style={{top:(attached?46:22)+index*76}}";
    const ringUsage="<PulseQuotaRing remaining={entryValue} state={entry.quotaState}";
    const valueSpan="<span className=\"pd-value\">{entryValue===null?'—':`${entryValue}%`}</span>";
    assert.ok(next.includes(summaryStart)&&next.includes(ringUsage)&&next.includes(valueSpan),'Pinned summary slot changed');
    next=next
      .replace(summaryStart,`const hasSpd=Boolean(entry.telemetry&&Number.isFinite(entry.telemetry.tokensPerSecond));
          const disp=resolveRailQuota(entry,pinnedGroups[entry.id]);
          const outerVal=disp.outer?quotaValue(disp.outer.remaining):entryValue;
          const innerVal=disp.inner?quotaValue(disp.inner.remaining):null;
          return <button key={entry.id} type="button" className="pd-summary" data-application={entry.id} data-tone={quotaTone(outerVal)} data-dual={disp.isDual?'true':undefined} data-has-speed={hasSpd?'true':undefined} data-reordering={reorder.reorderingId===entry.id?'true':undefined} style={{top:slotTops[index]??((attached?46:22)+index*76)}}`)
      .replace(ringUsage,"<PulseQuotaRing remaining={outerVal} secondaryRemaining={innerVal} state={entry.quotaState}")
      .replace(valueSpan,"{disp.isDual?<DualQuotaValue outer={disp.outer} inner={disp.inner}/>:<span className=\"pd-value\">{outerVal===null?'—':`${outerVal}%`}</span>}{hasSpd&&<span className=\"pd-speed\"><span>{entry.telemetry.tokensPerSecond>=100?entry.telemetry.tokensPerSecond.toFixed(0):entry.telemetry.tokensPerSecond.toFixed(1)}</span><span className=\"pd-speed-unit\">tok/s</span></span>}");

    // 4.5 Bubble header ↑ / ↓ fallback reorder buttons
    const actionsSlot='<div className="pd-actions"><button type="button" data-pd-primary';
    assert.ok(next.includes(actionsSlot),'Pinned actionsSlot changed');
    next=next.replace(
      actionsSlot,
      '<div className="pd-actions">{entries.length>1&&<><button type="button" className="pd-order-btn" aria-label="上移一位" title="上移一位（也可长按外轨图标 0.35 秒上下拖动排序）" disabled={selectedIndex<=0} onClick={()=>moveEntry(selected.id,selectedIndex-1)}>↑</button><button type="button" className="pd-order-btn" aria-label="下移一位" title="下移一位（也可长按外轨图标 0.35 秒上下拖动排序）" disabled={selectedIndex>=entries.length-1} onClick={()=>moveEntry(selected.id,selectedIndex+1)}>↓</button></>}<button type="button" data-pd-primary'
    );

    // 5. Replace quota cards in bubble with grouped/multi-window PublicQuotaCards
    const quotaCardStart='<div className="pd-quota-card" data-tone={quotaTone(value)}>';
    const quotaCardEnd='{selected.quotaWindows?.slice(1).map((window,index)=><div className="pd-quota-card pd-quota-extra" key={`${window.label}-${index}`} data-tone={quotaTone(window.remaining)}><div><span>{window.label}</span><strong>{quotaValue(window.remaining)}%</strong></div><div className="pd-quota-track"><span style={{width:`${window.remaining}%`}}/></div><p>{window.resetLabel}</p></div>)}';
    const qStart=next.indexOf(quotaCardStart);
    const qEnd=next.indexOf(quotaCardEnd,qStart);
    assert.ok(qStart>=0&&qEnd>qStart,'Pinned quota cards slot changed');
    next=next.slice(0,qStart)+
      '<PublicQuotaCards selected={selected} quotaLabel={quotaLabel} quotaState={quotaState} value={value} resetLabel={resetLabel} quotaMessage={quotaMessage} onRetry={onRetry} display={selectedDisplay} onTogglePinGroup={group=>togglePinnedGroup(selected.id,group)}/>'+
      next.slice(qEnd+quotaCardEnd.length);

    // 6. Replace private account slot with PublicTelemetrySection + PublicAccountControls
    const start=next.indexOf('{(selected.canRead||selected.canAuthorize)&&onApplicationAccountAction&&<div className="pd-account"');
    const end=next.indexOf("{taskState !== 'ready' &&",start);
    assert.ok(start>=0&&end>start,'Pinned account slot changed');
    return "import {PublicAccountControls} from './PublicAccountControls.jsx';\nimport {PublicTelemetrySection,PublicQuotaCards,DualQuotaValue,resolveRailQuota,loadPinnedGroups,savePinnedGroups,loadAppOrder,saveAppOrder,applyAppOrder,reorderAppOrder,useRailReorder} from './PublicTelemetry.jsx';\n"+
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
// 用双端统一的蓝底主调 Antigravity SVG 替换旧滤镜版，随后纳入 PUBLIC-BRAND.json 哈希清单。
await writeFile(resolve(out,'assets/antigravity.svg'),ANTIGRAVITY_SVG,'utf8');
const agySvg=await readFile(resolve(out,'assets/antigravity.svg'),'utf8');
assert.ok(agySvg.includes('#2F80FF')&&agySvg.includes('#EA4335')&&!agySvg.includes('<filter'),'Antigravity 图标必须为蓝底主调纯径向渐变');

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

// SSR 使用真正发布的组件及固定快照，不打开窗口。测试品牌图标、同意门禁、双同心环与 tok/s 外轨/气泡遥测。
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

  // 验证外轨双同心环（Antigravity 多模型组自动瓶颈 + Codex Plus 双窗口）与完整 tok/s 单位，以及单窗口 Pro/Grok 保持单环
  const agyTel={tokensPerSecond:165.9,averageTokensPerSecond:147.4,peakTokensPerSecond:293.6,lastOutputTokens:2064,lastStepDuration:12.4,recentSpeeds:[114.5,156.0,165.9],contextUsedTokens:270843,contextWindowTokens:512000,cachedInputTokens:224269,totalInputTokens:228526};
  const codexTel={tokensPerSecond:66.2,averageTokensPerSecond:60.1,peakTokensPerSecond:78.4,lastOutputTokens:1240,lastStepDuration:18.7,recentSpeeds:[58.1,66.2],contextUsedTokens:64600,contextWindowTokens:258400,cachedInputTokens:61200,totalInputTokens:64600};
  const multiMarkup=renderToStaticMarkup(createElement(PulseDesktopDock,{mode:'expanded',applications:[
    {id:'antigravity',name:'Antigravity',brandIcon:'/antigravity.svg',iconMode:'brand',remaining:78,quotaState:'ready',taskState:'unsupported',tasks:[],telemetry:agyTel,
      quotaWindows:[
        {label:'Gemini · 5 小时剩余',remaining:78,group:'Gemini',shortTag:'5h',resetLabel:'2 小时后重置'},
        {label:'Gemini · 周剩余',remaining:89,group:'Gemini',shortTag:'周',resetLabel:'3 天后重置'},
        {label:'Claude and GPT · 5 小时剩余',remaining:100,group:'Claude and GPT',shortTag:'5h',resetLabel:'满额，开始使用后计时'},
        {label:'Claude and GPT · 周剩余',remaining:100,group:'Claude and GPT',shortTag:'周',resetLabel:'满额，开始使用后计时'}
      ]},
    {id:'codex',name:'Codex',brandIcon:'/openai.svg',iconMode:'brand',remaining:46,quotaState:'ready',taskState:'ready',tasks:[],telemetry:codexTel,
      quotaWindows:[
        {label:'5 小时剩余额度',remaining:64,shortTag:'5h',resetLabel:'3 小时后重置'},
        {label:'周剩余额度',remaining:46,shortTag:'周',resetLabel:'4 天后重置'}
      ]},
    {id:'grok-bot',name:'Grok Bot',brandIcon:'/grok.svg',iconMode:'brand',remaining:91,quotaState:'ready',taskState:'unsupported',tasks:[],telemetry:null}
  ]}));
  assert.ok(multiMarkup.includes('<span>166</span><span class="pd-speed-unit">tok/s</span>')&&multiMarkup.includes('<span>66.2</span><span class="pd-speed-unit">tok/s</span>'),'外轨应 >=100 自动取整为 166 tok/s，并保留 <100 一位小数 66.2 tok/s');
  assert.ok(multiMarkup.includes('aria-label="上移一位"')&&multiMarkup.includes('aria-label="下移一位"'),'多应用展开气泡应包含上下移排序按钮');
  assert.ok(multiMarkup.includes('data-dual="true"')&&multiMarkup.includes('pd-ring-inner-value'),'双周期应用应渲染双同心环');
  assert.ok(multiMarkup.includes('<span class="pd-dual-tag">5h</span><span class="pd-dual-pct">78%</span>')&&multiMarkup.includes('<span class="pd-dual-tag">周</span><span class="pd-dual-pct">89%</span>'),'Antigravity 外轨应同时显示 5h 78% 与 周 89%');
  assert.ok(multiMarkup.includes('外轨自动')&&multiMarkup.includes('固定到外轨'),'多模型组气泡应展示自动/固定切换入口');
  assert.ok(multiMarkup.includes('165.9 tok/s')&&multiMarkup.includes('上下文 53%'),'展开气泡应展示速率与上下文占比');

  const proMarkup=renderToStaticMarkup(createElement(PulseDesktopDock,{mode:'expanded',applications:[
    {id:'codex',name:'Codex',brandIcon:'/openai.svg',iconMode:'brand',remaining:47,quotaState:'ready',taskState:'ready',tasks:[],telemetry:codexTel,
      quotaWindows:[{label:'周剩余额度',remaining:47,shortTag:'周',resetLabel:'4 天后重置'}]}
  ]}));
  assert.doesNotMatch(proMarkup,/pd-dual-values|pd-ring-inner-value/,'单窗口 Codex Pro 应保持单环展示');

  const grokMarkup=renderToStaticMarkup(createElement(PulseDesktopDock,{mode:'expanded',applications:[
    {id:'grok-bot',name:'Grok Bot',brandIcon:'/grok.svg',iconMode:'brand',remaining:91,quotaState:'ready',taskState:'unsupported',tasks:[],telemetry:null}
  ]}));
  assert.doesNotMatch(grokMarkup,/pd-speed|pd-telemetry|pd-dual-values/,'无速率单窗口的 Grok Bot 不得伪造速率或双环');

  console.log('已验证公开 renderer：蓝底 Antigravity SVG、双同心环与多模型组切换、完整 tok/s 外轨与详情遥测通过。');
} finally {await server.close();}
