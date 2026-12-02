import { useEffect, useRef, useState } from 'react';
import { quotaTone, quotaValue } from './model.js';

const PINNED_GROUPS_KEY = 'pulse.pinnedQuotaGroups.v1';
const APP_ORDER_KEY = 'pulse.appOrder.v1';
const LIVING_MOTION_KEY = 'pulse.livingMotion.v1';
const APPS_PER_PAGE_KEY = 'pulse.appsPerPage.v1';
const TELEMETRY_ACTIVE_FRESHNESS_MS = 30000;
const REORDER_HOLD_MS = 350;
const REORDER_MOVE_TOLERANCE = 6;
const REORDER_EDGE_DWELL_MS = 220;
const REORDER_CROSS_PAGE_COOLDOWN_MS = 550;
const REORDER_POST_FLIP_SETTLE_MS = 180;

export const MIN_APPS_PER_PAGE = 1;
export const MAX_APPS_PER_PAGE = 9;
export const DEFAULT_APPS_PER_PAGE = 3;

const finite = (value, min = 0, max = 1e12) =>
  typeof value === 'number' && Number.isFinite(value) && value >= min && value <= max ? value : null;

export function sanitizeTelemetry(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const tokensPerSecond = finite(raw.tokensPerSecond, 0.1, 5000);
  const lastOutputTokens = finite(raw.lastOutputTokens, 1, 1e8);
  const lastStepDuration = finite(raw.lastStepDuration, 0.05, 3600);
  if (tokensPerSecond === null || lastOutputTokens === null || lastStepDuration === null) return null;
  const recentSpeeds = Array.isArray(raw.recentSpeeds)
    ? raw.recentSpeeds.map(v => finite(v, 0.1, 5000)).filter(v => v !== null).slice(-12)
    : [];
  return {
    tokensPerSecond,
    averageTokensPerSecond: finite(raw.averageTokensPerSecond, 0.1, 5000),
    peakTokensPerSecond: finite(raw.peakTokensPerSecond, 0.1, 5000),
    lastOutputTokens: Math.round(lastOutputTokens),
    lastStepDuration,
    recentSpeeds,
    contextUsedTokens: finite(raw.contextUsedTokens, 0, 1e9),
    contextWindowTokens: finite(raw.contextWindowTokens, 1, 1e9),
    cachedInputTokens: finite(raw.cachedInputTokens, 0, 1e9),
    totalInputTokens: finite(raw.totalInputTokens, 1, 1e9),
    updatedAtMs: finite(raw.updatedAtMs, 1e12, 1e16),
  };
}

export function inferShortTag(label) {
  if (typeof label !== 'string') return '';
  if (label.includes('Auto')) return 'Auto';
  if (label.includes('API')) return 'API';
  if (label.includes('5 小时') || label.toLowerCase().includes('5h')) return '5h';
  const h = label.match(/(\d+)\s*小时/);
  if (h) return `${h[1]}h`;
  if (label.includes('每日')) return '日';
  const d = label.match(/(\d+)\s*天/);
  if (d) return `${d[1]}d`;
  if (label.includes('周')) return '周';
  if (label.includes('月')) return '月';
  return '';
}

export function inferGroup(label) {
  if (typeof label !== 'string') return null;
  const idx = label.indexOf(' · ');
  if (idx > 0) {
    const g = label.slice(0, idx).trim();
    return g || null;
  }
  return null;
}

export function sanitizeQuotaWindows(rawWindows, formatReset) {
  if (!Array.isArray(rawWindows)) return [];
  const out = [];
  for (const w of rawWindows.slice(0, 8)) {
    if (!w || typeof w.label !== 'string' || w.label.length > 80) continue;
    const rem = finite(w.remaining, 0, 100);
    if (rem === null) continue;
    if (w.resetsAt !== null && w.resetsAt !== undefined) {
      if (typeof w.resetsAt !== 'string' || !Number.isFinite(Date.parse(w.resetsAt))) continue;
      if (Date.parse(w.resetsAt) <= Date.now()) continue;
    }
    const group = typeof w.group === 'string' && w.group.trim() ? w.group.trim().slice(0, 36) : inferGroup(w.label);
    const shortTag = typeof w.shortTag === 'string' && w.shortTag.trim() ? w.shortTag.trim().slice(0, 12) : inferShortTag(w.label);
    const resetLabel = w.resetsAt === null && rem === 100 ? '满额，开始使用后计时' : formatReset(w.resetsAt ?? null);
    out.push({ label: w.label, remaining: rem, resetLabel, group, shortTag });
  }
  return out;
}

