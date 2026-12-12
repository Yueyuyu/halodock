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
[data-ui-system="pulse-desktop"] .pd-ring-inner-track { fill:none; stroke:var(--pd-inner-track, rgba(255,255,255,0.14)); stroke-width:2.2px; }
[data-ui-system="pulse-desktop"] .pd-ring-inner-value { fill:none; stroke:var(--pd-green); stroke-width:2.2px; stroke-linecap:round; }
[data-ui-system="pulse-desktop"] .pd-ring-inner-value[data-tone="caution"] { stroke:var(--pd-amber); }
[data-ui-system="pulse-desktop"] .pd-ring-inner-value[data-tone="critical"] { stroke:var(--pd-red); }
[data-ui-system="pulse-desktop"] .pd-ring-inner-value[data-tone="spent"] { stroke:var(--pd-spent); }
[data-ui-system="pulse-desktop"] .pd-ring-inner-value[data-tone="unknown"] { stroke:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-ring[data-dual="true"] .pd-bot { width:22px !important; height:22px !important; }
[data-ui-system="pulse-desktop"] .pd-ring[data-dual="true"] .pd-bot img { width:14px !important; height:14px !important; }
/* 方案 A 亮/暗/自定义底色：单色标自适应反转、彩色标撞色自动圆托、边框与轨道全量跟随变量 */
[data-ui-system="pulse-desktop"] .pd-dock[data-surface-custom="true"] .pd-rail,
[data-ui-system="pulse-desktop"] .pd-dock[data-surface-custom="true"] .pd-panel { box-shadow:inset 0 0 0 1px var(--pd-outline, rgba(255,255,255,0.12)); }
[data-ui-system="pulse-desktop"] .pd-summary[data-brand-backed="true"] .pd-bot { border-radius:999px; background:var(--pd-backing-fill, rgba(255,255,255,0.92)); box-shadow:inset 0 0 0 1px var(--pd-backing-stroke, rgba(255,255,255,0.2)); padding:2px; box-sizing:border-box; }
/* Claude 暖陶土标志色随底色自动加深/保持可读 */
[data-ui-system="pulse-desktop"] [data-application="claude"] { --pd-brand-filter:brightness(0) saturate(100%) invert(58%) sepia(39%) saturate(724%) hue-rotate(326deg) brightness(95%) contrast(88%); }
[data-ui-system="pulse-desktop"] .pd-dock[data-surface-light="true"] [data-application="claude"] { --pd-brand-filter:brightness(0) saturate(100%) invert(42%) sepia(56%) saturate(1120%) hue-rotate(338deg) brightness(90%) contrast(94%); }
[data-ui-system="pulse-desktop"] [data-application="antigravity"] { --pd-brand-filter:none; }
/* 活体品牌图腾（方案 1）：覆盖全部 9 应用 6 态 + A 原生轻跃与外环 2 点钟暖黄呼吸点 #FFC226 */
[data-ui-system="pulse-desktop"] .pd-living-mark { position:relative; overflow:visible; }
[data-ui-system="pulse-desktop"] .pd-living-glyph { display:inline-grid; place-items:center; width:100%; height:100%; transform-origin:center; will-change:transform,opacity; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-living-mood="offline"] .pd-living-glyph { opacity:0.55; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-living-mood="spent"] .pd-living-glyph { opacity:0.54; transform:translateY(10%) rotate(-7deg) scale(1.04,0.91); }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="spent"] .pd-living-glyph { animation:pd-spent-breathe 4.8s ease-in-out infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="idle"] .pd-living-glyph { animation:pd-idle-breathe 3s ease-in-out infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="idle"][data-app="codex"] .pd-living-glyph,
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="idle"][data-app="claude"] .pd-living-glyph { animation:pd-spin var(--pd-spin-dur,36s) linear infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="idle"][data-app="antigravity"] .pd-living-glyph { animation:pd-ag-idle var(--pd-float-dur,3.1s) ease-in-out infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="working"][data-app="codex"] .pd-living-glyph,
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="working"][data-app="claude"] .pd-living-glyph { animation:pd-spin var(--pd-spin-dur,3.2s) linear infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="working"][data-app="antigravity"] .pd-living-glyph { animation:pd-ag-work var(--pd-float-dur,1.1s) ease-in-out infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="working"][data-app="grok-bot"] .pd-living-glyph { animation:pd-grok-work 1.9s ease-in-out infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="working"][data-app="cursor"] .pd-living-glyph { animation:pd-cursor-work 1.7s ease-in-out infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="working"][data-app="kimi"] .pd-living-glyph,
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="working"][data-app="zcode"] .pd-living-glyph,
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="working"][data-app="doubao-work"] .pd-living-glyph,
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="working"][data-app="workbuddy"] .pd-living-glyph { animation:pd-pulse-work 1.5s ease-in-out infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="thinking"] .pd-living-glyph { animation:pd-thinking-tilt 3.2s ease-in-out infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="attention"] .pd-living-glyph { animation:pd-attention-dock 1.85s ease-in-out  1 forwards; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="celebrating"] .pd-living-glyph { animation:pd-celebrate-hop 0.62s ease-in-out  1 forwards; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="celebrating"][data-app="codex"] .pd-living-glyph,
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"][data-living-mood="celebrating"][data-app="claude"] .pd-living-glyph { animation:pd-celebrate-spin 1.1s linear  1 forwards; }
[data-ui-system="pulse-desktop"] .pd-living-bloom { position:absolute; inset:-2px; border-radius:50%; background:radial-gradient(circle,rgba(255,255,255,0.28) 0%,rgba(255,255,255,0) 70%); pointer-events:none; animation:pd-bloom-pulse 1.85s ease-in-out  1 forwards; }
[data-ui-system="pulse-desktop"] .pd-living-thrust { position:absolute; left:50%; bottom:-2px; width:14px; height:10px; transform:translateX(-50%); border-radius:50%; background:radial-gradient(circle,rgba(74,155,255,0.42) 0%,rgba(74,155,255,0) 72%); pointer-events:none; animation:pd-thrust-glow 0.85s ease-in-out infinite; }
[data-ui-system="pulse-desktop"] .pd-living-comet { position:absolute; inset:0; transform:rotate(-35deg); pointer-events:none; }
[data-ui-system="pulse-desktop"] .pd-living-comet > i { position:absolute; left:50%; top:50%; width:2.8px; height:2.8px; margin:-1.4px 0 0 -1.4px; border-radius:50%; background:var(--pd-green); box-shadow:0 0 4px rgba(0,230,140,0.85); animation:pd-comet-orbit var(--pd-comet-dur,2.1s) linear infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-living-mood="idle"] .pd-living-comet > i { background:#fff; opacity:0.48; box-shadow:none; }
[data-ui-system="pulse-desktop"] .pd-living-dots { position:absolute; right:-1px; top:-1px; display:flex; gap:1.5px; pointer-events:none; }
[data-ui-system="pulse-desktop"] .pd-living-dots > i { width:2.2px; height:2.2px; border-radius:50%; background:#fff; opacity:0.72; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"] .pd-living-dots > i { animation:pd-dot-wave 1.4s ease-in-out infinite; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"] .pd-living-dots > i:nth-child(2) { animation-delay:0.22s; }
[data-ui-system="pulse-desktop"] .pd-living-mark[data-motion="true"] .pd-living-dots > i:nth-child(3) { animation-delay:0.44s; }
[data-ui-system="pulse-desktop"] .pd-living-sparks { position:absolute; inset:0; pointer-events:none; }
[data-ui-system="pulse-desktop"] .pd-living-sparks > i { position:absolute; left:50%; top:50%; width:2.2px; height:2.2px; margin:-1.1px 0 0 -1.1px; border-radius:50%; background:var(--pd-green); opacity:0; }
[data-ui-system="pulse-desktop"] .pd-sparks-warm > i { background:#FFB870; }
[data-ui-system="pulse-desktop"] .pd-sparks-rise > i { background:#4A9BFF; animation:pd-spark-rise var(--pd-spark-dur,0.95s) ease-out infinite; }
[data-ui-system="pulse-desktop"] .pd-sparks-rise > i:nth-child(1) { margin-left:-4.5px; animation-delay:0s; }
[data-ui-system="pulse-desktop"] .pd-sparks-rise > i:nth-child(2) { background:var(--pd-green); animation-delay:0.32s; }
[data-ui-system="pulse-desktop"] .pd-sparks-rise > i:nth-child(3) { margin-left:2.5px; animation-delay:0.64s; }
[data-ui-system="pulse-desktop"] .pd-sparks-radial > i,
[data-ui-system="pulse-desktop"] .pd-sparks-warm > i { animation:pd-spark-out var(--pd-spark-dur,0.95s) ease-out infinite; }
[data-ui-system="pulse-desktop"] .pd-sparks-radial > i:nth-child(1), [data-ui-system="pulse-desktop"] .pd-sparks-warm > i:nth-child(1) { --pd-dx:7px; --pd-dy:-6px; animation-delay:0s; }
[data-ui-system="pulse-desktop"] .pd-sparks-radial > i:nth-child(2), [data-ui-system="pulse-desktop"] .pd-sparks-warm > i:nth-child(2) { --pd-dx:-7px; --pd-dy:-4px; animation-delay:0.32s; }
[data-ui-system="pulse-desktop"] .pd-sparks-radial > i:nth-child(3), [data-ui-system="pulse-desktop"] .pd-sparks-warm > i:nth-child(3) { --pd-dx:1px; --pd-dy:8px; animation-delay:0.64s; }
[data-ui-system="pulse-desktop"] .pd-living-stars { position:absolute; inset:0; pointer-events:none; }
[data-ui-system="pulse-desktop"] .pd-living-stars > i { position:absolute; left:50%; top:50%; width:2.8px; height:2.8px; margin:-1.4px 0 0 -1.4px; border-radius:1px; transform:rotate(45deg); animation:pd-star-burst 0.88s ease-out  1 forwards; }
[data-ui-system="pulse-desktop"] .pd-living-stars > i:nth-child(1) { background:var(--pd-green); --pd-dx:0px; --pd-dy:-10px; animation-delay:0s; }
[data-ui-system="pulse-desktop"] .pd-living-stars > i:nth-child(2) { background:#FFE45E; --pd-dx:9px; --pd-dy:-5px; animation-delay:0.12s; }
[data-ui-system="pulse-desktop"] .pd-living-stars > i:nth-child(3) { background:#5AA8FF; --pd-dx:9px; --pd-dy:5px; animation-delay:0.24s; }
[data-ui-system="pulse-desktop"] .pd-living-stars > i:nth-child(4) { background:#fff; --pd-dx:0px; --pd-dy:10px; animation-delay:0.36s; }
[data-ui-system="pulse-desktop"] .pd-living-stars > i:nth-child(5) { background:var(--pd-green); --pd-dx:-9px; --pd-dy:5px; animation-delay:0.48s; }
[data-ui-system="pulse-desktop"] .pd-living-stars > i:nth-child(6) { background:#FFE45E; --pd-dx:-9px; --pd-dy:-5px; animation-delay:0.6s; }
[data-ui-system="pulse-desktop"] .pd-attention-dot { position:absolute; left:30.9px; top:5.1px; width:6px; height:6px; border-radius:50%; background:var(--pd-amber); transform:translate(-50%,-50%); box-shadow:0 0 0 1.5px #000,0 0 6px 1px rgba(255,194,38,0.48); pointer-events:none; z-index:2; }
[data-ui-system="pulse-desktop"] .pd-attention-dot[data-motion="true"] { animation:pd-attn-dot-breathe 2.0s ease-in-out  1 forwards; }
@keyframes pd-spin { from { transform:rotate(0deg); } to { transform:rotate(360deg); } }
@keyframes pd-idle-breathe { 0%,100% { transform:scale(1,1); } 50% { transform:scale(1.03,0.97); } }
@keyframes pd-ag-idle { 0%,100% { transform:translateY(0.7px); } 50% { transform:translateY(-0.7px); } }
@keyframes pd-ag-work { 0%,100% { transform:translate(-0.7px,0.5px) rotate(-4deg); } 50% { transform:translate(0.7px,-1.3px) rotate(4deg); } }
@keyframes pd-grok-work { 0%,100% { transform:rotate(-5deg) scale(1); } 50% { transform:rotate(5deg) scale(1.04); } }
@keyframes pd-cursor-work { 0%,100% { transform:translateY(0.4px) rotate(-6deg); } 50% { transform:translateY(-0.8px) rotate(6deg); } }
@keyframes pd-pulse-work { 0%,100% { transform:translateY(0) scale(1.04,0.96); } 50% { transform:translateY(-1px) scale(0.96,1.05); } }
@keyframes pd-thinking-tilt { 0%,100% { transform:translate(-0.4px,0.5px) rotate(-11deg); } 50% { transform:translate(0.5px,-0.6px) rotate(-6deg); } }
@keyframes pd-spent-breathe { 0%,100% { transform:translateY(10%) rotate(-7deg) scale(1.04,0.91); } 50% { transform:translateY(12%) rotate(-7deg) scale(1.05,0.9); } }
@keyframes pd-attention-dock {
  0%,50%,100% { transform:translateY(0) scale(1,1); }
  5% { transform:translateY(6%) scale(1.07,0.93); }
  22% { transform:translateY(-22%) scale(0.94,1.08); }
  36% { transform:translateY(1%) scale(1.03,0.97); }
  43% { transform:translateY(-6%) scale(0.98,1.02); }
}
@keyframes pd-bloom-pulse { 0%,50%,100% { opacity:0; transform:scale(0.85); } 22% { opacity:1; transform:scale(1.1); } 38% { opacity:0.45; transform:scale(1); } }
@keyframes pd-thrust-glow { 0%,100% { opacity:0.45; transform:translateX(-50%) scale(0.9); } 50% { opacity:0.95; transform:translateX(-50%) scale(1.12); } }
@keyframes pd-celebrate-hop { 0%,100% { transform:translateY(0) rotate(-7deg) scale(1.05,0.95); } 50% { transform:translateY(-16%) rotate(8deg) scale(0.94,1.09); } }
@keyframes pd-celebrate-spin { 0% { transform:translateY(0) rotate(0deg) scale(1); } 50% { transform:translateY(-12%) rotate(180deg) scale(1.06); } 100% { transform:translateY(0) rotate(360deg) scale(1); } }
@keyframes pd-comet-orbit {
  0% { transform:translate(7.5px,0px); }
  25% { transform:translate(0px,5.2px); }
  50% { transform:translate(-7.5px,0px); }
  75% { transform:translate(0px,-5.2px); }
  100% { transform:translate(7.5px,0px); }
}
@keyframes pd-dot-wave { 0%,100% { opacity:0.25; transform:translateY(0); } 50% { opacity:1; transform:translateY(-1px); } }
@keyframes pd-spark-rise { 0% { opacity:0; transform:translateY(5px) scale(0.7); } 30% { opacity:0.9; } 100% { opacity:0; transform:translateY(-8px) scale(0.5); } }
@keyframes pd-spark-out { 0% { opacity:0; transform:translate(0,0) scale(0.7); } 30% { opacity:0.88; } 100% { opacity:0; transform:translate(var(--pd-dx,6px),var(--pd-dy,-6px)) scale(0.5); } }
@keyframes pd-star-burst { 0% { opacity:0.95; transform:translate(0,0) rotate(45deg) scale(0.7); } 100% { opacity:0; transform:translate(var(--pd-dx,8px),var(--pd-dy,-8px)) rotate(135deg) scale(0.45); } }
@keyframes pd-attn-dot-breathe { 0%,100% { transform:translate(-50%,-50%) scale(0.95); box-shadow:0 0 0 1.5px #000,0 0 5px 0.5px rgba(255,194,38,0.35); } 50% { transform:translate(-50%,-50%) scale(1.1); box-shadow:0 0 0 1.5px #000,0 0 8px 2px rgba(255,194,38,0.65); } }
@media (prefers-reduced-motion:reduce) {
  [data-ui-system="pulse-desktop"] .pd-living-mark *,
  [data-ui-system="pulse-desktop"] .pd-attention-dot { animation:none !important; }
  [data-ui-system="pulse-desktop"] .pd-living-bloom,
  [data-ui-system="pulse-desktop"] .pd-living-thrust,
  [data-ui-system="pulse-desktop"] .pd-living-sparks,
  [data-ui-system="pulse-desktop"] .pd-living-stars,
  [data-ui-system="pulse-desktop"] .pd-living-comet { display:none !important; }
}
[data-ui-system="pulse-desktop"] .pd-dual-values { display:flex; flex-direction:column; align-items:center; gap:1px; width:58px; }
[data-ui-system="pulse-desktop"] .pd-dual-row { display:inline-flex; align-items:baseline; justify-content:center; gap:2.5px; line-height:12.5px; font-variant-numeric:tabular-nums; white-space:nowrap; }
[data-ui-system="pulse-desktop"] .pd-dual-tag { font-size:8.5px; font-weight:500; color:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-dual-pct { font-size:10px; font-weight:500; color:var(--pd-ink, #fff); opacity:0.78; }
[data-ui-system="pulse-desktop"] .pd-dual-row[data-emphasis="true"] .pd-dual-pct { font-size:10.5px; font-weight:600; color:var(--pd-ink, #fff); opacity:1; }
[data-ui-system="pulse-desktop"] .pd-dual-row[data-tone="caution"] .pd-dual-pct { color:var(--pd-amber); opacity:1; }
[data-ui-system="pulse-desktop"] .pd-dual-row[data-tone="critical"] .pd-dual-pct { color:var(--pd-red); opacity:1; }
[data-ui-system="pulse-desktop"] .pd-dual-row[data-tone="spent"] .pd-dual-pct { color:var(--pd-spent); opacity:1; }
[data-ui-system="pulse-desktop"] .pd-quota-groups { display:flex; flex-direction:column; gap:14px; }
[data-ui-system="pulse-desktop"] .pd-quota-group { display:flex; flex-direction:column; gap:8px; }
[data-ui-system="pulse-desktop"] .pd-quota-group-head { display:flex; align-items:center; justify-content:space-between; gap:6px; }
[data-ui-system="pulse-desktop"] .pd-quota-group-name { font-size:11.5px; font-weight:600; color:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-quota-group-active { color:var(--pd-ink, #fff); }
[data-ui-system="pulse-desktop"] .pd-group-pin { border:0; border-radius:999px; padding:2px 7px; font-size:10.5px; font-weight:500; background:var(--pd-subtle-fill, rgba(255,255,255,0.06)); color:var(--pd-muted); cursor:pointer; }
[data-ui-system="pulse-desktop"] .pd-group-pin-auto { background:var(--pd-subtle-stroke, rgba(255,255,255,0.11)); color:var(--pd-ink, #fff); }
[data-ui-system="pulse-desktop"] .pd-group-pin-active { background:color-mix(in srgb, var(--pd-green) 16%, transparent); color:var(--pd-green); }
[data-ui-system="pulse-desktop"] .pd-summary[data-reordering="true"] { background:var(--pd-subtle-fill, rgba(255,255,255,0.12)); box-shadow:inset 0 0 0 1px var(--pd-green); border-radius:14px; transform:scale(1.04); transition:transform 140ms ease; }
[data-ui-system="pulse-desktop"] .pd-reorder-top-cue { position:absolute; left:50%; top:4px; transform:translateX(-50%); font-size:10px; font-weight:700; line-height:12px; color:var(--pd-muted); pointer-events:none; transition:color 120ms ease,transform 120ms ease; z-index:3; }
[data-ui-system="pulse-desktop"] .pd-dock[data-attached="true"] .pd-reorder-top-cue { top:26px; }
[data-ui-system="pulse-desktop"] .pd-reorder-top-cue[data-active="true"] { color:var(--pd-green); transform:translateX(-50%) scale(1.18); }
[data-ui-system="pulse-desktop"] .pd-pages[data-reorder-edge="-1"] > button:first-child,
[data-ui-system="pulse-desktop"] .pd-pages[data-reorder-edge="-1"] > span { color:var(--pd-green); font-weight:700; }
[data-ui-system="pulse-desktop"] .pd-pages[data-reorder-edge="1"] { background:rgba(0,230,140,0.18); box-shadow:inset 0 0 0 1px rgba(0,230,140,0.65); border-radius:999px; }
[data-ui-system="pulse-desktop"] .pd-pages[data-reorder-edge="1"] > button:last-child,
[data-ui-system="pulse-desktop"] .pd-pages[data-reorder-edge="1"] > span { color:var(--pd-green); font-weight:700; }
[data-ui-system="pulse-desktop"] .pd-per-page-stepper { display:inline-flex; align-items:center; border-radius:6px; background:var(--pd-subtle-fill, rgba(255,255,255,0.08)); box-shadow:inset 0 0 0 1px var(--pd-subtle-stroke, rgba(255,255,255,0.12)); overflow:hidden; }
[data-ui-system="pulse-desktop"] .pd-stepper-btn { width:22px; height:20px; border:0; background:none; color:var(--pd-ink, #fff); font:600 12px/20px var(--pd-font); cursor:pointer; padding:0; display:inline-flex; align-items:center; justify-content:center; }
[data-ui-system="pulse-desktop"] .pd-stepper-btn:hover:not(:disabled) { background:var(--pd-subtle-stroke, rgba(255,255,255,0.10)); }
[data-ui-system="pulse-desktop"] .pd-stepper-btn:disabled { opacity:0.32; cursor:default; }
[data-ui-system="pulse-desktop"] .pd-stepper-val { min-width:20px; text-align:center; font:600 11.5px/20px var(--pd-font); font-variant-numeric:tabular-nums; color:var(--pd-ink, #fff); }
[data-ui-system="pulse-desktop"] .pd-order-btn { width:20px; height:28px; display:inline-flex; align-items:center; justify-content:center; border:0; background:none; color:var(--pd-muted); font-size:12px; font-weight:600; cursor:pointer; padding:0; }
[data-ui-system="pulse-desktop"] .pd-order-btn:hover:not(:disabled) { color:var(--pd-ink, #fff); }
[data-ui-system="pulse-desktop"] .pd-order-btn:disabled { opacity:0.32; cursor:default; }
[data-ui-system="pulse-desktop"] .pd-panel-btn { width:24px; height:28px; display:inline-flex; align-items:center; justify-content:center; border:0; background:none; color:var(--pd-muted); cursor:pointer; padding:0; border-radius:6px; transition:color 120ms ease,background-color 120ms ease; }
[data-ui-system="pulse-desktop"] .pd-panel-btn:hover { color:var(--pd-ink, #fff); background:var(--pd-subtle-fill, rgba(255,255,255,0.08)); }
[data-ui-system="pulse-desktop"] .pd-rail-panel-divider { position:absolute; left:50%; transform:translateX(-50%); width:24px; height:1px; background:var(--pd-line, rgba(255,255,255,0.14)); pointer-events:none; }
[data-ui-system="pulse-desktop"] .pd-rail-panel-btn { position:absolute; left:50%; transform:translateX(-50%); width:36px; height:22px; display:inline-flex; align-items:center; justify-content:center; border:1px solid transparent; border-radius:999px; background:transparent; color:var(--pd-muted, rgba(255,255,255,0.58)); cursor:pointer; padding:0; transition:color 120ms ease,background-color 120ms ease,border-color 120ms ease; }
[data-ui-system="pulse-desktop"] .pd-rail-panel-btn:hover { color:var(--pd-ink, #fff); background:var(--pd-subtle-fill, rgba(255,255,255,0.10)); border-color:var(--pd-subtle-stroke, rgba(255,255,255,0.16)); }
[data-ui-system="pulse-desktop"] .pd-speed { display:inline-flex; align-items:baseline; justify-content:center; gap:1px; max-width:56px; font:600 9.5px/13px var(--pd-font); font-variant-numeric:tabular-nums; color:var(--pd-green); white-space:nowrap; }
[data-ui-system="pulse-desktop"] .pd-speed-unit { font-size:7.5px; font-weight:500; opacity:0.84; letter-spacing:-0.01em; }
[data-ui-system="pulse-desktop"] .pd-task-speed { margin-left:6px; font-weight:500; font-variant-numeric:tabular-nums; color:var(--pd-green); }
[data-ui-system="pulse-desktop"] .pd-telemetry { border-top:1px solid var(--pd-line); margin-top:12px; padding-top:10px; }
[data-ui-system="pulse-desktop"] .pd-telemetry-toggle { width:100%; display:flex; align-items:center; justify-content:space-between; gap:6px; background:none; border:0; padding:2px 0; color:var(--pd-ink, #fff); font-size:12px; }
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
[data-ui-system="pulse-desktop"] .pd-telemetry-grid strong { font:500 12px var(--pd-font); font-variant-numeric:tabular-nums; color:var(--pd-ink, #fff); white-space:nowrap; }
[data-ui-system="pulse-desktop"] .pd-telemetry-spark { width:100%; height:24px; display:block; }
[data-ui-system="pulse-desktop"] .pd-telemetry-bar > div:first-child,
[data-ui-system="pulse-desktop"] .pd-telemetry-row { display:flex; justify-content:space-between; gap:6px; font-size:12px; }
[data-ui-system="pulse-desktop"] .pd-telemetry-bar span,
[data-ui-system="pulse-desktop"] .pd-telemetry-row span { color:var(--pd-muted); }
[data-ui-system="pulse-desktop"] .pd-telemetry-bar strong,
[data-ui-system="pulse-desktop"] .pd-telemetry-row strong { font:500 12px var(--pd-font); font-variant-numeric:tabular-nums; color:var(--pd-ink, #fff); }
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

    // 1. Dual concentric ring + Living Brand Mark + outer-rim amber attention dot in PulseQuotaRing
    const ringSig="export function PulseQuotaRing({ remaining, state = 'ready', botState = state, mood = 'idle', motionEnabled = true, celebrating = false, persona = 'calm', shape = 'blob', useLogo = false, brandIcon = openai, brandLabel, colorIndex = 0 }) {";
    const ringBody="  const value = state === 'ready' ? quotaValue(remaining) : null;\n  return <span className=\"pd-ring\" data-tone={quotaTone(value)} aria-hidden=\"true\">\n    <svg className=\"pd-ring-svg\" viewBox=\"-2 -2 40 40\"><circle className=\"pd-ring-track\" cx=\"18\" cy=\"18\" r=\"18\" /><circle className=\"pd-ring-value\" cx=\"18\" cy=\"18\" r=\"18\" pathLength=\"100\" strokeDasharray={`${value ?? 0} 100`} transform=\"rotate(-90 18 18)\" /></svg>\n    <BotMark mood={botState === 'error' ? 'offline' : botState === 'loading' ? 'loading' : value===0 && mood==='idle' ? 'spent' : mood} motionEnabled={motionEnabled} celebrating={celebrating} persona={persona} shape={shape} useLogo={useLogo} brandIcon={brandIcon} brandLabel={brandLabel} colorIndex={colorIndex}/>\n  </span>;";
    assert.ok(next.includes(ringSig)&&next.includes(ringBody),'Pinned PulseQuotaRing changed');
    next=next
      .replace(ringSig,"export function PulseQuotaRing({ appId = 'codex', remaining, secondaryRemaining = null, speedTps = null, livingMood = null, state = 'ready', botState = state, mood = 'idle', motionEnabled = true, celebrating = false, persona = 'calm', shape = 'blob', useLogo = false, brandIcon = openai, brandLabel, colorIndex = 0 }) {")
      .replace(ringBody,`  const value = state === 'ready' ? quotaValue(remaining) : null;
  const secondaryValue = state === 'ready' && secondaryRemaining !== null && secondaryRemaining !== undefined ? quotaValue(secondaryRemaining) : null;
  const dual = value !== null && secondaryValue !== null;
  const resolvedMood = livingMood ?? (botState === 'error' ? 'offline' : botState === 'loading' ? 'thinking' : value === 0 && mood === 'idle' ? 'spent' : celebrating && mood !== 'attention' ? 'celebrating' : mood);
  return <span className="pd-ring" data-tone={quotaTone(value)} data-dual={dual ? 'true' : undefined} aria-hidden="true">
    <svg className="pd-ring-svg" viewBox="-2 -2 40 40">
      <circle className="pd-ring-track" cx="18" cy="18" r={dual ? 18.5 : 18} />
      <circle className="pd-ring-value" cx="18" cy="18" r={dual ? 18.5 : 18} pathLength="100" strokeDasharray={\`\${value ?? 0} 100\`} transform="rotate(-90 18 18)" />
      {dual && <><circle className="pd-ring-inner-track" cx="18" cy="18" r="13.8" /><circle className="pd-ring-inner-value" data-tone={quotaTone(secondaryValue)} cx="18" cy="18" r="13.8" pathLength="100" strokeDasharray={\`\${secondaryValue} 100\`} transform="rotate(-90 18 18)" /></>}
    </svg>
    <BotMark appId={appId} mood={resolvedMood} speedTps={speedTps} motionEnabled={motionEnabled} celebrating={celebrating && resolvedMood !== 'attention'} brandIcon={brandIcon} brandLabel={brandLabel} />
    {resolvedMood === 'attention' && <span className="pd-attention-dot" data-motion={motionEnabled ? 'true' : 'false'} aria-hidden="true" />}
  </span>;`);

    // 1.5 Apply persisted user app order & configurable appsPerPage before selecting & paginating entries
    const entriesDecl="const entries = applications?.length ? applications : [{id:'codex',name:'Codex',remaining,tasks,quotaState,taskState,resetLabel,sourceLabel,notice,iconMode:useLogo?'brand':'robot',persona,shape}];";
    assert.ok(next.includes(entriesDecl),'Pinned entries declaration changed');
    next=next.replace(
      entriesDecl,
      `const [appOrder,setAppOrder]=useState(loadAppOrder);
  const [livingMotion,setLivingMotion]=useState(loadLivingMotion);
  const [appsPerPage,setAppsPerPage]=useState(loadAppsPerPage);
  const toggleLivingMotion=(checked)=>{setLivingMotion(checked);saveLivingMotion(checked);};
  const changeAppsPerPage=(value)=>{const clamped=clampAppsPerPage(value);setAppsPerPage(clamped);saveAppsPerPage(clamped);};
  const rawEntries = applications?.length ? applications : [{id:'codex',name:'Codex',remaining,tasks,quotaState,taskState,resetLabel,sourceLabel,notice,iconMode:useLogo?'brand':'robot',persona,shape}];
  const entries = applyAppOrder(rawEntries, appOrder);
  const speedNow = useSpeedClock(entries);
  const moveEntry = (id, targetIdx) => {
    setAppOrder(prev => {
      const nextOrder = reorderAppOrder(prev, entries, id, targetIdx);
      if (nextOrder !== prev) saveAppOrder(nextOrder);
      return nextOrder;
    });
  };`
    );

    const pagingDecl="const page=Math.floor(selectedIndex/3),pageCount=Math.ceil(entries.length/3);\n  const visibleEntries=entries.slice(page*3,page*3+3);";
    assert.ok(next.includes(pagingDecl),'Pinned paging declaration changed');
    next=next.replace(
      pagingDecl,
      `const perPage=clampAppsPerPage(appsPerPage);
  const page=Math.floor(selectedIndex/perPage),pageCount=Math.ceil(entries.length/perPage);
  const visibleEntries=entries.slice(page*perPage,page*perPage+perPage);`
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
    const hasSpd=hasLiveSpeed(visibleEntries[i],speedNow);
    const disp=resolveRailQuota(visibleEntries[i],pinnedGroups[visibleEntries[i].id]);
    const slotH=disp.isDual?(hasSpd?84:70):(hasSpd?72:58);
    slotHeights.push(slotH);
    slotCursor+=slotH+(i+1<visibleEntries.length?18:0);
  }
  const pagerTopY=pageCount>1?(slotCursor+8):null;
  const bottomCursor=slotCursor+(pageCount>1?32:0);
  const bottomDividerY=bottomCursor+(pageCount>1?4:10);
  const bottomPanelBtnTop=bottomCursor+(pageCount>1?9:15);
  const bottomPad=attached?46:14;
  const railHeight=Math.max(102,bottomPanelBtnTop+22+bottomPad);
  const openControlCenterPanel=(e)=>{e?.stopPropagation?.();try{window.chrome?.webview?.postMessage({type:'open-control-center'});}catch{}if(mode==='expanded'&&!pinned)onModeChange?.('compact');};
  const openUsagePanel=(appId,e)=>{e?.stopPropagation?.();try{window.chrome?.webview?.postMessage({type:'open-usage',applicationId:appId});}catch{}if(mode==='expanded'&&!pinned)onModeChange?.('compact');};
  const panelGridSvg=<svg width="12" height="12" viewBox="0 0 12 12" fill="currentColor" aria-hidden="true"><rect x="1" y="1" width="4.2" height="4.2" rx="1.1"/><rect x="6.8" y="1" width="4.2" height="4.2" rx="1.1"/><rect x="1" y="6.8" width="4.2" height="4.2" rx="1.1"/><rect x="6.8" y="6.8" width="4.2" height="4.2" rx="1.1"/></svg>;
  const panelOffset=Math.max(0,(slotTops[selectedIndex%perPage]??endPad)-endPad);`
    );

    const layoutEffect="useLayoutEffect(()=>{rootRef.current?.dispatchEvent(new Event('pulse:layout',{bubbles:true}));},[selected.id,railHeight,panelHeight,mode]);";
    assert.ok(next.includes(layoutEffect),'Pinned layoutEffect changed');
    next=next.replace(
      layoutEffect,
      "useLayoutEffect(()=>{rootRef.current?.dispatchEvent(new Event('pulse:layout',{bubbles:true}));},[selected.id,railHeight,panelHeight,panelOffset,perPage,mode]);"
    );

    // 3.5 Wire 0.35s long-press cross-page reorder hook cleanly alongside useDockDrag
    const dragInit="const drag=useDockDrag(rootRef,onDragStart?event=>{\n    setAttached(false);\n    if(mode==='docked')onModeChange?.('compact');\n    return onDragStart(event);\n  }:undefined);";
    assert.ok(next.includes(dragInit),'Pinned dragInit changed');
    next=next.replace(
      dragInit,
      `const surfaceTheme=useAdaptiveFloatingSurface(rootRef);
  const reorder=useRailReorder({
    rootRef,
    enabled:mode!=='docked'&&entries.length>1,
    entries,
    visibleEntries,
    page,
    pageCount,
    perPage,
    slotTops,
    slotHeights,
    railHeight,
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

    // 4. Outer rail dual concentric ring + living brand mood + 5h/周 two-line labels + compact tok/s (>=100 integer) + reorder highlight + cross-page pager
    const grabBtn='<button type="button" className="pd-drag" aria-label="按住拖动浮条，单击展开详情" onClick={event=>changeMode(\'expanded\',event.detail===0)}><span className="pd-grab-mark"/></button>';
    const summaryStart="return <button key={entry.id} type=\"button\" className=\"pd-summary\" data-application={entry.id} data-tone={quotaTone(entryValue)} style={{top:(attached?46:22)+index*76}}";
    const ringUsage="<PulseQuotaRing remaining={entryValue} state={entry.quotaState} botState={entry.taskState} mood={active&&celebrating&&entryMood!=='attention'?'happy':entryMood} celebrating={active&&celebrating&&entryMood!=='attention'} motionEnabled={motionEnabled&&!disabled}";
    const colorIndexAttr="colorIndex={page*3+index}";
    const valueSpan="<span className=\"pd-value\">{entryValue===null?'—':`${entryValue}%`}</span>";
    const pagerMarkup="{pageCount>1&&<div className=\"pd-pages\" aria-label=\"应用分页\"><button type=\"button\" aria-label=\"上一组应用\" onClick={()=>setSelectedId(entries[((page-1+pageCount)%pageCount)*3].id)}>‹</button><span>{page+1}/{pageCount}</span><button type=\"button\" aria-label=\"下一组应用\" onClick={()=>setSelectedId(entries[((page+1)%pageCount)*3].id)}>›</button></div>}";
    assert.ok(next.includes(grabBtn)&&next.includes(summaryStart)&&next.includes(ringUsage)&&next.includes(colorIndexAttr)&&next.includes(valueSpan)&&next.includes(pagerMarkup),'Pinned summary/pager slot changed');
    next=next
      .replace(grabBtn,`${grabBtn}{reorder.reorderingId&&pageCount>1&&page>0&&<span className="pd-reorder-top-cue" data-active={reorder.reorderEdgeDir===-1?'true':'false'} aria-hidden="true">⌃</span>}`)
      .replace(summaryStart,`const hasSpd=hasLiveSpeed(entry,speedNow);
          const disp=resolveRailQuota(entry,pinnedGroups[entry.id]);
          const outerVal=disp.outer?quotaValue(disp.outer.remaining):entryValue;
          const innerVal=disp.inner?quotaValue(disp.inner.remaining):null;
          const limiting=disp.isDual?Math.min(disp.outer.remaining,disp.inner.remaining):(disp.outer?.remaining??outerVal);
          const slotLivingMood=resolveLivingBrandMood({entry,nowMs:speedNow,outerRemaining:limiting,baseMood:entryMood,celebrating:active&&celebrating&&entryMood!=='attention'});
          return <button key={entry.id} type="button" className="pd-summary" data-application={entry.id} data-tone={quotaTone(limiting)} data-dual={disp.isDual?'true':undefined} data-has-speed={hasSpd?'true':undefined} data-reordering={reorder.reorderingId===entry.id?'true':undefined} data-brand-backed={needsBrandBacking(surfaceTheme,entry.id)?'true':undefined} style={{top:slotTops[index]??((attached?46:22)+index*76)}}`)
      .replace(ringUsage,"<PulseQuotaRing appId={entry.id} remaining={outerVal} secondaryRemaining={innerVal} speedTps={hasSpd?entry.telemetry.tokensPerSecond:null} livingMood={slotLivingMood} state={entry.quotaState} botState={entry.taskState} mood={slotLivingMood} celebrating={active&&celebrating&&entryMood!=='attention'} motionEnabled={livingMotion&&motionEnabled&&!disabled&&mode!=='docked'}")
      .replace(colorIndexAttr,"colorIndex={page*perPage+index}")
      .replace(valueSpan,"{disp.isDual?<DualQuotaValue outer={disp.outer} inner={disp.inner}/>:<span className=\"pd-value\">{outerVal===null?'—':`${outerVal}%`}</span>}{hasSpd&&<span className=\"pd-speed\"><span>{entry.telemetry.tokensPerSecond>=100?entry.telemetry.tokensPerSecond.toFixed(0):entry.telemetry.tokensPerSecond.toFixed(1)}</span><span className=\"pd-speed-unit\">tok/s</span></span>}")
      .replace(pagerMarkup,"{pageCount>1&&<div className=\"pd-pages\" data-reorder-edge={reorder.reorderEdgeDir||undefined} style={{top:pagerTopY,bottom:'auto'}} aria-label=\"应用分页\"><button type=\"button\" aria-label=\"上一组应用\" onClick={()=>setSelectedId(entries[Math.min(((page-1+pageCount)%pageCount)*perPage,entries.length-1)].id)}>‹</button><span>{page+1}/{pageCount}</span><button type=\"button\" aria-label=\"下一组应用\" onClick={()=>setSelectedId(entries[Math.min(((page+1)%pageCount)*perPage,entries.length-1)].id)}>›</button></div>}<span className=\"pd-rail-panel-divider\" style={{top:bottomDividerY}} aria-hidden=\"true\"/><button type=\"button\" className=\"pd-rail-panel-btn\" style={{top:bottomPanelBtnTop}} aria-label=\"打开控制中心面板\" title=\"打开控制中心面板\" onClick={openControlCenterPanel}>{panelGridSvg}</button>");

    // 4.2 Bubble setting toggles for Living Brand Motion & Per-Page Count right below 自动贴边
    const autoDockRow="{onAutoDockChange&&<label className=\"pd-window-setting\"><span>自动贴边</span><input type=\"checkbox\" checked={autoDock} disabled={disabled} onChange={event=>onAutoDockChange(event.target.checked)}/></label>}";
    assert.ok(next.includes(autoDockRow),'Pinned autoDockRow changed');
    next=next.replace(
      autoDockRow,
      `${autoDockRow}<label className="pd-window-setting"><span>图标动效</span><input type="checkbox" checked={livingMotion} disabled={disabled} onChange={event=>toggleLivingMotion(event.target.checked)}/></label><div className="pd-window-setting"><span>每页数量</span><div className="pd-per-page-stepper" role="group" aria-label="每页显示应用数量"><button type="button" className="pd-stepper-btn" aria-label="减少每页数量" title="减少每页显示的应用数量" disabled={disabled||perPage<=MIN_APPS_PER_PAGE} onClick={()=>changeAppsPerPage(perPage-1)}>−</button><span className="pd-stepper-val">{perPage}</span><button type="button" className="pd-stepper-btn" aria-label="增加每页数量" title="增加每页显示的应用数量（设为 9 即全部同页显示）" disabled={disabled||perPage>=MAX_APPS_PER_PAGE} onClick={()=>changeAppsPerPage(perPage+1)}>+</button></div></div>`
    );

    // 4.5 Bubble header ↑ / ↓ fallback reorder buttons + quick Control Center & Usage trigger
    const actionsSlot='<div className="pd-actions"><button type="button" data-pd-primary';
    assert.ok(next.includes(actionsSlot),'Pinned actionsSlot changed');
    next=next.replace(
      actionsSlot,
      '<div className="pd-actions">{entries.length>1&&<><button type="button" className="pd-order-btn" aria-label="上移一位" title="上移一位（也可长按外轨图标 0.35 秒跨页拖动排序）" disabled={selectedIndex<=0} onClick={()=>moveEntry(selected.id,selectedIndex-1)}>↑</button><button type="button" className="pd-order-btn" aria-label="下移一位" title="下移一位（也可长按外轨图标 0.35 秒跨页拖动排序）" disabled={selectedIndex>=entries.length-1} onClick={()=>moveEntry(selected.id,selectedIndex+1)}>↓</button></>}<button type="button" className="pd-panel-btn" aria-label="查看额度与账单" title="在控制中心查看该应用额度与账单" onClick={e=>openUsagePanel(selected.id,e)}>$</button><button type="button" className="pd-panel-btn" aria-label="打开控制中心面板" title="打开控制中心面板" onClick={openControlCenterPanel}>{panelGridSvg}</button><button type="button" data-pd-primary'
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
    return "import {PublicAccountControls} from './PublicAccountControls.jsx';\nimport {PublicTelemetrySection,PublicQuotaCards,DualQuotaValue,resolveRailQuota,resolveLivingBrandMood,hasLiveSpeed,useSpeedClock,loadPinnedGroups,savePinnedGroups,loadAppOrder,saveAppOrder,applyAppOrder,reorderAppOrder,useRailReorder,loadLivingMotion,saveLivingMotion,loadAppsPerPage,saveAppsPerPage,clampAppsPerPage,MIN_APPS_PER_PAGE,MAX_APPS_PER_PAGE,useAdaptiveFloatingSurface,needsBrandBacking} from './PublicTelemetry.jsx';\n"+
      next.slice(0,start)+
      '<PublicTelemetrySection appId={selected.id} telemetry={selected.telemetry} live={hasLiveSpeed(selected,speedNow)}/>'+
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
const server=await createServer({...config,root,optimizeDeps:{noDiscovery:true,include:[]},server:{middlewareMode:true,hmr:false},appType:'custom'});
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
  const agyTel={updatedAtMs:Date.now(),tokensPerSecond:165.9,averageTokensPerSecond:147.4,peakTokensPerSecond:293.6,lastOutputTokens:2064,lastStepDuration:12.4,recentSpeeds:[114.5,156.0,165.9],contextUsedTokens:270843,contextWindowTokens:512000,cachedInputTokens:224269,totalInputTokens:228526};
  const codexTel={updatedAtMs:Date.now(),tokensPerSecond:66.2,averageTokensPerSecond:60.1,peakTokensPerSecond:78.4,lastOutputTokens:1240,lastStepDuration:18.7,recentSpeeds:[58.1,66.2],contextUsedTokens:64600,contextWindowTokens:258400,cachedInputTokens:61200,totalInputTokens:64600};
  const multiMarkup=renderToStaticMarkup(createElement(PulseDesktopDock,{mode:'expanded',applications:[
    {id:'antigravity',name:'Antigravity',brandIcon:'/antigravity.svg',iconMode:'brand',remaining:78,quotaState:'ready',taskState:'unsupported',tasks:[],telemetry:agyTel,
      quotaWindows:[
        {label:'Gemini · 5 小时剩余',remaining:78,group:'Gemini',shortTag:'5h',resetLabel:'2 小时后重置'},
        {label:'Gemini · 周剩余',remaining:89,group:'Gemini',shortTag:'周',resetLabel:'3 天后重置'},
        {label:'Claude and GPT · 5 小时剩余',remaining:100,group:'Claude and GPT',shortTag:'5h',resetLabel:'满额，开始使用后计时'},
        {label:'Claude and GPT · 周剩余',remaining:100,group:'Claude and GPT',shortTag:'周',resetLabel:'满额，开始使用后计时'}
      ]},
    {id:'codex',name:'Codex',brandIcon:'/openai.svg',iconMode:'brand',remaining:46,quotaState:'ready',taskState:'ready',tasks:[{id:'running',title:'输出中',state:'running',watched:false}],telemetry:codexTel,
      quotaWindows:[
        {label:'5 小时剩余额度',remaining:64,shortTag:'5h',resetLabel:'3 小时后重置'},
        {label:'周剩余额度',remaining:46,shortTag:'周',resetLabel:'4 天后重置'}
      ]},
    {id:'grok-bot',name:'Grok Bot',brandIcon:'/grok.svg',iconMode:'brand',remaining:91,quotaState:'ready',taskState:'unsupported',tasks:[],telemetry:null}
  ]}));
  assert.ok(multiMarkup.includes('<span>166</span><span class="pd-speed-unit">tok/s</span>')&&multiMarkup.includes('<span>66.2</span><span class="pd-speed-unit">tok/s</span>'),'外轨应 >=100 自动取整为 166 tok/s，并保留 <100 一位小数 66.2 tok/s');
  assert.ok(multiMarkup.includes('aria-label="上移一位"')&&multiMarkup.includes('aria-label="下移一位"'),'多应用展开气泡应包含上下移排序按钮');
  assert.ok(multiMarkup.includes('class="pd-rail-panel-btn"')&&multiMarkup.includes('aria-label="打开控制中心面板"'),'浮窗底端与气泡顶栏应包含快捷打开控制中心面板入口');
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
  assert.ok(grokMarkup.includes('图标动效')&&grokMarkup.includes('data-living-mood="idle"'),'单环待机应用应展示图标动效开关与待机活体图腾');

  // 验证活体品牌图腾 6 态（需处理外环暖黄点、速率联动工作态、思考态三白点、耗尽态）且绝不触发私密或禁词
  const nowMs=Date.now();
  const livingStatesMarkup=renderToStaticMarkup(createElement(PulseDesktopDock,{mode:'expanded',applications:[
    {id:'codex',name:'Codex',brandIcon:'/openai.svg',iconMode:'brand',remaining:64,quotaState:'ready',taskState:'ready',
      tasks:[{id:'t-attn',title:'等待确认',state:'attention',watched:true}],telemetry:{...codexTel,updatedAtMs:nowMs}},
    {id:'antigravity',name:'Antigravity',brandIcon:'/antigravity.svg',iconMode:'brand',remaining:78,quotaState:'ready',taskState:'unsupported',
      tasks:[],telemetry:{...agyTel,updatedAtMs:nowMs}},
    {id:'claude',name:'Claude',brandIcon:'/claude.svg',iconMode:'brand',remaining:0,quotaState:'ready',taskState:'unsupported',tasks:[],telemetry:null}
  ]}));
  assert.ok(livingStatesMarkup.includes('data-living-mood="attention"')&&livingStatesMarkup.includes('pd-attention-dot'),'需处理态应渲染 A 原生轻跃与外环暖黄呼吸点');
  assert.ok(livingStatesMarkup.includes('data-app="antigravity" data-living-mood="working"')&&livingStatesMarkup.includes('pd-living-thrust'),'鲜活遥测的 Antigravity 应进入工作中悬浮态');
  assert.ok(livingStatesMarkup.includes('data-app="claude" data-living-mood="spent"'),'额度为 0 的应用应进入额度耗尽态');
  assert.doesNotMatch(livingStatesMarkup,/图标样式|机器人|pulse-upstream/);

  const thinkingMarkup=renderToStaticMarkup(createElement(PulseDesktopDock,{mode:'expanded',applications:[
    {id:'cursor',name:'Cursor',brandIcon:'/cursor.svg',iconMode:'brand',remaining:null,quotaState:'loading',taskState:'unsupported',tasks:[],telemetry:null}
  ]}));
  assert.ok(thinkingMarkup.includes('data-living-mood="thinking"')&&thinkingMarkup.includes('pd-living-dots'),'加载态应渲染思考中与三白点');

  // 验证每页数量配置步进器与跨页拖拽数学（第 1 页拖入第 2 页末尾 + 单项第 2 页拖回第 1 页）
  assert.ok(multiMarkup.includes('每页数量')&&multiMarkup.includes('aria-label="减少每页数量"')&&multiMarkup.includes('aria-label="增加每页数量"'),'展开气泡应包含每页数量配置步进器');
  const telMod=await server.ssrLoadModule('/web/PublicTelemetry.jsx');
  const ended = {id:'codex', name:'Codex', brandIcon:'/openai.svg',iconMode:'brand', remaining:85,quotaState:'ready',taskState:'ready',
    tasks:[{id:'finished',title:'离线测试',state:'completed',watched:false}], telemetry:{...codexTel,updatedAtMs:nowMs-600000},
    quotaWindows:[{label:'5 小时',remaining:85,shortTag:'5h'},{label:'周',remaining:0,shortTag:'周'}]};
  const endedView=renderToStaticMarkup(createElement(PulseDesktopDock,{mode:'expanded',applications:[ended]}));
  assert.ok(endedView.includes('data-living-mood="spent"') && endedView.includes('上次') && !endedView.includes('class="pd-speed"'));
  assert.equal(telMod.hasLiveSpeed({...ended,telemetry:{...codexTel,updatedAtMs:nowMs}},nowMs),false);
  assert.equal(telMod.hasLiveSpeed({...ended,tasks:[{state:'running'}]},nowMs),false);
  assert.equal(telMod.resolveLivingBrandMood({entry:ended,outerRemaining:0,celebrating:true}), 'spent');
  assert.equal(telMod.clampAppsPerPage(0),1);
  assert.equal(telMod.clampAppsPerPage(4),4);
  assert.equal(telMod.clampAppsPerPage(99),9);
  assert.equal(telMod.computeReorderEdgeDirection({y:295,slotTops:[22,112,188],slotHeights:[72,58,84],railHeight:326,page:0,pageCount:2}),1,'第 1 页拖过末槽底边进入分页区应触发向后翻页');
  assert.equal(telMod.computeReorderEdgeDirection({y:12,slotTops:[22],slotHeights:[58],railHeight:134,page:1,pageCount:2}),-1,'单项第 2 页拖过首槽顶边应触发向前翻页');
  assert.equal(telMod.computeCrossPageTargetIndex({direction:1,page:0,perPage:3,totalCount:4}),3,'第 1 页向后跨页应落至第 2 页首位（索引 3）');
  assert.equal(telMod.computeCrossPageTargetIndex({direction:-1,page:1,perPage:3,totalCount:4}),2,'第 2 页向前跨页应落至第 1 页末位（索引 2）');
  const fourEntries=[{id:'codex'},{id:'cursor'},{id:'antigravity'},{id:'grok-bot'}];
  const cursorToEnd=telMod.reorderAppOrder(['codex','cursor','antigravity','grok-bot'],fourEntries,'cursor',3);
  assert.deepEqual(cursorToEnd,['codex','antigravity','grok-bot','cursor'],'Cursor 跨页移至最后位置顺序正确');

  console.log('已验证公开 renderer：蓝底 Antigravity SVG、活体品牌图腾 6 态与外环暖黄点、每页数量步进器与跨页拖拽、双同心环与多模型组切换、有效任务实时速率、历史速率与内环耗尽判断通过。');
} finally {await server.close();}
