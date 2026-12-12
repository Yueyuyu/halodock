// Offline unit tests for the control center embedded in the WebView2 host.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';

const source = readFileSync(new URL('../prototypes/pulse-desktop/webview/ControlCenterHtml.cs', import.meta.url), 'utf8');
const raw = source.split('<script>')[1].split('</script>')[0];
assert.ok(!raw.replaceAll('""', '').includes('"'), 'C# string escaping');
const body = raw.replaceAll('""', '"').split("  document.getElementById('refreshBtn').onclick")[0];
const context = {navigator:{language:'zh-CN'}, localStorage:{getItem:() => JSON.stringify({antigravity:'Gemini'})}};
runInNewContext(body + 'globalThis.page={state,renderTasks,renderOverview,renderUsage,getApps};})();', context);
const {state, renderTasks, renderOverview, renderUsage, getApps} = context.page;
const sample = {tokensPerSecond:42.5, updatedAtMs:Date.now()-600000};
const codex = {id:'codex', open:true, canRead:true, state:{
  quotaState:'ready', tasksState:'ready', remaining:85, telemetry:sample,
  tasks:[{id:'test',state:'completed',title:'Demo-Project'}],
  quotaWindows:[{label:'5h',remaining:85},{label:'周',remaining:0}]
}};
const agy = {id:'antigravity',open:true,state:{
  quotaState:'ready', telemetry:{tokensPerSecond:126,updatedAtMs:Date.now()},
  quotaWindows:[{label:'Gemini · 周',remaining:34.6},{label:'Another · 周',remaining:2}]
}};
state.payload={allApplications:[codex],preferences:{focusProfile:'standard'}};
assert.match(renderOverview(), /上次输出速率/);
assert.equal(getApps()[0].state.remaining,0);
state.payload.allApplications.push(agy);
assert.equal(getApps()[1].state.remaining,34.6);
assert.match(renderOverview(),/实时输出速率.*126\.0 tok/);
assert.match(renderTasks(),/Demo-Project/);
state.payload.preferences.focusProfile='presentationPrivacy';
assert.doesNotMatch(renderTasks()+renderOverview()+renderUsage(),/Demo-Project|42\.5 tok|126\.0 tok/);
assert.match(renderUsage(),/演示隐私/);
state.payload.preferences.focusProfile='standard';
assert.match(renderTasks(),/Demo-Project/);
console.log('PASS control center privacy, active speed, weekly limit and pinned groups');