export function loadPinnedGroups() {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return {};
    const raw = window.localStorage.getItem(PINNED_GROUPS_KEY);
    if (!raw) return {};
    const parsed = JSON.parse(raw);
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return {};
    const safe = {};
    for (const [k, v] of Object.entries(parsed)) {
      if (typeof k === 'string' && typeof v === 'string' && v.trim()) safe[k] = v.trim().slice(0, 36);
    }
    return safe;
  } catch {
    return {};
  }
}

export function savePinnedGroups(map) {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return;
    window.localStorage.setItem(PINNED_GROUPS_KEY, JSON.stringify(map));
  } catch {
    // 忽略只读或受限环境
  }
}

export function loadAppOrder() {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return [];
    const raw = window.localStorage.getItem(APP_ORDER_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return [...new Set(parsed.filter(v => typeof v === 'string' && v.length <= 32))];
  } catch {
    return [];
  }
}

export function saveAppOrder(ids) {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return;
    window.localStorage.setItem(APP_ORDER_KEY, JSON.stringify(ids));
  } catch {
    // 忽略只读或受限环境
  }
}

export function loadLivingMotion() {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return true;
    const raw = window.localStorage.getItem(LIVING_MOTION_KEY);
    if (raw === 'false' || raw === '0') return false;
    return true;
  } catch {
    return true;
  }
}

export function saveLivingMotion(enabled) {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return;
    window.localStorage.setItem(LIVING_MOTION_KEY, enabled ? 'true' : 'false');
  } catch {
    // 忽略只读或受限环境
  }
}

export function clampAppsPerPage(value) {
  const n = Number(value);
  if (!Number.isFinite(n)) return DEFAULT_APPS_PER_PAGE;
  return Math.min(Math.max(Math.round(n), MIN_APPS_PER_PAGE), MAX_APPS_PER_PAGE);
}

export function loadAppsPerPage() {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return DEFAULT_APPS_PER_PAGE;
    const raw = window.localStorage.getItem(APPS_PER_PAGE_KEY);
    if (raw === null || raw === '') return DEFAULT_APPS_PER_PAGE;
    return clampAppsPerPage(Number(raw));
  } catch {
    return DEFAULT_APPS_PER_PAGE;
  }
}

export function saveAppsPerPage(value) {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return;
    window.localStorage.setItem(APPS_PER_PAGE_KEY, String(clampAppsPerPage(value)));
  } catch {
    // 忽略只读或受限环境
  }
}

export function computeReorderEdgeDirection({ y, slotTops, slotHeights, railHeight, page, pageCount }) {
  if (!pageCount || pageCount <= 1) return 0;
  const topThreshold = (slotTops.length > 0 ? slotTops[0] : 22) - 4;
  if (page > 0 && y < topThreshold) return -1;
  const lastIdx = slotTops.length - 1;
  const lastBottom = lastIdx >= 0 ? (slotTops[lastIdx] + (slotHeights[lastIdx] ?? 58)) : (railHeight - 32);
  if (page + 1 < pageCount && y > lastBottom + 4) return 1;
  return 0;
}

export function computeCrossPageTargetIndex({ direction, page, perPage, totalCount }) {
  if (!totalCount || totalCount <= 1) return null;
  const size = clampAppsPerPage(perPage);
  if (direction < 0 && page > 0) {
    return Math.min(Math.max(page * size - 1, 0), totalCount - 1);
  }
  if (direction > 0) {
    const nextStart = (page + 1) * size;
    return nextStart < totalCount ? nextStart : null;
  }
  return null;
}

