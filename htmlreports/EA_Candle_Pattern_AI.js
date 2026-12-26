"use strict";

const fs = require("node:fs");
const path = require("node:path");

const GST_OFFSET_SEC = 4 * 3600;
const ROUND = (x, d = 2) => Number.isFinite(x) ? Number(x.toFixed(d)) : 0;

// 8 strategies ALREADY integrated into V_EMAMULTIPLE_SMALL_LOTS.mq4 (V_Small_AIPatternEngine.mqh, LIVE 7098-7100)
const AI_PATTERNS = [
  {
    id: "AIPAT_M15_PB_SELL",
    eaTag: "AIPAT_M15_PB_S",
    eaStatus: "INTEGRATED",
    name: "M15 Bearish 2-Bar Pullback Resume",
    tf: 15, dir: -1, kind: "TREND",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 4,
    rule: "M15 EMA20 < EMA60 < EMA200, 2 green pullback bars -> red resume bar (Body >= 55%) -> SELL."
  },
  {
    id: "AIPAT_M15_FU_IMP_BUY",
    eaTag: "AIPAT_M15_FU_B",
    eaStatus: "INTEGRATED",
    name: "M15 Bullish 2-Bar Confirmed Impulse",
    tf: 15, dir: 1, kind: "IMPULSE",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 3,
    rule: "M15 Bar 1 green exp (>=1.5x ATR, Body >= 60%) + Bar 2 green follow-up (Body >= 55%, Close > Bar 1 High) -> BUY."
  },
  {
    id: "AIPAT_M15_NY_BRK20_FADE",
    eaTag: "AIPAT_M15_NYF_S",
    eaStatus: "INTEGRATED",
    name: "M15 NY 20-Bar High Breakout Fade",
    tf: 15, dir: -1, kind: "FADE",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 4,
    rule: "M15 14:00-21:59 GST, close > 20-bar High (>=1.2x ATR, Body >= 60%) -> SELL fade."
  },
  {
    id: "AIPAT_M15_ASIA_EXP_BUY",
    eaTag: "AIPAT_M15_ASX_B",
    eaStatus: "INTEGRATED",
    name: "M15 Asia Bullish Expansion",
    tf: 15, dir: 1, kind: "IMPULSE",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 3,
    rule: "M15 00:00-07:59 GST, strong green expansion (>=1.8x ATR, Body >= 65%) -> BUY."
  },
  {
    id: "AIPAT_M1_ASIA_UP_FADE",
    eaTag: "AIPAT_M1_ASF_S",
    eaStatus: "INTEGRATED",
    name: "M1 Asia Uptrend Spike Fade",
    tf: 1, dir: -1, kind: "FADE",
    tpRaw: 400, slRaw: 200, maxHoldMin: 120, cooldownBars: 15,
    rule: "M1 00:00-07:59 GST, uptrend (EMA20>100>300 & C>EMA20), green bar (1.5-2.5x ATR, Body >= 65%) -> SELL fade."
  },
  {
    id: "AIPAT_M5_NY_HHMM_SELL",
    eaTag: "AIPAT_M5_NYH_S",
    eaStatus: "INTEGRATED",
    name: "M5 NY :00 / :30 Bearish Impulse",
    tf: 5, dir: -1, kind: "TIMING",
    tpRaw: 600, slRaw: 300, maxHoldMin: 360, cooldownBars: 3,
    rule: "M5 16:00-21:59 GST on exact :00 or :30 bar, red expansion (>=1.4x ATR, Body >= 65%) -> SELL."
  },
  {
    id: "AIPAT_M5_FAIL_IMP_SELL",
    eaTag: "AIPAT_M5_FIM_S",
    eaStatus: "INTEGRATED",
    name: "M5 Failed Bullish Impulse Reversal",
    tf: 5, dir: -1, kind: "REVERSAL",
    tpRaw: 600, slRaw: 300, maxHoldMin: 360, cooldownBars: 3,
    rule: "M5 Bar 1 green impulse (>=1.8x ATR, Body >= 60%), Bar 2 reverses red (Body >= 50%, Close < mid) -> SELL."
  },
  {
    id: "AIPAT_M1_RAW300_BUY",
    eaTag: "AIPAT_M1_R300_B",
    eaStatus: "INTEGRATED",
    name: "M1 Raw $300+ Bullish Breakout",
    tf: 1, dir: 1, kind: "SPIKE",
    tpRaw: 500, slRaw: 250, maxHoldMin: 180, cooldownBars: 20,
    rule: "M1 any bar with High-Low range >= $300 closing bullish -> BUY."
  },
  {
    id: "IDEA_M15_NY_EXP_S",
    eaTag: "AIPAT_M15_NYX_S",
    eaStatus: "INTEGRATED",
    name: "M15 NY Bearish Expansion",
    tf: 15, dir: -1, kind: "IMPULSE",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 3,
    rule: "M15 14:00-21:59 GST, strong red expansion (>=1.8x ATR, Body >= 65%) -> SELL."
  },
  {
    id: "IDEA_M5_LDN_BRK20_SELL",
    eaTag: "AIPAT_M5_LBR_S",
    eaStatus: "INTEGRATED",
    name: "M5 London 20-Bar Low Breakdown",
    tf: 5, dir: -1, kind: "BREAKOUT",
    tpRaw: 600, slRaw: 300, maxHoldMin: 360, cooldownBars: 4,
    rule: "M5 08:00-13:59 GST, close < 20-bar Low (>=1.2x ATR, Body >= 60%) -> SELL breakdown."
  },
  {
    id: "IDEA_M15_ASIA_EXP_S",
    eaTag: "AIPAT_M15_ASX_S",
    eaStatus: "INTEGRATED",
    name: "M15 Asia Bearish Expansion",
    tf: 15, dir: -1, kind: "IMPULSE",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 3,
    rule: "M15 00:00-07:59 GST, strong red expansion (>=1.8x ATR, Body >= 65%) -> SELL."
  },
  {
    id: "IDEA_M1_ASIA_DN_BFADE_S",
    eaTag: "AIPAT_M1_ADF_S",
    eaStatus: "INTEGRATED",
    name: "M1 Asia Downtrend Bounce Fade",
    tf: 1, dir: -1, kind: "FADE",
    tpRaw: 400, slRaw: 200, maxHoldMin: 120, cooldownBars: 15,
    rule: "M1 00:00-07:59 GST, downtrend (EMA20<100<300), weak green bounce (1.5-2.5x ATR, Body 30-65%) -> SELL."
  }
];

