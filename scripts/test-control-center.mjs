// Offline unit tests for the control center embedded in the WebView2 host.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';

const source = readFileSync(new URL('../prototypes/pulse-desktop/webview/ControlCenterHtml.cs', import.meta.url), 'utf8');
const raw = source.split('<script>')[1].split('</script>')[0];
assert.ok(!raw.replaceAll('""', '').includes('"'), 'C# string escaping');
const body = raw.replaceAll('""', '"').split("  document.getElementById('refreshBtn').onclick")[0];
const context = {navigator:{language:'zh-CN'}, localStorage:{getItem:() => JSON.stringify({antigravity:'Gemini'})}};
runInNewContext(body + 'globalThis.page={state,renderTasks,renderOverview,renderUsage,renderPreferences,getApps};})();', context);
const {state, renderTasks, renderOverview, renderUsage, renderPreferences, getApps} = context.page;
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

// Verify fallback pricing warning, model breakdown fallback badge, and uncatalogued model sync card
state.payload.preferences.pricingAutoSync = true;
state.payload.usage = {
  appSummaries: [{
    id: 'codex', capability: 'fullLocalAndQuota', capabilityBadge: '额度 + 本地日志',
    planLabel: 'ChatGPT Pro Lite', hasLocalEvents: true,
    windowAttributions: [{
      id: 'codex:weekly', windowLabel: '周限额', shortTag: '周',
      remaining: 76, remainingPercent: 76.0, usedPercent: 24.0,
      resetsAtMs: Date.now() + 86400000, durationMs: 7 * 86400000,
      totalTokens: 100000000, estimatedCostUSD: 220.0,
      estimatedFullTokens: 416666667, estimatedFullCostUSD: 916.67,
      estimatedRemainingTokens: 316666667, estimatedRemainingCostUSD: 696.67,
      requestCount: 100, hasLocalTokenData: true, isUnthrottledCompanion: false,
      fallbackModels: ['gpt-6.9-astra']
    }],
    quotaTrend: [],
    weeklyQuotaSeries: [{
      id: 'codex::weekly', appId: 'codex', title: '周限额', status: 'cut',
      baselineCostUSD: 900.0, baselineTokens: 420000000,
      latestCostUSD: 620.0, latestTokens: 290000000,
      vsPreviousDayCostPct: -29.5, vsBaselineCostPct: -31.1, vsPreviousCycleCostPct: -31.1,
      vsPreviousDayTokensPct: -29.3, vsBaselineTokensPct: -31.0, vsPreviousCycleTokensPct: -31.0,
      baselineDominantModel: 'GPT-6.3 Astra', baselineDominantModelKey: 'gpt-6.3-astra',
      latestDominantModel: 'GPT-6.3 Astra', latestDominantModelKey: 'gpt-6.3-astra', latestDominantModelShare: 1.0,
      baselineMatchedSameModel: true,
      points: [
        { dateKey: '2026-12-20', dateLabel: '12/20', estimatedFullTokens: 420000000, estimatedFullCostUSD: 900.0, usedPercent: 40.0, requestCount: 80, isLowConfidence: false, isNewCycle: false, dominantModel: 'GPT-6.3 Astra', dominantModelShare: 1.0, isModelMixMismatch: false, sampleSource: 'backfill', deltaVsPreviousCostPct: null, deltaVsBaselineCostPct: 0.0 },
        { dateKey: '2026-12-27', dateLabel: '12/27', estimatedFullTokens: 290000000, estimatedFullCostUSD: 620.0, usedPercent: 30.0, requestCount: 60, isLowConfidence: false, isNewCycle: true, dominantModel: 'GPT-6.3 Astra', dominantModelShare: 1.0, isModelMixMismatch: false, sampleSource: 'live', deltaVsPreviousCostPct: -31.1, deltaVsBaselineCostPct: -31.1 }
      ]
    }]
  }, {
    id: 'antigravity', capability: 'fullLocalAndQuota', capabilityBadge: '额度 + 本地日志',
    hasLocalEvents: true,
    windowAttributions: [{
      id: 'antigravity:gemini-5h', windowLabel: '5 小时限额', shortTag: '5h', modelGroupLabel: 'Gemini 模型',
      remaining: 50, remainingPercent: 50.0, usedPercent: 50.0,
      resetsAtMs: Date.now() + 7200000, durationMs: 5 * 3600000,
      totalTokens: 320000000, estimatedCostUSD: 140.0,
      estimatedFullTokens: 640000000, estimatedFullCostUSD: 280.0,
      estimatedRemainingTokens: 320000000, estimatedRemainingCostUSD: 140.0,
      activeModelName: 'Gemini Carbon', activeModelKey: 'gemini-carbon',
      activeModelFullTokens: 250000000, activeModelFullCostUSD: 180.0,
      activeModelRemainingTokens: 125000000, activeModelRemainingCostUSD: 90.0,
      hasMultiModelCalibration: true,
      modelCapacities: [
        { modelKey: 'gemini-carbon', modelName: 'Gemini Carbon', estimatedFullCostUSD: 180.0, estimatedFullTokens: 250000000, observedQuotaBurn: 1.2, isCalibrated: true },
        { modelKey: 'gemini-neon', modelName: 'Gemini Neon', estimatedFullCostUSD: 620.0, estimatedFullTokens: 1700000000, observedQuotaBurn: 0.3, isCalibrated: true }
      ],
      requestCount: 150, hasLocalTokenData: true, isUnthrottledCompanion: false, fallbackModels: []
    }],
    quotaTrend: [],
    weeklyQuotaSeries: [{
      id: 'antigravity::gemini', appId: 'antigravity', title: 'Gemini 模型', status: 'stable',
      baselineCostUSD: 750.0, baselineTokens: 1300000000,
      latestCostUSD: 742.5, latestTokens: 1287000000,
      vsPreviousDayCostPct: 3.1, vsBaselineCostPct: -1.0, vsPreviousCycleCostPct: -1.0,
      vsPreviousDayTokensPct: 2.8, vsBaselineTokensPct: -1.0, vsPreviousCycleTokensPct: -1.0,
      baselineDominantModel: 'Gemini Carbon', baselineDominantModelKey: 'gemini-carbon',
      latestDominantModel: 'Gemini Carbon', latestDominantModelKey: 'gemini-carbon', latestDominantModelShare: 0.78,
      baselineMatchedSameModel: true, isMultiModelPool: true, distinctModelCount: 2,
      defaultReferenceModelKey: 'gemini-carbon', defaultReferenceModelName: 'Gemini Carbon',
      modelCapacities: [
        { modelKey: 'gemini-carbon', modelName: 'Gemini Carbon', estimatedFullCostUSD: 745.0, estimatedFullTokens: 1290000000, observedQuotaBurn: 1.1, isCalibrated: true },
        { modelKey: 'gemini-neon', modelName: 'Gemini Neon', estimatedFullCostUSD: 2320.0, estimatedFullTokens: 6850000000, observedQuotaBurn: 0.25, isCalibrated: true }
      ],
      baselineModelCapacities: [
        { modelKey: 'gemini-carbon', modelName: 'Gemini Carbon', estimatedFullCostUSD: 750.0, estimatedFullTokens: 1300000000, observedQuotaBurn: 0.9, isCalibrated: true },
        { modelKey: 'gemini-neon', modelName: 'Gemini Neon', estimatedFullCostUSD: 2300.0, estimatedFullTokens: 6800000000, observedQuotaBurn: 0.2, isCalibrated: true }
      ],
      points: [
        { dateKey: '2026-12-27', dateLabel: '12/27', estimatedFullTokens: 5560000000, estimatedFullCostUSD: 1941.5, usedPercent: 13.0, requestCount: 2800, isLowConfidence: false, isNewCycle: true, dominantModel: 'Gemini Neon', dominantModelKey: 'gemini-neon', dominantModelShare: 0.91, modelSlices: [{ modelKey: 'gemini-neon', modelName: 'Gemini Neon', share: 0.91 }, { modelKey: 'gemini-carbon', modelName: 'Gemini Carbon', share: 0.09 }], costEfficiencyRatio: 0.96, tokenEfficiencyRatio: 0.96, isModelMixMismatch: false, sampleSource: 'live', deltaVsPreviousCostPct: -4.0, deltaVsBaselineCostPct: -4.0 },
        { dateKey: '2026-12-28', dateLabel: '12/28', estimatedFullTokens: 3180000000, estimatedFullCostUSD: 1303.1, usedPercent: 32.5, requestCount: 4100, isLowConfidence: false, isNewCycle: false, dominantModel: 'Gemini Neon', dominantModelKey: 'gemini-neon', dominantModelShare: 0.63, marginalModelName: 'Gemini Carbon', marginalModelKey: 'gemini-carbon', marginalModelShare: 0.78, modelSlices: [{ modelKey: 'gemini-neon', modelName: 'Gemini Neon', share: 0.63 }, { modelKey: 'gemini-carbon', modelName: 'Gemini Carbon', share: 0.37 }], costEfficiencyRatio: 0.99, tokenEfficiencyRatio: 0.99, isModelMixMismatch: false, sampleSource: 'live', deltaVsPreviousCostPct: 3.1, deltaVsBaselineCostPct: -1.0 }
      ]
    }, {
      id: 'antigravity::claude-gpt', appId: 'antigravity', title: 'Claude / GPT 模型', status: 'modelMixShift',
      baselineCostUSD: 860.0, baselineTokens: 1500000000,
      latestCostUSD: 1860.0, latestTokens: 5100000000,
      vsPreviousDayCostPct: null, vsBaselineCostPct: null, vsPreviousCycleCostPct: null,
      vsPreviousDayTokensPct: null, vsBaselineTokensPct: null, vsPreviousCycleTokensPct: null,
      baselineDominantModel: 'Claude Opus 5.5', baselineDominantModelKey: 'claude-opus-5-5',
      latestDominantModel: 'Claude Sonnet 4.6', latestDominantModelKey: 'claude-sonnet-4-6', latestDominantModelShare: 0.89,
      baselineMatchedSameModel: false, isMultiModelPool: false, distinctModelCount: 2,
      points: [
        { dateKey: '2026-12-24', dateLabel: '12/24', estimatedFullTokens: 1500000000, estimatedFullCostUSD: 860.0, usedPercent: 45.0, requestCount: 200, isLowConfidence: false, isNewCycle: false, dominantModel: 'Claude Opus 5.5', dominantModelShare: 0.95, isModelMixMismatch: false, sampleSource: 'backfill', deltaVsPreviousCostPct: null, deltaVsBaselineCostPct: 0.0 },
        { dateKey: '2026-12-27', dateLabel: '12/27', estimatedFullTokens: 5100000000, estimatedFullCostUSD: 1860.0, usedPercent: 10.5, requestCount: 1500, isLowConfidence: false, isNewCycle: true, dominantModel: 'Claude Sonnet 4.6', dominantModelShare: 0.89, isModelMixMismatch: true, sampleSource: 'live', deltaVsPreviousCostPct: null, deltaVsBaselineCostPct: null }
      ]
    }]
  }],
  requests: [{
    id: 'r1', appId: 'codex', timestampMs: Date.now(), modelName: 'gpt-6.9-astra',
    uncachedInputTokens: 1000, cachedInputTokens: 9000, cacheWriteTokens: 0, outputTokens: 200,
    totalTokens: 10200, estimatedCostUSD: 0.02, cacheSavingsUSD: 0.07,
    matchKind: 'tierFallback', matchedRuleName: 'GPT-6.3 Astra', status: 'success', retries: 0
  }],
  errors: [],
  pricingRules: [{
    id: 'gpt-6.3-astra', displayName: 'GPT-6.3 Astra', provider: 'OpenAI',
    inputPerMillion: 8, cachedInputPerMillion: 0.4, cacheWritePerMillion: 0, outputPerMillion: 40,
    isCustom: false, isUserOverride: false, source: 'remote',
    longContextThreshold: 272000, longContextInputMultiplier: 2, longContextOutputMultiplier: 1.5
  }],
  uncataloguedModels: [{
    id: 'gpt-6.9-astra', rawModelName: 'gpt-6.9-astra', appId: 'codex',
    inferredProvider: 'OpenAI', requestCount: 100, totalTokens: 100000000,
    matchKind: 'tierFallback',
    fallbackRule: { id: 'gpt-6.3-astra', displayName: 'GPT-6.3 Astra', inputPerMillion: 8, cachedInputPerMillion: 0.4, cacheWritePerMillion: 0, outputPerMillion: 40 }
  }],
  remoteSyncedAtMs: Date.now(), remoteRuleCount: 42, remoteSources: ['HaloDock 公开价目']
};
state.usageTab = 'quota';
const quotaHtml = renderUsage();
assert.match(quotaHtml, /含估算单价/);
assert.match(quotaHtml, /ChatGPT Pro Lite/);
assert.match(quotaHtml, /每日预估周额度记录/);
assert.match(quotaHtml, /疑似削减 -31\.1%/);
assert.match(quotaHtml, /基本稳定 -1\.0%/);
assert.match(quotaHtml, /单模型满周参考/);
assert.match(quotaHtml, /Neon 63% · Carbon 37%/);
assert.match(quotaHtml, /当日 Carbon/);
assert.match(quotaHtml, /Carbon 满额/);
assert.match(quotaHtml, /按 Carbon 约剩 \$90\.00/);
assert.match(quotaHtml, /单模型满额参考：Carbon \$180\.00 · Neon \$620\.00/);
state.weeklyRefModelBySeries['antigravity::gemini'] = 'gemini-neon';
const neonRulerHtml = renderUsage();
assert.match(neonRulerHtml, /最新等效（Neon）/);
assert.match(neonRulerHtml, /\$2277/);
state.weeklySeriesByApp['antigravity'] = 'antigravity::claude-gpt';
const shiftHtml = renderUsage();
assert.match(shiftHtml, /模型切换 · 改用 Sonnet 4\.6/);
assert.match(shiftHtml, /新周期/);
state.prefTab = 'appearance';
state.payload.preferences.scale = 1.25;
const prefHtml = renderPreferences();
assert.match(prefHtml, /浮窗大小/);
assert.match(prefHtml, /data-set-scale="1\.25"/);
state.usageTab = 'overview';
assert.match(renderUsage(), /同档估算 · GPT-6\.3 Astra/);
state.usageTab = 'pricing';
const pricingHtml = renderUsage();
assert.match(pricingHtml, /检测到 1 个尚未收录精确单价的新模型/);
assert.match(pricingHtml, /autoSyncPricingChk/);
assert.match(pricingHtml, /同步公开价目/);
assert.match(pricingHtml, /&gt;272K 上下文/);
console.log('PASS control center privacy, active speed, weekly limit, pinned groups and pricing fallback UI');