export function resolveLivingBrandMood({ entry, outerRemaining, baseMood = 'idle', celebrating = false, nowMs = Date.now() }) {
  if (!entry) return 'offline';
  const tasks = Array.isArray(entry.tasks) ? entry.tasks : [];
  const muted = entry.readMode === 'off'
    || (entry.id === 'codex' && (entry.quotaState === 'signed-out' || entry.quotaState === 'error'))
    || (entry.quotaState === 'signed-out' && entry.taskState === 'unsupported');
  if (muted) return 'offline';
  if (baseMood === 'attention' || tasks.some(task => task.state === 'attention')) return 'attention';
  if (celebrating) return 'celebrating';
  if (entry.quotaState === 'loading' || entry.quotaState === 'authorizing' || entry.taskState === 'loading') return 'thinking';
  const tel = entry.telemetry;
  const telemetryFresh = Boolean(
    tel && typeof tel.tokensPerSecond === 'number' && tel.tokensPerSecond > 0 &&
    typeof tel.updatedAtMs === 'number' && Number.isFinite(tel.updatedAtMs) &&
    (nowMs - tel.updatedAtMs) >= -5000 && (nowMs - tel.updatedAtMs) <= TELEMETRY_ACTIVE_FRESHNESS_MS
  );
  if (baseMood === 'working' || tasks.some(task => task.state === 'running') || telemetryFresh) return 'working';
  if (entry.quotaState === 'ready' && outerRemaining === 0) return 'spent';
  return 'idle';
}

export function applyAppOrder(entries, orderIds) {
  if (!Array.isArray(entries) || entries.length <= 1 || !Array.isArray(orderIds) || !orderIds.length) {
    return entries;
  }
  const rank = new Map(orderIds.map((id, i) => [id, i]));
  return [...entries].sort((a, b) => {
    const ra = rank.has(a.id) ? rank.get(a.id) : Number.MAX_SAFE_INTEGER;
    const rb = rank.has(b.id) ? rank.get(b.id) : Number.MAX_SAFE_INTEGER;
    return ra - rb;
  });
}

export function reorderAppOrder(orderIds, visibleEntries, movingId, targetVisibleIdx) {
  const visibleIds = visibleEntries.map(e => e.id);
  const from = visibleIds.indexOf(movingId);
  if (from < 0 || visibleIds.length <= 1) return orderIds;
  const clamped = Math.min(Math.max(targetVisibleIdx, 0), visibleIds.length - 1);
  if (from === clamped) return orderIds;

  const nextVisible = [...visibleIds];
  const [item] = nextVisible.splice(from, 1);
  nextVisible.splice(clamped, 0, item);

  const baseOrder = [...orderIds];
  for (const id of visibleIds) {
    if (!baseOrder.includes(id)) baseOrder.push(id);
  }
  const visSet = new Set(visibleIds);
  let cursor = 0;
  return baseOrder.map(id => (visSet.has(id) ? nextVisible[cursor++] : id));
}