// 9 NEW Virtual AI Suggestion candidates (NOT YET in EA — evaluated virtually so user decides what to integrate!)
const AI_SUGGESTIONS = [
  {
    id: "IDEA_M5_ASIA_FAIL_IMP_S",
    eaTag: "",
    eaStatus: "SUGGESTION",
    name: "M5 Asia Failed Bull Impulse",
    tf: 5, dir: -1, kind: "REVERSAL",
    tpRaw: 600, slRaw: 300, maxHoldMin: 360, cooldownBars: 3,
    rule: "M5 00:00-07:59 GST, Bar 1 green (>=1.8x ATR, Body >= 60%), Bar 2 red close < Bar 1 midpoint -> SELL."
  },
  {
    id: "IDEA_M5_NY_FAIL_IMP_B",
    eaTag: "",
    eaStatus: "SUGGESTION",
    name: "M5 NY Failed Bear Impulse",
    tf: 5, dir: 1, kind: "REVERSAL",
    tpRaw: 600, slRaw: 300, maxHoldMin: 360, cooldownBars: 3,
    rule: "M5 14:00-21:59 GST, Bar 1 red (>=1.8x ATR, Body >= 60%), Bar 2 green close > Bar 1 midpoint -> BUY."
  },
  {
    id: "IDEA_M15_LDN_BRK20_FADE_S",
    eaTag: "",
    eaStatus: "SUGGESTION",
    name: "M15 London 20-Bar High Fade",
    tf: 15, dir: -1, kind: "FADE",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 4,
    rule: "M15 08:00-13:59 GST, close > 20-bar High (>=1.2x ATR, Body >= 60%) -> SELL fakeout fade."
  },
  {
    id: "IDEA_M5_LATE_BRK20_FADE_S",
    eaTag: "",
    eaStatus: "SUGGESTION",
    name: "M5 Late-Night High Breakout Fade",
    tf: 5, dir: -1, kind: "FADE",
    tpRaw: 600, slRaw: 300, maxHoldMin: 360, cooldownBars: 4,
    rule: "M5 22:00-23:59 GST, close > 20-bar High (>=1.2x ATR, Body >= 60%) -> SELL fade."
  },
  {
    id: "IDEA_M1_LATE_DN_FADE_B",
    eaTag: "",
    eaStatus: "SUGGESTION",
    name: "M1 Late-Night Downtrend Spike Fade",
    tf: 1, dir: 1, kind: "FADE",
    tpRaw: 400, slRaw: 200, maxHoldMin: 120, cooldownBars: 15,
    rule: "M1 22:00-23:59 GST, downtrend (EMA20<100<300 & C<EMA20), big red bar (1.5-2.5x ATR, Body >= 65%) -> BUY fade."
  }
];

const ALL_STRATEGIES = [...AI_PATTERNS, ...AI_SUGGESTIONS];

function fmtGst(sec) {
  if (!Number.isFinite(sec) || sec <= 0) return "";
  return new Date((sec + GST_OFFSET_SEC) * 1000).toISOString().slice(0, 19).replace("T", " ");
}

function fmtSrv(sec) {
  if (!Number.isFinite(sec) || sec <= 0) return "";
  return new Date(sec * 1000).toISOString().slice(0, 19).replace("T", " ");
}

const hstCache = { key: "", m1: null, m5: null, m15: null, m1Ind: null, m5Ind: null, m15Ind: null, source: "" };

function findBestM1Hst(terminalRoot, symbol = "BTCUSDm") {
  const historyRoot = path.join(terminalRoot, "history");
  const symLower = String(symbol || "BTCUSDm").toLowerCase();
  let dirs = [];
  try { dirs = fs.readdirSync(historyRoot, { withFileTypes: true }); } catch { return null; }
  const cands = [];
  for (const d of dirs) {
    if (!d.isDirectory()) continue;
    const srvDir = path.join(historyRoot, d.name);
    let files = [];
    try { files = fs.readdirSync(srvDir); } catch { continue; }
    for (const f of files) {
      if (!f.toLowerCase().endsWith(".hst")) continue;
      const base = f.slice(0, -4);
      const m = base.match(/^(.*?)(\d+)$/);
      if (!m) continue;
      const fSym = m[1].toLowerCase();
      if (Number(m[2]) !== 1) continue;
      if (fSym !== symLower && fSym !== symLower + "m") continue;
      const fullPath = path.join(srvDir, f);
      try {
        const st = fs.statSync(fullPath);
        if (st.size < 208) continue;
        cands.push({ fullPath, source: `${d.name}/${f}`, size: st.size, mtimeMs: st.mtimeMs, isTrial: d.name.toLowerCase().includes("trial15") ? 1 : 0 });
      } catch { /* skip */ }
    }
  }
  if (!cands.length) return null;
  cands.sort((a, b) => (b.size - a.size) || (b.isTrial - a.isTrial) || (b.mtimeMs - a.mtimeMs));
  return cands[0];
}

