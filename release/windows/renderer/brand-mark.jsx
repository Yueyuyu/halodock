import { useEffect, useRef } from 'react';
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
  const effectiveMood = celebrating && !['attention', 'spent', 'offline'].includes(mood) ? 'celebrating' : (mood === 'happy' ? 'celebrating' : mood === 'loading' ? 'thinking' : mood);
  const animated = Boolean(motionEnabled) && !['offline', 'idle', 'spent'].includes(effectiveMood);
  const tps = typeof speedTps === 'number' && Number.isFinite(speedTps) ? Math.max(0, Math.min(speedTps, 260)) : 60;
  const energy = Math.min(2.2, 0.78 + tps / 95);

  const mark = useRef(null);
  // Keep the CSS timeline fixed. updatePlaybackRate preserves each running phase.
  useEffect(() => {
    if (!animated || effectiveMood !== 'working' || !mark.current?.getAnimations) return;
    const rates = {
      'pd-spin': 4 * (appId === 'claude' ? 26 + tps * 0.42 : 48 + tps * 0.95) / 360,
      'pd-ag-work': 1.85 / Math.max(0.75, 1.85 / energy),
      'pd-comet-orbit': 2 * (2.6 + tps / 95) / 6.283,
      'pd-spark-out': energy, 'pd-spark-rise': energy,
    };
    const animations = mark.current.getAnimations({ subtree: true })
      .filter(anim => Object.hasOwn(rates, anim.animationName) && anim.updatePlaybackRate)
      .map(anim => ({ anim, from: anim.playbackRate, to: rates[anim.animationName] }));
    if (!animations.length) return;
    const start = performance.now();
    let frame;
    function smooth(now) {
      const t = Math.min(1, Math.max(0, (now - start) / 180));
      animations.forEach(({anim, from, to}) => anim.updatePlaybackRate(from + (to - from) * t * (2 - t)));
      if (t < 1) frame = requestAnimationFrame(smooth);
    }
    frame = requestAnimationFrame(smooth);
    return () => cancelAnimationFrame(frame);
  }, [appId, animated, effectiveMood, tps, energy]);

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
    ref={mark}
    className="pd-bot pd-living-mark"
    data-source="pulse-brand"
    data-app={appId}
    data-living-mood={effectiveMood}
    data-motion={animated ? 'true' : 'false'}
    style={{
      '--pd-spin-dur': '4s',
      '--pd-float-dur': '1.85s',
      '--pd-comet-dur': effectiveMood === 'celebrating' ? '1.4s' : '2s',
      '--pd-spark-dur': '1.25s',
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