export function useRailReorder({ rootRef, enabled, entries, visibleEntries, page, pageCount, perPage, slotTops, slotHeights, railHeight, onReorder, onEnterReorder }) {
  const [reorderingId, setReorderingId] = useState(null);
  const [reorderEdgeDir, setReorderEdgeDir] = useState(0);
  const stateRef = useRef({
    timer: null,
    edgeTimer: null,
    edgeDir: 0,
    lastFlipAt: 0,
    pointerId: null,
    startX: 0,
    startY: 0,
    appId: null,
    active: false,
    suppressClick: false,
  });
  const latestRef = useRef({ entries, visibleEntries, page, pageCount, perPage, slotTops, slotHeights, railHeight, onReorder, onEnterReorder });
  latestRef.current = { entries, visibleEntries, page, pageCount, perPage, slotTops, slotHeights, railHeight, onReorder, onEnterReorder };

  const clearEdgeTimer = () => {
    const s = stateRef.current;
    if (s.edgeTimer) { clearTimeout(s.edgeTimer); s.edgeTimer = null; }
    if (s.edgeDir !== 0) {
      s.edgeDir = 0;
      setReorderEdgeDir(0);
    }
  };

  const performCrossPageFlip = (direction) => {
    const s = stateRef.current;
    if (!s.active || !s.appId) return false;
    const { entries: allEntries, page: curPage, perPage: curPerPage, onReorder: reorderFn } = latestRef.current;
    const targetIdx = computeCrossPageTargetIndex({
      direction,
      page: curPage,
      perPage: curPerPage,
      totalCount: allEntries.length,
    });
    clearEdgeTimer();
    if (targetIdx === null) return false;
    s.lastFlipAt = Date.now();
    reorderFn?.(s.appId, targetIdx);
    return true;
  };

  const cancel = (commitPendingEdge = false) => {
    const s = stateRef.current;
    if (commitPendingEdge && s.active && s.edgeTimer && s.edgeDir !== 0) {
      performCrossPageFlip(s.edgeDir);
    } else {
      clearEdgeTimer();
    }
    if (s.timer) { clearTimeout(s.timer); s.timer = null; }
    if (s.active && s.pointerId !== null) {
      try { rootRef.current?.releasePointerCapture?.(s.pointerId); } catch {}
    }
    s.pointerId = null;
    s.appId = null;
    s.lastFlipAt = 0;
    if (s.active) {
      s.active = false;
      setReorderingId(null);
    }
  };

  useEffect(() => {
    if (typeof window === 'undefined') return undefined;
    const onBlur = () => cancel(false);
    window.addEventListener('blur', onBlur);
    return () => {
      cancel(false);
      window.removeEventListener('blur', onBlur);
    };
  }, []);

  return {
    reorderingId,
    reorderEdgeDir,
    isActive: () => stateRef.current.active,
    handlers: {
      onPointerDownCapture(event) {
        stateRef.current.suppressClick = false;
        if (!enabled || event.button !== 0 || !event.isPrimary) return;
        const btn = event.target?.closest?.('.pd-summary[data-application]');
        if (!btn) return;
        const appId = btn.dataset.application;
        if (!appId || latestRef.current.entries.length <= 1) return;
        cancel(false);
        const s = stateRef.current;
        s.pointerId = event.pointerId;
        s.startX = event.clientX;
        s.startY = event.clientY;
        s.appId = appId;
        s.timer = setTimeout(() => {
          s.timer = null;
          if (s.pointerId === null || s.appId !== appId) return;
          s.active = true;
          s.suppressClick = true;
          try { rootRef.current?.setPointerCapture?.(s.pointerId); } catch {}
          setReorderingId(appId);
          latestRef.current.onEnterReorder?.(appId);
        }, REORDER_HOLD_MS);
      },
      onPointerMoveCapture(event) {
        const s = stateRef.current;
        if (s.pointerId === null || event.pointerId !== s.pointerId) return;
        if (!(event.buttons & 1)) { cancel(true); return; }
        if (!s.active) {
          if (Math.hypot(event.clientX - s.startX, event.clientY - s.startY) > REORDER_MOVE_TOLERANCE) {
            cancel(false);
          }
          return;
        }
        event.stopPropagation();
        const rail = rootRef.current?.querySelector('.pd-rail');
        if (!rail) return;
        const rect = rail.getBoundingClientRect();
        const y = event.clientY - rect.top;
        const {
          slotTops: tops,
          slotHeights: heights,
          railHeight: curRailH,
          page: curPage,
          pageCount: curPageCount,
          perPage: curPerPage,
          visibleEntries: vis,
          onReorder: reorderFn,
        } = latestRef.current;

        const edgeDir = computeReorderEdgeDirection({
          y,
          slotTops: tops,
          slotHeights: heights,
          railHeight: curRailH,
          page: curPage,
          pageCount: curPageCount,
        });
        const now = Date.now();
        if (edgeDir !== 0) {
          if (now - s.lastFlipAt >= REORDER_CROSS_PAGE_COOLDOWN_MS) {
            if (s.edgeDir !== edgeDir || !s.edgeTimer) {
              clearEdgeTimer();
              s.edgeDir = edgeDir;
              setReorderEdgeDir(edgeDir);
              s.edgeTimer = setTimeout(() => {
                performCrossPageFlip(edgeDir);
              }, REORDER_EDGE_DWELL_MS);
            }
          } else {
            clearEdgeTimer();
          }
          return;
        }

        clearEdgeTimer();
        if (now - s.lastFlipAt < REORDER_POST_FLIP_SETTLE_MS) return;

        const curSlot = vis.findIndex(e => e.id === s.appId);
        if (curSlot < 0 || curSlot >= tops.length) return;
        let nextSlot = curSlot;
        if (curSlot > 0 && y < tops[curSlot - 1] + heights[curSlot - 1] * 0.5) {
          nextSlot = curSlot - 1;
        } else if (curSlot + 1 < tops.length && y > tops[curSlot + 1] + heights[curSlot + 1] * 0.5) {
          nextSlot = curSlot + 1;
        }
        if (nextSlot !== curSlot) {
          reorderFn?.(s.appId, curPage * clampAppsPerPage(curPerPage) + nextSlot);
        }
      },
      onPointerUpCapture(event) {
        if (event.pointerId === stateRef.current.pointerId) cancel(true);
      },
      onPointerCancelCapture(event) {
        if (event.pointerId === stateRef.current.pointerId) cancel(false);
      },
      onClickCapture(event) {
        if (stateRef.current.suppressClick && event.detail !== 0) {
          stateRef.current.suppressClick = false;
          event.preventDefault();
          event.stopPropagation();
        }
      },
    },
  };
}