function loadM1AndDerived(terminalRoot, symbol = "BTCUSDm") {
  const pick = findBestM1Hst(terminalRoot, symbol);
  if (!pick) return null;
  const key = `${pick.fullPath}|${pick.size}|${pick.mtimeMs}`;
  if (hstCache.key === key && hstCache.m1) return hstCache;

  const buf = fs.readFileSync(pick.fullPath);
  const ver = buf.readInt32LE(0);
  const barSize = ver === 401 ? 60 : 44;
  const count = Math.floor((buf.length - 148) / barSize);
  const t = [], o = [], h = [], l = [], c = [], v = [];
  for (let i = 0; i < count; i++) {
    const off = 148 + i * barSize;
    const ti = ver === 401 ? Number(buf.readBigInt64LE(off)) : buf.readInt32LE(off);
    const oi = buf.readDoubleLE(off + (ver === 401 ? 8 : 4));
    const hi = buf.readDoubleLE(off + (ver === 401 ? 16 : 20));
    const li = buf.readDoubleLE(off + (ver === 401 ? 24 : 12));
    const ci = buf.readDoubleLE(off + (ver === 401 ? 32 : 28));
    const vi = ver === 401 ? Number(buf.readBigInt64LE(off + 40)) : buf.readDoubleLE(off + 36);
    if (!Number.isFinite(ti) || oi <= 0 || hi < li) continue;
    t.push(ti); o.push(oi); h.push(hi); l.push(li); c.push(ci); v.push(vi);
  }
  const m1 = { tfMin: 1, count: t.length, t, o, h, l, c, v, m1Start: null };

  const aggregate = (tfMin) => {
    const bSec = tfMin * 60;
    const at = [], ao = [], ah = [], al = [], ac = [], av = [], m1Start = [];
    for (let i = 0; i < m1.count; i++) {
      const bt = Math.floor(m1.t[i] / bSec) * bSec;
      const last = at.length - 1;
      if (last >= 0 && at[last] === bt) {
        if (m1.h[i] > ah[last]) ah[last] = m1.h[i];
        if (m1.l[i] < al[last]) al[last] = m1.l[i];
        ac[last] = m1.c[i];
        av[last] += m1.v[i];
      } else {
        at.push(bt); ao.push(m1.o[i]); ah.push(m1.h[i]); al.push(m1.l[i]); ac.push(m1.c[i]); av.push(m1.v[i]); m1Start.push(i);
      }
    }
    return { tfMin, count: at.length, t: at, o: ao, h: ah, l: al, c: ac, v: av, m1Start };
  };

  const buildInd = (bars, pFast, pMid, pSlow) => {
    const n = bars.count;
    const rng = new Float64Array(n), body = new Float64Array(n), dir = new Int8Array(n), atr20 = new Float64Array(n);
    const eF = new Float64Array(n), eM = new Float64Array(n), eS = new Float64Array(n);
    const kF = 2 / (pFast + 1), kM = 2 / (pMid + 1), kS = 2 / (pSlow + 1);
    let s = 0, aF = bars.c[0] || 0, aM = aF, aS = aF;
    for (let i = 0; i < n; i++) {
      rng[i] = bars.h[i] - bars.l[i];
      body[i] = Math.abs(bars.c[i] - bars.o[i]);
      dir[i] = bars.c[i] > bars.o[i] ? 1 : (bars.c[i] < bars.o[i] ? -1 : 0);
      s += rng[i];
      if (i >= 20) s -= rng[i - 20];
      atr20[i] = s / Math.min(20, i + 1);
      aF = bars.c[i] * kF + aF * (1 - kF);
      aM = bars.c[i] * kM + aM * (1 - kM);
      aS = bars.c[i] * kS + aS * (1 - kS);
      eF[i] = aF; eM[i] = aM; eS[i] = aS;
    }
    return { rng, body, dir, atr20, eF, eM, eS };
  };

  const m5 = aggregate(5);
  const m15 = aggregate(15);
  hstCache.key = key;
  hstCache.source = pick.source;
  hstCache.m1 = m1;
  hstCache.m5 = m5;
  hstCache.m15 = m15;
  hstCache.m1Ind = buildInd(m1, 20, 100, 300);
  hstCache.m5Ind = buildInd(m5, 20, 60, 200);
  hstCache.m15Ind = buildInd(m15, 20, 60, 200);
  return hstCache;
}

// Conservative M1 barrier replay (same-bar tie = SL HIT / LOSS)
function simTradeOnM1(m1, entryIdx, dir, tpRaw, slRaw, maxHoldMin, spreadRaw, lotScale) {
  const n = m1.count;
  const entry = m1.o[entryIdx];
  const isBuy = dir === 1;
  const tpPx = isBuy ? entry + spreadRaw + tpRaw : entry - spreadRaw - tpRaw;
  const slPx = isBuy ? entry + spreadRaw - slRaw : entry - spreadRaw + slRaw;
  const endIdx = Math.min(n - 1, entryIdx + maxHoldMin);
  const openSec = m1.t[entryIdx];

  for (let i = entryIdx; i <= endIdx; i++) {
    if (isBuy) {
      if (m1.l[i] <= slPx) return { status: "SL_HIT", exitIdx: i, closeSec: m1.t[i], closePx: slPx, rawPnl: -slRaw, pnlUSD: ROUND(-slRaw * lotScale), entryPx: entry, tpPx, slPx, openSec };
      if (m1.h[i] >= tpPx) return { status: "TP_HIT", exitIdx: i, closeSec: m1.t[i], closePx: tpPx, rawPnl: tpRaw, pnlUSD: ROUND(tpRaw * lotScale), entryPx: entry, tpPx, slPx, openSec };
    } else {
      if (m1.h[i] >= slPx) return { status: "SL_HIT", exitIdx: i, closeSec: m1.t[i], closePx: slPx, rawPnl: -slRaw, pnlUSD: ROUND(-slRaw * lotScale), entryPx: entry, tpPx, slPx, openSec };
      if (m1.l[i] <= tpPx) return { status: "TP_HIT", exitIdx: i, closeSec: m1.t[i], closePx: tpPx, rawPnl: tpRaw, pnlUSD: ROUND(tpRaw * lotScale), entryPx: entry, tpPx, slPx, openSec };
    }
  }
  const cl = m1.c[endIdx];
  const rawPnl = isBuy ? (cl - entry - spreadRaw) : (entry - cl - spreadRaw);
  const stillOpen = (entryIdx + maxHoldMin) >= n;
  return { status: stillOpen ? "OPEN" : "TIME_EXIT", exitIdx: endIdx, closeSec: m1.t[endIdx], closePx: cl, rawPnl, pnlUSD: ROUND(rawPnl * lotScale), entryPx: entry, tpPx, slPx, openSec };
}

function parseIsoDateToSec(dateStr, isEnd = false) {
  if (!dateStr) return 0;
  const m = String(dateStr).trim().match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (!m) return 0;
  return Math.floor(Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), isEnd ? 23 : 0, isEnd ? 59 : 0, isEnd ? 59 : 0) / 1000);
}

