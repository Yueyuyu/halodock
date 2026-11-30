import openai from '../assets/openai.svg';
import './bot-mark.css';

// 原创 MIT 活体品牌图腾组件（方案 1）：保留公开品牌矢量，按各家几何特征驱动纯 CSS 物理动效，无任何第三方私密资产或本地加载器。
export function BotMark({
  appId = 'codex',
  mood = 'idle',
  speedTps = null,
  motionEnabled = true,
  celebrating = false,
  brandIcon = openai,
  brandLabel = '?',
}) {
  const effectiveMood = celebrating && mood !== 'attention' ? 'celebrating' : (mood === 'happy' ? 'celebrating' : mood === 'loading' ? 'thinking' : mood);
  const animated = Boolean(motionEnabled) && effectiveMood !== 'offline';
  const tps = typeof speedTps === 'number' && Number.isFinite(speedTps) ? Math.max(0, Math.min(speedTps, 260)) : 60;
  const energy = Math.min(2.2, 0.78 + tps / 95);

  const spinDur = appId === 'codex'
    ? (effectiveMood === 'working' ? `${(360 / (48 + tps * 0.95)).toFixed(2)}s` : '36s')
    : appId === 'claude'
      ? (effectiveMood === 'working' ? `${(360 / (26 + tps * 0.42)).toFixed(2)}s` : '48s')
      : '4s';
  const floatDur = effectiveMood === 'working' ? `${Math.max(0.75, 1.85 / energy).toFixed(2)}s` : '3.1s';
  const cometDur = effectiveMood === 'working'
    ? `${(6.283 / (2.6 + tps / 95)).toFixed(2)}s`
    : effectiveMood === 'celebrating' ? '1.4s' : '5.7s';
  const sparkDur = `${Math.max(0.55, 1.25 / energy).toFixed(2)}s`;

  const showSparks = animated && effectiveMood === 'working' && (
    (appId === 'codex' && tps >= 60) ||
    (appId === 'antigravity' && tps >= 40) ||
    appId === 'claude' || appId === 'cursor' || appId === 'kimi' ||
    appId === 'zcode' || appId === 'doubao-work' || appId === 'workbuddy'
  );
  const showComet = animated && appId === 'grok-bot' && (effectiveMood === 'working' || effectiveMood === 'idle' || effectiveMood === 'celebrating');
  const showThinkingDots = effectiveMood === 'thinking';
  const showCelebrationStars = animated && effectiveMood === 'celebrating';
  const showThrust = animated && appId === 'antigravity' && effectiveMood === 'working' && tps > 20;
  const showAttentionBloom = animated && effectiveMood === 'attention';

  return <span
    className="pd-bot pd-living-mark"
    data-source="pulse-brand"
    data-app={appId}
    data-living-mood={effectiveMood}
    data-motion={animated ? 'true' : 'false'}
    style={{
      '--pd-spin-dur': spinDur,
      '--pd-float-dur': floatDur,
      '--pd-comet-dur': cometDur,
      '--pd-spark-dur': sparkDur,
    }}
    aria-hidden="true"
  >
    {showAttentionBloom && <span className="pd-living-bloom" />}
    {showThrust && <span className="pd-living-thrust" />}
    {showSparks && <span className={`pd-living-sparks ${appId === 'antigravity' ? 'pd-sparks-rise' : appId === 'claude' ? 'pd-sparks-warm' : 'pd-sparks-radial'}`}>
      <i /><i /><i />
    </span>}
    {showCelebrationStars && <span className="pd-living-stars">
      <i /><i /><i /><i /><i /><i />
    </span>}
    <span className="pd-living-glyph">
      {brandIcon ? <img className="pd-brand" src={brandIcon} alt="" /> : <span className="pd-brand-label">{brandLabel}</span>}
    </span>
    {showComet && <span className="pd-living-comet"><i /></span>}
    {showThinkingDots && <span className="pd-living-dots"><i /><i /><i /></span>}
  </span>;
}
