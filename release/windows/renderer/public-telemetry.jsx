import { useState } from 'react';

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
  };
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