function checkStrategyMatch(pat, bars, ind, i, r0, br0, d0, rel0, a, hG, minG) {
  const id = pat.id;
  const r1 = ind.rng[i - 1], b1 = ind.body[i - 1];
  const br1 = r1 > 0 ? b1 / r1 : 0;
  const hhmm = `${String(hG).padStart(2, "0")}:${String(minG).padStart(2, "0")}`;

  // --- INTEGRATED EA STRATEGIES (LIVE 7098-7100) ---
  if (id === "AIPAT_M15_PB_SELL") {
    if (ind.eF[i] < ind.eM[i] && ind.eM[i] < ind.eS[i] && ind.dir[i - 2] === 1 && ind.dir[i - 1] === 1 && d0 === -1 && br0 >= 0.55) {
      return `M15 EMA20<60<200 | 2 green -> red Rng=$${ROUND(r0, 0)} (${ROUND(rel0, 1)}x ATR), Body=${ROUND(br0 * 100, 0)}%`;
    }
  } else if (id === "AIPAT_M15_FU_IMP_BUY") {
    if ((r1 / a) >= 1.5 && br1 >= 0.60 && ind.dir[i - 1] === 1 && d0 === 1 && br0 >= 0.55 && bars.c[i] > bars.h[i - 1]) {
      return `M15 Bar1 ${ROUND(r1 / a, 1)}x ATR -> Bar2 close>${ROUND(bars.h[i - 1], 1)} (Body=${ROUND(br0 * 100, 0)}%)`;
    }
  } else if (id === "AIPAT_M15_NY_BRK20_FADE" || id === "IDEA_M15_LDN_BRK20_FADE_S" || id === "IDEA_M5_LATE_BRK20_FADE_S") {
    const inSess = id === "AIPAT_M15_NY_BRK20_FADE" ? (hG >= 14 && hG <= 21) : (id === "IDEA_M15_LDN_BRK20_FADE_S" ? (hG >= 8 && hG <= 13) : (hG >= 22));
    if (inSess && rel0 >= 1.2 && br0 >= 0.60) {
      let hi20 = -1;
      for (let k = i - 20; k < i; k++) if (bars.h[k] > hi20) hi20 = bars.h[k];
      if (hi20 > 0 && bars.c[i] > hi20) {
        return `${hhmm} GST | Broke 20-bar Hi $${ROUND(hi20, 1)} (${ROUND(rel0, 1)}x ATR, Body=${ROUND(br0 * 100, 0)}%) -> Fade SELL`;
      }
    }
  } else if (id === "AIPAT_M15_ASIA_EXP_BUY") {
    if (hG < 8 && rel0 >= 1.8 && br0 >= 0.65 && d0 === 1) {
      return `Asia ${hhmm} GST | Bull Exp Rng=$${ROUND(r0, 0)} (${ROUND(rel0, 1)}x ATR), Body=${ROUND(br0 * 100, 0)}%`;
    }
  } else if (id === "AIPAT_M1_ASIA_UP_FADE") {
    const up = ind.eF[i] > ind.eM[i] && ind.eM[i] > ind.eS[i] && bars.c[i] > ind.eF[i];
    if (hG < 8 && up && rel0 >= 1.5 && rel0 < 2.5 && br0 >= 0.65 && d0 === 1) {
      return `Asia Up ${hhmm} GST | Green spike ${ROUND(rel0, 1)}x ATR, Body=${ROUND(br0 * 100, 0)}% -> Fade SELL`;
    }
  } else if (id === "AIPAT_M5_NY_HHMM_SELL") {
    if (hG >= 16 && hG <= 21 && (minG === 0 || minG === 30) && rel0 >= 1.4 && br0 >= 0.65 && d0 === -1) {
      return `NY ${hhmm} GST exact bar | Bear Exp ${ROUND(rel0, 1)}x ATR, Body=${ROUND(br0 * 100, 0)}%`;
    }
  } else if (id === "AIPAT_M5_FAIL_IMP_SELL" || id === "IDEA_M5_ASIA_FAIL_IMP_S") {
    const inSess = id === "IDEA_M5_ASIA_FAIL_IMP_S" ? (hG < 8) : true;
    const mid1 = (bars.o[i - 1] + bars.c[i - 1]) / 2;
    if (inSess && (r1 / a) >= 1.8 && br1 >= 0.60 && ind.dir[i - 1] === 1 && d0 === -1 && br0 >= 0.50 && bars.c[i] < mid1) {
      return `${hhmm} GST | Bar1 bull ${ROUND(r1 / a, 1)}x ATR -> Bar2 red C<mid $${ROUND(mid1, 1)}`;
    }
  } else if (id === "AIPAT_M1_RAW300_BUY") {
    if (r0 >= 300 && d0 === 1) {
      return `M1 Bull Spike Rng=$${ROUND(r0, 0)} (>= $300 raw), Body=${ROUND(br0 * 100, 0)}%`;
    }
  }
  // --- VIRTUAL AI SUGGESTION CANDIDATES ---
  else if (id === "IDEA_M5_NY_FAIL_IMP_B") {
    const mid1 = (bars.o[i - 1] + bars.c[i - 1]) / 2;
    if (hG >= 14 && hG <= 21 && (r1 / a) >= 1.8 && br1 >= 0.60 && ind.dir[i - 1] === -1 && d0 === 1 && br0 >= 0.50 && bars.c[i] > mid1) {
      return `NY ${hhmm} GST | Bar1 bear ${ROUND(r1 / a, 1)}x ATR -> Bar2 green C>mid $${ROUND(mid1, 1)}`;
    }
  } else if (id === "IDEA_M1_LATE_DN_FADE_B") {
    const dn = ind.eF[i] < ind.eM[i] && ind.eM[i] < ind.eS[i] && bars.c[i] < ind.eF[i];
    if (hG >= 22 && dn && rel0 >= 1.5 && rel0 < 2.5 && br0 >= 0.65 && d0 === -1) {
      return `Late ${hhmm} GST | Red spike in downtrend ${ROUND(rel0, 1)}x ATR -> Fade BUY`;
    }
  } else if (id === "IDEA_M5_LDN_BRK20_SELL") {
    if (hG >= 8 && hG <= 13 && rel0 >= 1.2 && br0 >= 0.60) {
      let lo20 = 1e18;
      for (let k = i - 20; k < i; k++) if (bars.l[k] < lo20) lo20 = bars.l[k];
      if (lo20 < 1e17 && bars.c[i] < lo20) {
        return `LDN ${hhmm} GST | Broke 20-bar Low $${ROUND(lo20, 1)} (${ROUND(rel0, 1)}x ATR, Body=${ROUND(br0 * 100, 0)}%)`;
      }
    }
  } else if (id === "IDEA_M1_ASIA_DN_BFADE_S") {
    const dn = ind.eF[i] < ind.eM[i] && ind.eM[i] < ind.eS[i] && bars.c[i] < ind.eF[i];
    if (hG < 8 && dn && rel0 >= 1.5 && rel0 < 2.5 && br0 >= 0.30 && br0 < 0.65 && d0 === 1) {
      return `Asia Dn ${hhmm} GST | Weak bull bounce ${ROUND(rel0, 1)}x ATR, Body=${ROUND(br0 * 100, 0)}% -> SELL`;
    }
  } else if (id === "IDEA_M15_ASIA_EXP_S") {
    if (hG < 8 && rel0 >= 1.8 && br0 >= 0.65 && d0 === -1) {
      return `Asia ${hhmm} GST | Bear Exp Rng=$${ROUND(r0, 0)} (${ROUND(rel0, 1)}x ATR), Body=${ROUND(br0 * 100, 0)}%`;
    }
  } else if (id === "IDEA_M15_NY_EXP_S") {
    if (hG >= 14 && hG <= 21 && rel0 >= 1.8 && br0 >= 0.65 && d0 === -1) {
      return `NY ${hhmm} GST | Bear Exp Rng=$${ROUND(r0, 0)} (${ROUND(rel0, 1)}x ATR), Body=${ROUND(br0 * 100, 0)}%`;
    }
  }
  return "";
}