export function resolveRailQuota(entry, pinnedGroup) {
  if (!entry || entry.quotaState !== 'ready') {
    return { outer: null, inner: null, isDual: false, activeGroup: null, availableGroups: [], isGroupPinned: false };
  }
  const windows = Array.isArray(entry.quotaWindows) && entry.quotaWindows.length
    ? entry.quotaWindows.map(w => ({
        ...w,
        group: w.group || inferGroup(w.label),
        shortTag: w.shortTag || inferShortTag(w.label),
      }))
    : (entry.remaining !== null && entry.remaining !== undefined
        ? [{ label: entry.quotaLabel ?? '周剩余额度', remaining: entry.remaining, resetLabel: entry.resetLabel ?? '', group: null, shortTag: inferShortTag(entry.quotaLabel ?? '周剩余额度') }]
        : []);

  if (!windows.length) {
    return { outer: null, inner: null, isDual: false, activeGroup: null, availableGroups: [], isGroupPinned: false };
  }

  const groups = [];
  for (const w of windows) {
    if (w.group && !groups.includes(w.group)) groups.push(w.group);
  }

  if (groups.length > 1) {
    let activeGroup = groups[0];
    let isGroupPinned = false;
    if (pinnedGroup && groups.includes(pinnedGroup)) {
      activeGroup = pinnedGroup;
      isGroupPinned = true;
    } else {
      let bestMin = Infinity;
      for (const g of groups) {
        const gMin = Math.min(...windows.filter(w => w.group === g).map(w => w.remaining));
        if (gMin < bestMin) {
          bestMin = gMin;
          activeGroup = g;
        }
      }
    }
    const gw = windows.filter(w => w.group === activeGroup);
    const outer = gw[0] ?? null;
    const inner = gw[1] ?? null;
    return { outer, inner, isDual: Boolean(outer && inner), activeGroup, availableGroups: groups, isGroupPinned };
  }

  const outer = windows[0] ?? null;
  const inner = windows[1] ?? null;
  return { outer, inner, isDual: Boolean(outer && inner), activeGroup: groups[0] ?? null, availableGroups: groups, isGroupPinned: false };
}

export function DualQuotaValue({ outer, inner }) {
  const outerVal = quotaValue(outer.remaining);
  const innerVal = quotaValue(inner.remaining);
  const innerTighter = innerVal < outerVal;
  return (
    <span className="pd-dual-values">
      <span className="pd-dual-row" data-tone={quotaTone(outerVal)} data-emphasis={!innerTighter ? 'true' : undefined}>
        <span className="pd-dual-tag">{outer.shortTag || '5h'}</span>
        <span className="pd-dual-pct">{outerVal}%</span>
      </span>
      <span className="pd-dual-row" data-tone={quotaTone(innerVal)} data-emphasis={innerTighter ? 'true' : undefined}>
        <span className="pd-dual-tag">{inner.shortTag || '周'}</span>
        <span className="pd-dual-pct">{innerVal}%</span>
      </span>
    </span>
  );
}