function runAiPatternLab({
  terminalRoot,
  symbol = "BTCUSDm",
  dateFrom = "",
  dateTo = "",
  tz = "gst",
  fullHistory = false,
  lot = 0.01,
  spreadRaw = 20,
  singlePosPerPattern = true,
  enabledIds = null,
  maxTradesReturned = 1500
}) {
  const data = loadM1AndDerived(terminalRoot, symbol);
  if (!data || !data.m1 || data.m1.count < 350) {
    return { available: false, reason: `No usable M1 .hst candle file found for ${symbol}.` };
  }

  const { m1, m5, m15, m1Ind, m5Ind, m15Ind, source } = data;
  const safeLot = Math.max(0.01, Math.min(1.0, Number(lot) || 0.01));
  const safeSpread = Math.max(0, Math.min(300, Number.isFinite(Number(spreadRaw)) ? Number(spreadRaw) : 20));
  const lotScale = safeLot * 1.0;

  let fromSec = 0, toSec = 0;
  if (!fullHistory) {
    const off = tz === "server" ? 0 : GST_OFFSET_SEC;
    if (dateFrom) fromSec = Math.max(0, parseIsoDateToSec(dateFrom, false) - off);
    if (dateTo) toSec = Math.max(0, parseIsoDateToSec(dateTo, true) - off);
  }
  const effFrom = fromSec > 0 ? fromSec : m1.t[0];
  const effTo = toSec > 0 ? toSec : m1.t[m1.count - 1];
  const splitSec = m1.t[Math.floor(m1.count * 0.65)];

  const enabledSet = Array.isArray(enabledIds) && enabledIds.length ? new Set(enabledIds) : null;
  const integrated = [];
  const suggestions = [];
  const allTrades = [];

  for (const pat of ALL_STRATEGIES) {
    const bars = pat.tf === 1 ? m1 : (pat.tf === 5 ? m5 : m15);
    const ind = pat.tf === 1 ? m1Ind : (pat.tf === 5 ? m5Ind : m15Ind);
    const startI = pat.tf === 1 ? 300 : 200;
    let lastSignalBar = -9999;
    let lastExitM1Idx = -1;

    let trades = 0, wins = 0, losses = 0, timeouts = 0, openCnt = 0;
    let net = 0, gp = 0, gl = 0, peak = 0, maxDd = 0, holdSum = 0;
    let trN = 0, trW = 0, trGP = 0, trGL = 0, trNet = 0;
    let teN = 0, teW = 0, teGP = 0, teGL = 0, teNet = 0;
    const months = new Map();
    const stratTrades = [];

    for (let i = startI; i < bars.count - 1; i++) {
      const nextBarSec = bars.t[i + 1];
      if (nextBarSec < effFrom) continue;
      if (nextBarSec > effTo) break;
      if (i - lastSignalBar < pat.cooldownBars) continue;

      const r0 = ind.rng[i];
      if (r0 <= 0) continue;
      const br0 = ind.body[i] / r0;
      const d0 = ind.dir[i];
      const a = Math.max(pat.tf === 1 ? 10 : 20, ind.atr20[i - 1]);
      const rel0 = r0 / a;
      const dtGst = new Date((bars.t[i] + GST_OFFSET_SEC) * 1000);
      const hG = dtGst.getUTCHours();
      const minG = dtGst.getUTCMinutes();

      const detail = checkStrategyMatch(pat, bars, ind, i, r0, br0, d0, rel0, a, hG, minG);
      if (!detail) continue;

      const m1EntryIdx = pat.tf === 1 ? (i + 1) : bars.m1Start[i + 1];
      if (singlePosPerPattern && m1EntryIdx <= lastExitM1Idx) continue;

      lastSignalBar = i;
      const sim = simTradeOnM1(m1, m1EntryIdx, pat.dir, pat.tpRaw, pat.slRaw, pat.maxHoldMin, safeSpread, lotScale);
      lastExitM1Idx = sim.exitIdx;

      const holdMin = Math.max(1, Math.round((sim.closeSec - sim.openSec) / 60));
      const isTest = sim.openSec >= splitSec;
      const ym = new Date((sim.openSec + GST_OFFSET_SEC) * 1000).toISOString().slice(0, 7);

      trades++;
      holdSum += holdMin;
      net += sim.pnlUSD;
      if (net > peak) peak = net;
      if (peak - net > maxDd) maxDd = peak - net;
      if (sim.pnlUSD > 0) { wins++; gp += sim.pnlUSD; }
      else if (sim.pnlUSD < 0) { losses++; gl += Math.abs(sim.pnlUSD); }
      if (sim.status === "TIME_EXIT") timeouts++;
      if (sim.status === "OPEN") openCnt++;
      months.set(ym, (months.get(ym) || 0) + sim.pnlUSD);

      if (isTest) {
        teN++; teNet += sim.pnlUSD;
        if (sim.pnlUSD > 0) { teW++; teGP += sim.pnlUSD; } else if (sim.pnlUSD < 0) teGL += Math.abs(sim.pnlUSD);
      } else {
        trN++; trNet += sim.pnlUSD;
        if (sim.pnlUSD > 0) { trW++; trGP += sim.pnlUSD; } else if (sim.pnlUSD < 0) trGL += Math.abs(sim.pnlUSD);
      }

      const tradeObj = {
        patternId: pat.id,
        eaTag: pat.eaTag,
        eaStatus: pat.eaStatus,
        patternName: pat.name,
        kind: pat.kind,
        tf: `M${pat.tf}`,
        dir: pat.dir === 1 ? "BUY" : "SELL",
        lot: safeLot,
        openSec: sim.openSec,
        closeSec: sim.closeSec,
        openGst: fmtGst(sim.openSec),
        closeGst: sim.status === "OPEN" ? "LIVE (Open)" : fmtGst(sim.closeSec),
        openSrv: fmtSrv(sim.openSec),
        openPrice: ROUND(sim.entryPx, 2),
        closePrice: ROUND(sim.closePx, 2),
        tpPrice: ROUND(sim.tpPx, 2),
        slPrice: ROUND(sim.slPx, 2),
        holdMin,
        status: sim.status,
        split: isTest ? "TEST" : "TRAIN",
        pnlUSD: sim.pnlUSD,
        detail
      };
      stratTrades.push(tradeObj);
      if (pat.eaStatus === "INTEGRATED" && (!enabledSet || enabledSet.has(pat.id))) {
        allTrades.push(tradeObj);
      }
    }

    let winMo = 0, totMo = 0;
    for (const [, v] of months) { totMo++; if (v > 0) winMo++; }
    const summaryObj = {
      id: pat.id,
      eaTag: pat.eaTag,
      eaStatus: pat.eaStatus,
      name: pat.name,
      tf: `M${pat.tf}`,
      dir: pat.dir === 1 ? "BUY" : "SELL",
      kind: pat.kind,
      tpRaw: pat.tpRaw,
      slRaw: pat.slRaw,
      maxHoldMin: pat.maxHoldMin,
      rule: pat.rule,
      enabled: !enabledSet || enabledSet.has(pat.id),
      trades,
      wins,
      losses,
      timeouts,
      openCnt,
      winRate: trades ? ROUND((wins / trades) * 100, 1) : 0,
      netProfit: ROUND(net),
      grossProfit: ROUND(gp),
      grossLoss: ROUND(gl),
      profitFactor: gl > 0 ? ROUND(gp / gl) : (gp > 0 ? 9.99 : 0),
      maxDrawdown: ROUND(maxDd),
      avgHoldMin: trades ? Math.round(holdSum / trades) : 0,
      avgWin: wins ? ROUND(gp / wins) : 0,
      avgLoss: losses ? ROUND(gl / losses) : 0,
      trN, trWR: trN ? ROUND((trW / trN) * 100, 1) : 0, trPF: trGL > 0 ? ROUND(trGP / trGL) : (trGP > 0 ? 9.99 : 0), trNet: ROUND(trNet),
      teN, teWR: teN ? ROUND((teW / teN) * 100, 1) : 0, tePF: teGL > 0 ? ROUND(teGP / teGL) : (teGP > 0 ? 9.99 : 0), teNet: ROUND(teNet),
      winMonths: `${winMo}/${totMo}`,
      monthly: Object.fromEntries(Array.from(months.entries()).sort().map(([k, v]) => [k, ROUND(v)])),
      recentTrades: [...stratTrades].reverse().slice(0, 120)
    };
    if (pat.eaStatus === "INTEGRATED") integrated.push(summaryObj);
    else suggestions.push(summaryObj);
  }

  // Sort suggestions best virtual profit first
  suggestions.sort((a, b) => (b.netProfit - a.netProfit) || (b.profitFactor - a.profitFactor));

  // Chronological portfolio curve for integrated patterns
  allTrades.sort((a, b) => (a.closeSec - b.closeSec) || (a.openSec - b.openSec));
  let cum = 0, peak = 0, maxDd = 0, wins = 0, losses = 0, gp = 0, gl = 0, openCount = 0;
  let best = null, worst = null;
  const equityCurve = [];
  for (let i = 0; i < allTrades.length; i++) {
    const tr = allTrades[i];
    cum += tr.pnlUSD;
    tr.cumPnlUSD = ROUND(cum);
    tr.seq = i + 1;
    if (cum > peak) peak = cum;
    if (peak - cum > maxDd) maxDd = peak - cum;
    if (tr.pnlUSD > 0) { wins++; gp += tr.pnlUSD; }
    else if (tr.pnlUSD < 0) { losses++; gl += Math.abs(tr.pnlUSD); }
    if (tr.status === "OPEN") openCount++;
    if (best === null || tr.pnlUSD > best) best = tr.pnlUSD;
    if (worst === null || tr.pnlUSD < worst) worst = tr.pnlUSD;
    equityCurve.push({ t: tr.closeGst, y: ROUND(cum), id: tr.seq, pat: tr.patternId });
  }

  const sugTotalTrades = suggestions.reduce((s, x) => s + x.trades, 0);
  const sugTotalNet = ROUND(suggestions.reduce((s, x) => s + x.netProfit, 0));
  const sugProfitableCount = suggestions.filter(x => x.netProfit > 0).length;

  // --- REAL AI THINKING & LIVE WINDOW STRATEGY MINER ---
  const scanRangeStats = (bars, ind) => {
    let cnt = 0, rngSum = 0, quiet = 0, bull = 0, bear = 0, firstPx = 0, lastPx = 0;
    const hrSum = new Float64Array(24), hrCnt = new Int32Array(24);
    for (let i = 0; i < bars.count; i++) {
      const ts = bars.t[i];
      if (ts < effFrom) continue;
      if (ts > effTo) break;
      const r0 = ind.rng[i];
      if (!firstPx) firstPx = bars.o[i];
      lastPx = bars.c[i];
      cnt++; rngSum += r0;
      if (r0 < 40) quiet++;
      if (ind.dir[i] > 0) bull++; else if (ind.dir[i] < 0) bear++;
      const hG = new Date((ts + GST_OFFSET_SEC) * 1000).getUTCHours();
      hrSum[hG] += r0; hrCnt[hG]++;
    }
    const hrs = [];
    for (let h = 0; h < 24; h++) if (hrCnt[h] >= 1) hrs.push({ h, avg: ROUND(hrSum[h] / hrCnt[h], 1) });
    hrs.sort((a, b) => b.avg - a.avg);
    return {
      cnt,
      avgRng: cnt ? ROUND(rngSum / cnt, 1) : 0,
      quietPct: cnt ? ROUND((quiet / cnt) * 100, 1) : 0,
      bullPct: cnt ? ROUND((bull / cnt) * 100, 1) : 0,
      bearPct: cnt ? ROUND((bear / cnt) * 100, 1) : 0,
      moveRaw: firstPx ? ROUND(lastPx - firstPx, 0) : 0,
      topHours: hrs.slice(0, 3)
    };
  };
  const m1Stats = scanRangeStats(m1, m1Ind);
  const m5Stats = scanRangeStats(m5, m5Ind);
  const m15Stats = scanRangeStats(m15, m15Ind);
  const volRegime = m1Stats.avgRng >= 80 ? "EXTREME" : (m1Stats.avgRng >= 60 ? "HIGH" : (m1Stats.avgRng >= 38 ? "NORMAL" : "CALM"));
  const spreadM1Pct = m1Stats.avgRng > 0 ? ROUND((safeSpread / m1Stats.avgRng) * 100, 0) : 0;
  const spreadM15Pct = m15Stats.avgRng > 0 ? ROUND((safeSpread / m15Stats.avgRng) * 100, 0) : 0;

  // Dynamic Pattern Miner on M5 & M15 inside THIS window (zero hardcoding — finds live emerging rules!)
  const minedMap = new Map();
  const minedLast = new Map();
  const mineTf = (bars, ind, tf, tpRaw, slRaw, holdMin) => {
    const startI = 50;
    for (let i = startI; i < bars.count - 1; i++) {
      const nextSec = bars.t[i + 1];
      if (nextSec < effFrom) continue;
      if (nextSec > effTo) break;
      const r0 = ind.rng[i];
      if (r0 <= 0) continue;
      const a = Math.max(20, ind.atr20[i - 1]);
      const rel = r0 / a;
      if (rel < 1.35) continue;
      const br = ind.body[i] / r0;
      const d0 = ind.dir[i];
      if (d0 === 0) continue;
      const hG = new Date((bars.t[i] + GST_OFFSET_SEC) * 1000).getUTCHours();
      const sess = hG < 8 ? "Asia 00-07" : (hG < 14 ? "London 08-13" : (hG < 22 ? "NY 14-21" : "Late 22-23"));
      const bodyTag = br >= 0.65 ? "FullBody>=65%" : (br < 0.35 ? "Wick>=65%" : "MixedBody");
      const m1Idx = bars.m1Start[i + 1];
      const baseKey = `M${tf} ${sess} ${d0 > 0 ? "Bull" : "Bear"} ${bodyTag}`;
      for (const mode of ["CONT", "FADE"]) {
        const k = `${baseKey} -> ${mode === "CONT" ? (d0 > 0 ? "BUY" : "SELL") : (d0 > 0 ? "SELL" : "BUY")}`;
        if (i - (minedLast.get(k) || -9999) < 4) continue;
        minedLast.set(k, i);
        const tradeDir = mode === "CONT" ? d0 : -d0;
        const sim = simTradeOnM1(m1, m1Idx, tradeDir, tpRaw, slRaw, holdMin, safeSpread, lotScale);
        if (!minedMap.has(k)) minedMap.set(k, { label: k, tf: `M${tf}`, dir: tradeDir > 0 ? "BUY" : "SELL", mode, sess, bodyTag, trades: 0, wins: 0, gp: 0, gl: 0, net: 0, tpRaw, slRaw });
        const st = minedMap.get(k);
        st.trades++; st.net += sim.pnlUSD;
        if (sim.pnlUSD > 0) { st.wins++; st.gp += sim.pnlUSD; } else if (sim.pnlUSD < 0) st.gl += Math.abs(sim.pnlUSD);
      }
    }
  };
  mineTf(m5, m5Ind, 5, 600, 300, 360);
  mineTf(m15, m15Ind, 15, 1000, 500, 720);

  const minReq = m1Stats.cnt >= 5000 ? 4 : 2;
  const minedList = Array.from(minedMap.values())
    .filter(x => x.trades >= minReq)
    .map(x => ({
      ...x,
      net: ROUND(x.net),
      winRate: ROUND((x.wins / x.trades) * 100, 1),
      pf: x.gl > 0 ? ROUND(x.gp / x.gl) : (x.gp > 0 ? 9.99 : 0),
      thought: `${x.sess} ${x.tf} ${x.bodyTag} bars (>=1.35x ATR) ${x.mode === "CONT" ? "followed through" : "reversed"} ${ROUND((x.wins / x.trades) * 100, 1)}% of the time (${x.trades}t, TP+$${x.tpRaw}/SL-$${x.slRaw}).`
    }));
  const discoveredNew = [...minedList].filter(x => x.net > 0).sort((a, b) => (b.net - a.net) || (b.pf - a.pf)).slice(0, 4);
  const avoidWarnings = [
    ...suggestions.filter(x => x.trades >= 1 && x.netProfit < 0).map(x => ({ label: x.name, trades: x.trades, winRate: x.winRate, net: x.netProfit, reason: `Suggestion lost in this window — wait for more data before adding.` })),
    ...[...minedList].filter(x => x.net < -1).sort((a, b) => a.net - b.net).slice(0, 3).map(x => ({ label: x.label, trades: x.trades, winRate: x.winRate, net: x.net, reason: `Live scan warns ${x.mode} failed (${x.winRate}% WR) in this window.` }))
  ].slice(0, 4);

  // Build plain-English 5-step AI Thinking Trace
  const bestInt = [...integrated].filter(x => x.trades > 0).sort((a, b) => b.netProfit - a.netProfit)[0] || null;
  const worstInt = [...integrated].filter(x => x.trades > 0).sort((a, b) => a.netProfit - b.netProfit)[0] || null;
  const topHrsTxt = m1Stats.topHours.length ? m1Stats.topHours.map(h => `${String(h.h).padStart(2, "0")}h ($${h.avg})`).join(", ") : "—";
  const topSug = suggestions[0] || null;
  const topDisc = discoveredNew[0] || null;

  const thoughts = [
    {
      step: "1. Market Read",
      tone: volRegime === "CALM" ? "warn" : "info",
      text: `${volRegime} volatility (${m1Stats.cnt.toLocaleString()} M1 bars, net BTC move ${m1Stats.moveRaw >= 0 ? "+" : ""}$${m1Stats.moveRaw}, ${m1Stats.bullPct}% bull / ${m1Stats.bearPct}% bear). Avg bar: M1 $${m1Stats.avgRng} (spread eats ${spreadM1Pct}%), M5 $${m5Stats.avgRng}, M15 $${m15Stats.avgRng} (spread eats ${spreadM15Pct}%). Peak GST hours: ${topHrsTxt}.`
    },
    {
      step: "2. Scanning 12 Integrated EA Rules",
      tone: cum >= 0 ? "good" : "bad",
      text: bestInt
        ? `Best EA rule virtually: ${bestInt.eaTag} (${bestInt.trades}t, ${bestInt.winRate}% WR, ${bestInt.netProfit >= 0 ? "+" : ""}$${bestInt.netProfit}).${worstInt && worstInt.netProfit < 0 ? ` Weakest: ${worstInt.eaTag} (${worstInt.trades}t, $${worstInt.netProfit}).` : " No integrated rule lost in this window."}`
        : `No integrated AIPAT_ rule triggered inside this short date window yet — widen dates or check Full 10M.`
    },
    {
      step: "3. Testing 5 Left Suggestions",
      tone: topSug && topSug.netProfit > 0 ? "good" : "info",
      text: topSug && topSug.trades > 0
        ? `Leading virtual suggestion: ${topSug.name} (${topSug.trades}t, ${topSug.winRate}% WR, ${topSug.netProfit >= 0 ? "+" : ""}$${topSug.netProfit}, PF ${topSug.profitFactor}).`
        : `None of the 5 remaining left-table suggestions fired inside this date range — click Full 10M to compare their long-term track record.`
    },
    {
      step: "4. Live Pattern Mining (New Findings)",
      tone: topDisc ? "good" : "info",
      text: topDisc
        ? `Fresh candle discovery: "${topDisc.label}" hit ${topDisc.winRate}% WR (+$${topDisc.net} virtual, ${topDisc.trades}t, PF ${topDisc.pf}) in this exact window.`
        : `Not enough expansion candles in this window to confirm a brand-new pattern (need >=${minReq} occurrences).`
    },
    {
      step: "5. AI Recommendation",
      tone: (spreadM1Pct >= 35) ? "warn" : "good",
      text: (spreadM1Pct >= 35 ? `Spread eats ${spreadM1Pct}% of avg M1 bars — prioritize M15/M5 setups over tight M1 entries. ` : `Spread is manageable on M1/M5/M15. `) +
        (topSug && topSug.trades >= 5 && topSug.netProfit > 0 && topSug.profitFactor >= 1.2
          ? `Ready to test promoting "${topSug.name}" to EA (virtual PF ${topSug.profitFactor}).`
          : (topSug && topSug.netProfit > 0
            ? `Wait for >=5 trades on "${topSug.name}" (currently ${topSug.trades}t) before adding to EA.`
            : `Hold current 12 EA rules and keep monitoring new candles.`))
    }
  ];

  const aiThinking = {
    volRegime,
    m1Stats,
    m5Stats,
    m15Stats,
    spreadM1Pct,
    spreadM15Pct,
    thoughts,
    discoveredNew,
    avoidWarnings
  };

  return {
    available: true,
    source,
    symbol,
    fullHistory: Boolean(fullHistory),
    windowFromGst: fmtGst(effFrom),
    windowToGst: fmtGst(effTo),
    hstFirstGst: fmtGst(m1.t[0]),
    hstLastGst: fmtGst(m1.t[m1.count - 1]),
    hstBarsM1: m1.count,
    lot: safeLot,
    spreadRaw: safeSpread,
    singlePosPerPattern: Boolean(singlePosPerPattern),
    aiThinking,
    suggestionsSummary: {
      count: suggestions.length,
      profitableCount: sugProfitableCount,
      totalTrades: sugTotalTrades,
      totalNetProfit: sugTotalNet,
      topIdea: suggestions[0] ? { id: suggestions[0].id, name: suggestions[0].name, netProfit: suggestions[0].netProfit, winRate: suggestions[0].winRate, trades: suggestions[0].trades } : null
    },
    portfolio: {
      trades: allTrades.length,
      wins,
      losses,
      openCount,
      winRate: allTrades.length ? ROUND((wins / allTrades.length) * 100, 1) : 0,
      netProfit: ROUND(cum),
      grossProfit: ROUND(gp),
      grossLoss: ROUND(gl),
      profitFactor: gl > 0 ? ROUND(gp / gl) : (gp > 0 ? 9.99 : 0),
      maxDrawdown: ROUND(maxDd),
      avgWin: wins ? ROUND(gp / wins) : 0,
      avgLoss: losses ? ROUND(gl / losses) : 0,
      bestTrade: best ?? 0,
      worstTrade: worst ?? 0
    },
    suggestions,
    integrated,
    patterns: integrated, // backward compatibility
    equityCurve: equityCurve.length > 300
      ? equityCurve.filter((_, i) => i % Math.ceil(equityCurve.length / 300) === 0 || i === equityCurve.length - 1)
      : equityCurve,
    totalTradesMatching: allTrades.length,
    trades: [...allTrades].reverse().slice(0, Math.max(100, Math.min(4000, maxTradesReturned)))
  };
}

module.exports = {
  AI_PATTERNS,
  AI_SUGGESTIONS,
  runAiPatternLab
};