export function PublicQuotaCards({ selected, quotaLabel, quotaState, value, resetLabel, quotaMessage, onRetry, display, onTogglePinGroup }) {
  const windows = Array.isArray(selected.quotaWindows) ? selected.quotaWindows : [];
  if (quotaState === 'ready' && windows.length && display.availableGroups.length > 1) {
    return (
      <div className="pd-quota-groups">
        {display.availableGroups.map(groupName => {
          const gw = windows.filter(w => (w.group || inferGroup(w.label)) === groupName);
          const isSelected = display.activeGroup === groupName;
          const isPinned = isSelected && display.isGroupPinned;
          return (
            <div className="pd-quota-group" key={groupName}>
              <div className="pd-quota-group-head">
                <span className={isSelected ? 'pd-quota-group-name pd-quota-group-active' : 'pd-quota-group-name'}>{groupName}</span>
                <button
                  type="button"
                  className={isPinned ? 'pd-group-pin pd-group-pin-active' : (isSelected ? 'pd-group-pin pd-group-pin-auto' : 'pd-group-pin')}
                  onClick={() => onTogglePinGroup?.(groupName)}
                  title={isPinned ? '点击恢复自动切换最低剩余模型组' : '将此模型组固定显示在外轨双环'}
                >
                  {isPinned ? '已固定外轨' : (isSelected ? '外轨自动' : '固定到外轨')}
                </button>
              </div>
              {gw.map((win, idx) => {
                const shortLabel = win.label.startsWith(`${groupName} · `)
                  ? win.label.slice(groupName.length + 3)
                  : (win.label.startsWith(`${groupName} `) ? win.label.slice(groupName.length + 1) : win.label);
                return (
                  <div className="pd-quota-card pd-quota-extra" key={`${win.label}-${idx}`} data-tone={quotaTone(win.remaining)}>
                    <div><span>{shortLabel}</span><strong>{quotaValue(win.remaining)}%</strong></div>
                    <div className="pd-quota-track"><span style={{ width: `${win.remaining}%` }} /></div>
                    <p>{win.resetLabel}</p>
                  </div>
                );
              })}
            </div>
          );
        })}
      </div>
    );
  }

  if (quotaState === 'ready' && windows.length) {
    return (
      <>
        {windows.map((win, idx) => (
          <div className={idx === 0 ? 'pd-quota-card' : 'pd-quota-card pd-quota-extra'} key={`${win.label}-${idx}`} data-tone={quotaTone(win.remaining)}>
            <div><span>{win.label}</span><strong>{quotaValue(win.remaining)}%</strong></div>
            <div className="pd-quota-track"><span style={{ width: `${win.remaining}%` }} /></div>
            <p>{win.resetLabel}</p>
          </div>
        ))}
      </>
    );
  }

  return (
    <div className="pd-quota-card" data-tone={quotaTone(value)}>
      <div><span>{quotaLabel}</span><strong>{value === null ? '—' : `${value}%`}</strong></div>
      <div className="pd-quota-track"><span style={{ width: `${value ?? 0}%` }} /></div>
      <p>{quotaMessage[quotaState] ?? resetLabel}</p>
      {quotaState === 'error' && (!selected.canAuthorize || selected.authState === 'connected') && (
        <button type="button" className="pd-text-button" onClick={onRetry}>重新读取</button>
      )}
    </div>
  );
}

function formatTokens(count) {
  if (count >= 1000000) return `${(count / 1000000).toFixed(2)}M`;
  if (count >= 1000) return `${(count / 1000).toFixed(1)}K`;
  return String(Math.round(count));
}

function SpeedometerIcon({ active, speed }) {
  const clamped = Math.min(Math.max(speed ?? 0, 0), 130);
  const deg = active ? 155 + (clamped / 130) * 245 : 195;
  const rad = (deg * Math.PI) / 180;
  const nx = 8 + Math.cos(rad) * 4.2;
  const ny = 8 + Math.sin(rad) * 4.2;
  return (
    <svg className="pd-telemetry-icon" width="16" height="16" viewBox="0 0 16 16" aria-hidden="true">
      <circle cx="8" cy="8" r="6.6" fill="none" stroke="currentColor" strokeWidth="1.5" />
      <circle cx="8" cy="8" r="4.1" fill="none" stroke="currentColor" strokeOpacity="0.32" strokeWidth="1.3" strokeDasharray="17 26" strokeLinecap="round" transform="rotate(148 8 8)" />
      <line x1="8" y1="8" x2={nx.toFixed(2)} y2={ny.toFixed(2)} stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" />
      <circle cx="8" cy="8" r="1.3" fill="currentColor" />
    </svg>
  );
}

function SpeedSparkline({ values }) {
  if (!values || values.length < 2) return null;
  const width = 200;
  const height = 24;
  const minVal = Math.max(0, Math.min(...values) * 0.85);
  const maxVal = Math.max(minVal + 1, Math.max(...values) * 1.08);
  const stepX = width / (values.length - 1);
  const pts = values.map((v, idx) => {
    const norm = (v - minVal) / (maxVal - minVal);
    return [idx * stepX, height - 2 - norm * (height - 4)];
  });
  const line = pts.map(([x, y]) => `${x.toFixed(1)},${y.toFixed(1)}`).join(' ');
  const area = `0,${height} ${line} ${width},${height}`;
  const last = pts[pts.length - 1];
  return (
    <svg className="pd-telemetry-spark" viewBox={`0 0 ${width} ${height}`} preserveAspectRatio="none" aria-hidden="true">
      <polygon points={area} fill="rgba(0,230,140,0.14)" />
      <polyline points={line} fill="none" stroke="var(--pd-green)" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round" />
      <circle cx={last[0].toFixed(1)} cy={last[1].toFixed(1)} r="2.3" fill="var(--pd-green)" />
    </svg>
  );
}

export function PublicTelemetrySection({ appId, telemetry }) {
  const [open, setOpen] = useState(false);
  if (appId !== 'codex' && appId !== 'antigravity') return null;

  const ctxRatio = telemetry && telemetry.contextUsedTokens !== null && telemetry.contextWindowTokens
    ? Math.min(1, telemetry.contextUsedTokens / telemetry.contextWindowTokens)
    : null;
  const cacheDenom = telemetry ? (telemetry.totalInputTokens ?? telemetry.contextUsedTokens) : null;
  const cacheRatio = telemetry && telemetry.cachedInputTokens !== null && cacheDenom > 0
    ? Math.min(1, telemetry.cachedInputTokens / cacheDenom)
    : null;

  return (
    <div className="pd-telemetry" data-open={open}>
      <button type="button" className="pd-telemetry-toggle" aria-expanded={open} onClick={() => setOpen(v => !v)}>
        <span className={telemetry ? 'pd-telemetry-speed' : 'pd-telemetry-muted'}>
          <SpeedometerIcon active={Boolean(telemetry)} speed={telemetry?.tokensPerSecond} />
          <span>{telemetry ? `${telemetry.tokensPerSecond.toFixed(1)} tok/s` : '输出速率不可用'}</span>
        </span>
        <span className="pd-telemetry-right">
          {ctxRatio !== null && (
            <span className={ctxRatio >= 0.85 ? 'pd-telemetry-ctx-warn' : 'pd-telemetry-ctx'}>
              上下文 {Math.round(ctxRatio * 100)}%
            </span>
          )}
          <span className="pd-telemetry-chevron" aria-hidden="true">{open ? '▴' : '▾'}</span>
        </span>
      </button>

      {open && (
        <div className="pd-telemetry-details">
          {telemetry ? (
            <>
              <div className="pd-telemetry-grid">
                <div>
                  <span>本步输出</span>
                  <strong>{formatTokens(telemetry.lastOutputTokens)} ({telemetry.lastStepDuration.toFixed(1)}s)</strong>
                </div>
                <div>
                  <span>均值</span>
                  <strong>{(telemetry.averageTokensPerSecond ?? telemetry.tokensPerSecond).toFixed(1)}</strong>
                </div>
                <div>
                  <span>峰值</span>
                  <strong>{(telemetry.peakTokensPerSecond ?? telemetry.tokensPerSecond).toFixed(1)}</strong>
                </div>
              </div>
              <SpeedSparkline values={telemetry.recentSpeeds} />
              {ctxRatio !== null && (
                <div className="pd-telemetry-bar">
                  <div>
                    <span>上下文占用</span>
                    <strong>{formatTokens(telemetry.contextUsedTokens)} / {formatTokens(telemetry.contextWindowTokens)}</strong>
                  </div>
                  <div className="pd-quota-track">
                    <span style={{
                      width: `${Math.max(2, Math.round(ctxRatio * 100))}%`,
                      background: ctxRatio >= 0.9 ? 'var(--pd-red)' : ctxRatio >= 0.75 ? 'var(--pd-amber)' : 'var(--pd-green)',
                    }} />
                  </div>
                </div>
              )}
              {cacheRatio !== null && (
                <div className="pd-telemetry-row">
                  <span>缓存命中</span>
                  <strong>{(cacheRatio * 100).toFixed(1)}% ({formatTokens(telemetry.cachedInputTokens)}/{formatTokens(cacheDenom)})</strong>
                </div>
              )}
            </>
          ) : (
            <p className="pd-empty">完成一次模型输出后显示最近一次单步 tok/s、上下文占比与缓存命中。</p>
          )}
        </div>
      )}
    </div>
  );
}
