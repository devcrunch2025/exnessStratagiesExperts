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
  },
  // --- LIVE 8026: 6 Priority #1 Return-to-Previous-Price Comeback Setups ---
  {
    id: "AIPAT_RTP_E200_150_300_P",
    eaTag: "AIPAT_M1_C_E150P",
    eaStatus: "INTEGRATED",
    name: "#1 Comeback: EMA200 $150-300 · Late 22-23 · Push",
    tf: 1, dir: 0, kind: "COMEBACK",
    tpRaw: 0, slRaw: 0, maxHoldMin: 480, cooldownBars: 60,
    rule: "M1 22:00-23:59 GST, $150-$300 from EMA200, bar pushing away -> trade back to EMA200 (EA unified TP$5000/SL$20k+ladder)."
  },
  {
    id: "AIPAT_RTP_E200_150_300_R",
    eaTag: "AIPAT_M1_C_E150R",
    eaStatus: "INTEGRATED",
    name: "#2 Comeback: EMA200 $150-300 · Late 22-23 · Reversal",
    tf: 1, dir: 0, kind: "COMEBACK",
    tpRaw: 0, slRaw: 0, maxHoldMin: 480, cooldownBars: 60,
    rule: "M1 22:00-23:59 GST, $150-$300 from EMA200, reversal bar -> trade back to EMA200 (EA unified TP$5000/SL$20k+ladder)."
  },
  {
    id: "AIPAT_RTP_2H_150_300_P",
    eaTag: "AIPAT_M1_C_P150P",
    eaStatus: "INTEGRATED",
    name: "#3 Comeback: Prev2h $150-300 · Late 22-23 · Push",
    tf: 1, dir: 0, kind: "COMEBACK",
    tpRaw: 0, slRaw: 0, maxHoldMin: 480, cooldownBars: 60,
    rule: "M1 22:00-23:59 GST, $150-$300 from 2h-ago price, bar pushing away -> trade back to 2h-ago (EA unified TP$5000/SL$20k+ladder)."
  },
  {
    id: "AIPAT_RTP_E200_300_500_P",
    eaTag: "AIPAT_M1_C_E300P",
    eaStatus: "INTEGRATED",
    name: "#4 Comeback: EMA200 $300-500 · Late 22-23 · Push",
    tf: 1, dir: 0, kind: "COMEBACK",
    tpRaw: 0, slRaw: 0, maxHoldMin: 480, cooldownBars: 60,
    rule: "M1 22:00-23:59 GST, $300-$500 from EMA200, bar pushing away -> trade back to EMA200 (EA unified TP$5000/SL$20k+ladder)."
  },
  {
    id: "AIPAT_RTP_2H_300_500_P",
    eaTag: "AIPAT_M1_C_P300P",
    eaStatus: "INTEGRATED",
    name: "#5 Comeback: Prev2h $300-500 · Late 22-23 · Push",
    tf: 1, dir: 0, kind: "COMEBACK",
    tpRaw: 0, slRaw: 0, maxHoldMin: 480, cooldownBars: 60,
    rule: "M1 22:00-23:59 GST, $300-$500 from 2h-ago price, bar pushing away -> trade back to 2h-ago (EA unified TP$5000/SL$20k+ladder)."
  },
  {
    id: "AIPAT_RTP_2H_500_800_R",
    eaTag: "AIPAT_M1_C_P500R",
    eaStatus: "INTEGRATED",
    name: "#6 Comeback: Prev2h $500-800 · Late 22-23 · Reversal",
    tf: 1, dir: 0, kind: "COMEBACK",
    tpRaw: 0, slRaw: 0, maxHoldMin: 480, cooldownBars: 60,
    rule: "M1 22:00-23:59 GST, $500-$800 from 2h-ago price, reversal bar -> trade back to 2h-ago (EA unified TP$5000/SL$20k+ladder)."
  },
  // --- LIVE 8027: All 9 remaining suggestions moved into EA (total 27 integrated) ---
  {
    id: "IDEA_M5_NY_FAIL_IMP_B",
    eaTag: "AIPAT_M5_NYFB_B",
    eaStatus: "INTEGRATED",
    name: "M5 NY Failed Bear Impulse",
    tf: 5, dir: 1, kind: "REVERSAL",
    tpRaw: 600, slRaw: 300, maxHoldMin: 360, cooldownBars: 3,
    rule: "M5 14:00-21:59 GST, Bar 1 red (>=1.8x ATR, Body >= 60%), Bar 2 green close > Bar 1 midpoint -> BUY."
  },
  {
    id: "IDEA_M5_ASIA_FAIL_IMP_S",
    eaTag: "AIPAT_M5_ASFB_S",
    eaStatus: "INTEGRATED",
    name: "M5 Asia Failed Bull Impulse",
    tf: 5, dir: -1, kind: "REVERSAL",
    tpRaw: 600, slRaw: 300, maxHoldMin: 360, cooldownBars: 3,
    rule: "M5 00:00-07:59 GST, Bar 1 green (>=1.8x ATR, Body >= 60%), Bar 2 red close < Bar 1 midpoint -> SELL."
  },
  {
    id: "IDEA_M1_LATE_DN_FADE_B",
    eaTag: "AIPAT_M1_LTDF_B",
    eaStatus: "INTEGRATED",
    name: "M1 Late-Night Downtrend Spike Fade",
    tf: 1, dir: 1, kind: "FADE",
    tpRaw: 400, slRaw: 200, maxHoldMin: 120, cooldownBars: 15,
    rule: "M1 22:00-23:59 GST, downtrend (EMA20<100<300 & C<EMA20), big red bar (1.5-2.5x ATR, Body >= 65%) -> BUY fade."
  },
  {
    id: "IDEA_M5_LATE_BRK20_FADE_S",
    eaTag: "AIPAT_M5_LTHF_S",
    eaStatus: "INTEGRATED",
    name: "M5 Late-Night High Breakout Fade",
    tf: 5, dir: -1, kind: "FADE",
    tpRaw: 600, slRaw: 300, maxHoldMin: 360, cooldownBars: 4,
    rule: "M5 22:00-23:59 GST, close > 20-bar High (>=1.2x ATR, Body >= 60%) -> SELL fade."
  },
  {
    id: "IDEA_M15_LDN_BRK20_FADE_S",
    eaTag: "AIPAT_M15_LDHF_S",
    eaStatus: "INTEGRATED",
    name: "M15 London 20-Bar High Fade",
    tf: 15, dir: -1, kind: "FADE",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 4,
    rule: "M15 08:00-13:59 GST, close > 20-bar High (>=1.2x ATR, Body >= 60%) -> SELL fakeout fade."
  },
  {
    id: "AIPAT_RTP_E200_300_500_R",
    eaTag: "AIPAT_M1_C_E300R",
    eaStatus: "INTEGRATED",
    name: "Comeback: EMA200 $300-500 · Late 22-23 · Reversal",
    tf: 1, dir: 0, kind: "COMEBACK",
    tpRaw: 0, slRaw: 0, maxHoldMin: 480, cooldownBars: 60,
    rule: "M1 22:00-23:59 GST, $300-$500 from EMA200, reversal bar -> completes EMA200 $300-500 with E300P."
  },
  {
    id: "AIPAT_RTP_2H_300_500_R",
    eaTag: "AIPAT_M1_C_P300R",
    eaStatus: "INTEGRATED",
    name: "Comeback: Prev2h $300-500 · Late 22-23 · Reversal",
    tf: 1, dir: 0, kind: "COMEBACK",
    tpRaw: 0, slRaw: 0, maxHoldMin: 480, cooldownBars: 60,
    rule: "M1 22:00-23:59 GST, $300-$500 from 2h-ago price, reversal bar -> completes Prev2h $300-500 with P300P."
  },
  {
    id: "IDEA_RTP_2H_1200_2000",
    eaTag: "AIPAT_M1_C_P1200",
    eaStatus: "INTEGRATED",
    name: "Comeback: Prev2h $1200-2000 · All Hours",
    tf: 1, dir: 0, kind: "COMEBACK",
    tpRaw: 0, slRaw: 0, maxHoldMin: 480, cooldownBars: 60,
    rule: "M1 any hour, $1200-$2000 away from 2h-ago price -> trade back to 2h-ago price (EA unified TP$5000/SL$20k+ladder)."
  },
  {
    id: "IDEA_RTP_2H_2000_PLUS",
    eaTag: "AIPAT_M1_C_P2000",
    eaStatus: "INTEGRATED",
    name: "Comeback: Prev2h $2000+ · All Hours",
    tf: 1, dir: 0, kind: "COMEBACK",
    tpRaw: 0, slRaw: 0, maxHoldMin: 480, cooldownBars: 60,
    rule: "M1 any hour, >=$2000 away from 2h-ago price -> trade back to 2h-ago price (EA unified TP$5000/SL$20k+ladder)."
  }
];

// All prior virtual suggestions are now integrated in EA (LIVE 8027, 27 total)! New mined candidates stay in AI Thinking below.
const AI_SUGGESTIONS = [];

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
    const eF = new Float64Array(n), eM = new Float64Array(n), eS = new Float64Array(n), e200 = new Float64Array(n);
    const kF = 2 / (pFast + 1), kM = 2 / (pMid + 1), kS = 2 / (pSlow + 1), k200 = 2 / 201;
    let s = 0, aF = bars.c[0] || 0, aM = aF, aS = aF, a200 = aF;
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
      a200 = bars.c[i] * k200 + a200 * (1 - k200);
      eF[i] = aF; eM[i] = aM; eS[i] = aS; e200[i] = a200;
    }
    return { rng, body, dir, atr20, eF, eM, eS, e200 };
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

function checkStrategyMatch(pat, bars, ind, i, r0, br0, d0, rel0, a, hG, minG, spreadRaw = 20) {
  const id = pat.id;
  const r1 = ind.rng[i - 1], b1 = ind.body[i - 1];
  const br1 = r1 > 0 ? b1 / r1 : 0;
  const hhmm = `${String(hG).padStart(2, "0")}:${String(minG).padStart(2, "0")}`;

  // --- PRIORITY #1: RETURN-TO-PREVIOUS-PRICE (DYNAMIC DIR & ANCHOR TP) ---
  if (pat.kind === "COMEBACK") {
    const isEma = id.startsWith("IDEA_RTP_EMA200_") || id.startsWith("AIPAT_RTP_E200_");
    const lateOnly = !id.startsWith("IDEA_RTP_2H_1200_") && !id.startsWith("IDEA_RTP_2H_2000_");
    if (lateOnly && hG < 22) return "";
    const ancPx = isEma ? ind.e200[i] : bars.c[i - 120];
    if (!Number.isFinite(ancPx) || ancPx <= 0) return "";
    const gap = bars.c[i] - ancPx;
    const absGap = Math.abs(gap);
    let minG = 0, maxG = 1e9, momFilter = "ANY"; // "ANY" | "PUSH" | "REV"
    if (id === "AIPAT_RTP_E200_150_300_P" || id === "AIPAT_RTP_2H_150_300_P") { minG = 150; maxG = 300; momFilter = "PUSH"; }
    else if (id === "AIPAT_RTP_E200_150_300_R") { minG = 150; maxG = 300; momFilter = "REV"; }
    else if (id === "AIPAT_RTP_E200_300_500_P" || id === "AIPAT_RTP_2H_300_500_P") { minG = 300; maxG = 500; momFilter = "PUSH"; }
    else if (id === "AIPAT_RTP_E200_300_500_R" || id === "AIPAT_RTP_2H_300_500_R") { minG = 300; maxG = 500; momFilter = "REV"; }
    else if (id === "AIPAT_RTP_2H_500_800_R") { minG = 500; maxG = 800; momFilter = "REV"; }
    else if (id === "IDEA_RTP_2H_1200_2000") { minG = 1200; maxG = 2000; }
    else if (id === "IDEA_RTP_2H_2000_PLUS") { minG = 2000; maxG = 1e9; }
    else return "";
    if (absGap < minG || absGap >= maxG) return "";
    const tradeDir = gap > 0 ? -1 : 1;
    const turnedBack = (d0 === tradeDir);
    if (momFilter === "PUSH" && turnedBack) return "";
    if (momFilter === "REV" && !turnedBack) return "";
    const tpRaw = Math.max(40, Math.round(absGap - spreadRaw));
    const slRaw = Math.max(300, Math.round(absGap * 1.5));
    const ancName = isEma ? "EMA200" : "2h-Ago";
    const momTxt = momFilter === "PUSH" ? " Push" : (momFilter === "REV" ? " Reversal bar" : "");
    return {
      dir: tradeDir,
      tpRaw,
      slRaw,
      detail: `${hhmm} GST | Gap ${gap >= 0 ? "+" : ""}$${ROUND(gap, 0)} from ${ancName} $${ROUND(ancPx, 1)}${momTxt} -> ${tradeDir === 1 ? "BUY" : "SELL"} back (TP+$${tpRaw}/SL-$${slRaw})`
    };
  }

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

      const match = checkStrategyMatch(pat, bars, ind, i, r0, br0, d0, rel0, a, hG, minG, safeSpread);
      if (!match) continue;
      const isObj = typeof match === "object";
      const tradeDir = isObj ? match.dir : pat.dir;
      const tpRaw = isObj ? match.tpRaw : pat.tpRaw;
      const slRaw = isObj ? match.slRaw : pat.slRaw;
      const detail = isObj ? match.detail : match;

      const m1EntryIdx = pat.tf === 1 ? (i + 1) : bars.m1Start[i + 1];
      if (singlePosPerPattern && m1EntryIdx <= lastExitM1Idx) continue;

      lastSignalBar = i;
      const sim = simTradeOnM1(m1, m1EntryIdx, tradeDir, tpRaw, slRaw, pat.maxHoldMin, safeSpread, lotScale);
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
        dir: tradeDir === 1 ? "BUY" : "SELL",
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
      dir: pat.dir === 1 ? "BUY" : (pat.dir === -1 ? "SELL" : "BOTH"),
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
      step: `2. Scanning ${integrated.length} Integrated EA Rules`,
      tone: cum >= 0 ? "good" : "bad",
      text: bestInt
        ? `Best EA rule virtually: ${bestInt.eaTag} (${bestInt.trades}t, ${bestInt.winRate}% WR, ${bestInt.netProfit >= 0 ? "+" : ""}$${bestInt.netProfit}).${worstInt && worstInt.netProfit < 0 ? ` Weakest: ${worstInt.eaTag} (${worstInt.trades}t, $${worstInt.netProfit}).` : " No integrated rule lost in this window."}`
        : `No integrated AIPAT_ rule triggered inside this short date window yet — widen dates or check Full 10M.`
    },
    {
      step: `3. Testing ${suggestions.length} Left Suggestions`,
      tone: topSug && topSug.netProfit > 0 ? "good" : "info",
      text: topSug && topSug.trades > 0
        ? `Leading virtual suggestion: ${topSug.name} (${topSug.trades}t, ${topSug.winRate}% WR, ${topSug.netProfit >= 0 ? "+" : ""}$${topSug.netProfit}, PF ${topSug.profitFactor}).`
        : `None of the ${suggestions.length} left-table suggestions fired inside this date range — click Full 10M to compare their long-term track record.`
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
            : `Hold current ${integrated.length} EA rules and keep monitoring new candles.`))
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

  // --- PRIORITY #1: RETURN-TO-PREVIOUS-PRICE (MEAN-REVERSION) SELF-LEARNING ANALYZER ---
  // Measures exact zero-lookahead comeback probability by Price Gap, Time (GST), Momentum, and EMA200 slope
  const computeReturnToPrice = () => {
    const n = m1.count;
    const ema200 = m1Ind.e200;

    const gapBuckets = [
      { key: "$150-300",   min: 150,  max: 300 },
      { key: "$300-500",   min: 300,  max: 500 },
      { key: "$500-800",   min: 500,  max: 800 },
      { key: "$800-1200",  min: 800,  max: 1200 },
      { key: "$1200-2000", min: 1200, max: 2000 },
      { key: "$2000+",     min: 2000, max: 1e9 }
    ];
    const bucketKey = (g) => {
      for (const b of gapBuckets) if (g >= b.min && g < b.max) return b.key;
      return "";
    };
    const mkStat = (label) => ({
      label, n: 0, h1: 0, h2: 0, h4: 0, h8: 0,
      retMins: [], maeSum: 0,
      simT: 0, simW: 0, simGP: 0, simGL: 0, simNet: 0
    });
    const bump = (map, k, hitMin, mae, simPnl) => {
      let s = map.get(k);
      if (!s) { s = mkStat(k); map.set(k, s); }
      s.n++;
      if (hitMin > 0) {
        if (hitMin <= 60) s.h1++;
        if (hitMin <= 120) s.h2++;
        if (hitMin <= 240) s.h4++;
        if (hitMin <= 480) s.h8++;
        if (s.retMins.length < 4000) s.retMins.push(hitMin);
      }
      s.maeSum += mae;
      s.simT++; s.simNet += simPnl;
      if (simPnl > 0) { s.simW++; s.simGP += simPnl; }
      else if (simPnl < 0) s.simGL += Math.abs(simPnl);
    };
    const finalize = (s) => {
      const sorted = s.retMins.length ? [...s.retMins].sort((a, b) => a - b) : [];
      const medMin = sorted.length ? sorted[Math.floor(sorted.length / 2)] : 0;
      return {
        label: s.label,
        n: s.n,
        ret1hPct: s.n ? ROUND((s.h1 / s.n) * 100, 1) : 0,
        ret2hPct: s.n ? ROUND((s.h2 / s.n) * 100, 1) : 0,
        ret4hPct: s.n ? ROUND((s.h4 / s.n) * 100, 1) : 0,
        ret8hPct: s.n ? ROUND((s.h8 / s.n) * 100, 1) : 0,
        medMin,
        avgMaeRaw: s.n ? ROUND(s.maeSum / s.n, 0) : 0,
        simWR: s.simT ? ROUND((s.simW / s.simT) * 100, 1) : 0,
        simNet: ROUND(s.simNet),
        simPF: s.simGL > 0 ? ROUND(s.simGP / s.simGL) : (s.simGP > 0 ? 9.99 : 0)
      };
    };

    const evalAnchor = (i, anchorPx, absGap, dir) => {
      // dir = +1 (BUY back up to anchorPx), -1 (SELL back down to anchorPx)
      const entry = m1.o[i + 1];
      const maxH = Math.min(n - 1, i + 480); // 8h horizon
      const tpPx = dir === 1 ? anchorPx + safeSpread : anchorPx - safeSpread;
      const slRaw = Math.max(300, Math.round(absGap * 1.5));
      const slPx = dir === 1 ? entry + safeSpread - slRaw : entry - safeSpread + slRaw;
      const tpRaw = Math.max(40, absGap - safeSpread);

      let hitMin = 0, mae = 0, simDone = false, simPnl = 0;
      for (let j = i + 1; j <= maxH; j++) {
        if (dir === 1) {
          const adv = entry - m1.l[j];
          if (adv > mae) mae = adv;
          if (!simDone) {
            if (m1.l[j] <= slPx) { simDone = true; simPnl = -slRaw * lotScale; }
            else if (m1.h[j] >= tpPx) { simDone = true; simPnl = tpRaw * lotScale; }
          }
          if (hitMin === 0 && m1.h[j] >= tpPx) hitMin = j - i;
        } else {
          const adv = m1.h[j] - entry;
          if (adv > mae) mae = adv;
          if (!simDone) {
            if (m1.h[j] >= slPx) { simDone = true; simPnl = -slRaw * lotScale; }
            else if (m1.l[j] <= tpPx) { simDone = true; simPnl = tpRaw * lotScale; }
          }
          if (hitMin === 0 && m1.l[j] <= tpPx) hitMin = j - i;
        }
        if (hitMin > 0 && simDone) break;
      }
      if (!simDone) {
        const cl = m1.c[maxH];
        const raw = dir === 1 ? (cl - entry - safeSpread) : (entry - cl - safeSpread);
        simPnl = raw * lotScale;
      }
      return { hitMin, mae: Math.max(0, mae), simPnl };
    };

    const byGap2h = new Map();
    const byGapEma = new Map();
    const byTime = new Map();
    const byMomentum = new Map();
    const setupsMap = new Map();
    const setupLast = new Map();
    let lastValidIdx = -1;

    // Sample every 5 M1 bars (zero lookahead, fast ~40-80ms on 433k bars)
    const step = (effTo - effFrom) > 3 * 86400 ? 5 : 2;
    for (let i = 240; i < n - 2; i += step) {
      const ts = m1.t[i];
      if (ts < effFrom) continue;
      if (ts > effTo) break;
      lastValidIdx = i;

      const curPx = m1.c[i];
      const hG = new Date((ts + GST_OFFSET_SEC) * 1000).getUTCHours();
      const sess = hG < 8 ? "Asia 00-07" : (hG < 14 ? "London 08-13" : (hG < 22 ? "NY 14-21" : "Late 22-23"));
      const atr = m1Ind.atr20[i];
      const volTag = atr >= 75 ? "Spike Vol (ATR>=$75)" : (atr >= 45 ? "Normal Vol ($45-75)" : "Quiet Vol (ATR<$45)");
      const emaSlope1h = Math.abs(ema200[i] - ema200[i - 60]);
      const slopeTag = emaSlope1h >= 120 ? "Steep EMA (>=$120/h)" : "Flat EMA (<$120/h)";
      const cDir = m1Ind.dir[i];

      // Anchor A: 2h-Ago Price
      const anc2h = m1.c[i - 120];
      const g2h = curPx - anc2h;
      const abs2h = Math.abs(g2h);
      const bk2h = bucketKey(abs2h);
      if (bk2h) {
        const dir2h = g2h > 0 ? -1 : 1;
        const turnedBack = (cDir === dir2h);
        const ev = evalAnchor(i, anc2h, abs2h, dir2h);
        bump(byGap2h, bk2h, ev.hitMin, ev.mae, ev.simPnl);
        if (abs2h >= 250) {
          bump(byTime, sess, ev.hitMin, ev.mae, ev.simPnl);
          bump(byMomentum, turnedBack ? "Turned Back (Reversal)" : "Still Pushing Away", ev.hitMin, ev.mae, ev.simPnl);
          bump(byMomentum, volTag, ev.hitMin, ev.mae, ev.simPnl);
          bump(byMomentum, slopeTag, ev.hitMin, ev.mae, ev.simPnl);
        }
        const sKey = `Prev2h|${bk2h}|${sess}|${turnedBack ? "TurnBack" : "Push"}`;
        if (i - (setupLast.get(sKey) || -9999) >= 60) {
          setupLast.set(sKey, i);
          bump(setupsMap, sKey, ev.hitMin, ev.mae, ev.simPnl);
        }
      }

      // Anchor B: M1 EMA200 (yellow line)
      const ancE = ema200[i];
      const gE = curPx - ancE;
      const absE = Math.abs(gE);
      const bkE = bucketKey(absE);
      if (bkE) {
        const dirE = gE > 0 ? -1 : 1;
        const turnedBackE = (cDir === dirE);
        const evE = evalAnchor(i, ancE, absE, dirE);
        bump(byGapEma, bkE, evE.hitMin, evE.mae, evE.simPnl);
        const sKeyE = `EMA200|${bkE}|${sess}|${turnedBackE ? "TurnBack" : "Push"}`;
        if (i - (setupLast.get(sKeyE) || -9999) >= 60) {
          setupLast.set(sKeyE, i);
          bump(setupsMap, sKeyE, evE.hitMin, evE.mae, evE.simPnl);
        }
      }
    }

    // --- 24h-Ago (1-Day) Anchor across 8h / 12h / 24h / 48h horizons ---
    const byGap24h = new Map();
    const mk24 = (label) => ({ label, n: 0, h8: 0, h12: 0, h24: 0, h48: 0, hitCnt: 0, maeHitSum: 0, maeAllSum: 0, w48: 0, gp48: 0, gl48: 0, net48: 0 });
    const step24 = (effTo - effFrom) > 3 * 86400 ? 15 : 5;
    for (let i = 1440; i < n - 2; i += step24) {
      const ts = m1.t[i];
      if (ts < effFrom) continue;
      if (ts > effTo) break;
      const anc = m1.c[i - 1440];
      const g = m1.c[i] - anc;
      const absG = Math.abs(g);
      const bk = bucketKey(absG);
      if (!bk) continue;
      const isBuy = g < 0;
      const entry = m1.o[i + 1];
      const tpPx = isBuy ? anc + safeSpread : anc - safeSpread;
      const tpRaw = Math.max(40, absG - safeSpread);
      const max48 = Math.min(n - 1, i + 2880);
      let hit = 0, maeAll = 0, maeHit = 0, done = false, pnl = 0;
      for (let j = i + 1; j <= max48; j++) {
        const adv = isBuy ? (entry - m1.l[j]) : (m1.h[j] - entry);
        if (adv > maeAll) maeAll = adv;
        if (hit === 0) {
          if (adv > maeHit) maeHit = adv;
          if ((isBuy && m1.h[j] >= tpPx) || (!isBuy && m1.l[j] <= tpPx)) hit = j - i;
        }
        if (!done && ((isBuy && m1.h[j] >= tpPx) || (!isBuy && m1.l[j] <= tpPx))) {
          done = true; pnl = tpRaw * lotScale;
        }
        if (hit > 0 && done) break;
      }
      if (!done) {
        const cl = m1.c[max48];
        pnl = (isBuy ? (cl - entry - safeSpread) : (entry - cl - safeSpread)) * lotScale;
      }
      let s = byGap24h.get(bk);
      if (!s) { s = mk24(bk); byGap24h.set(bk, s); }
      s.n++;
      if (hit > 0) {
        if (hit <= 480) s.h8++;
        if (hit <= 720) s.h12++;
        if (hit <= 1440) s.h24++;
        if (hit <= 2880) s.h48++;
        s.hitCnt++; s.maeHitSum += Math.max(0, maeHit);
      }
      s.maeAllSum += Math.max(0, maeAll);
      s.net48 += pnl;
      if (pnl > 0) { s.w48++; s.gp48 += pnl; } else if (pnl < 0) s.gl48 += Math.abs(pnl);
    }
    const finalize24 = (s) => ({
      label: s.label,
      n: s.n,
      ret8hPct: s.n ? ROUND((s.h8 / s.n) * 100, 1) : 0,
      ret12hPct: s.n ? ROUND((s.h12 / s.n) * 100, 1) : 0,
      ret24hPct: s.n ? ROUND((s.h24 / s.n) * 100, 1) : 0,
      ret48hPct: s.n ? ROUND((s.h48 / s.n) * 100, 1) : 0,
      avgMaeHit: s.hitCnt ? ROUND(s.maeHitSum / s.hitCnt, 0) : 0,
      avgMae48h: s.n ? ROUND(s.maeAllSum / s.n, 0) : 0,
      simWR: s.n ? ROUND((s.w48 / s.n) * 100, 1) : 0,
      simNet: ROUND(s.net48),
      simPF: s.gl48 > 0 ? ROUND(s.gp48 / s.gl48) : (s.gp48 > 0 ? 9.99 : 0)
    });

    // Strict non-overlapping test: 24h-Ago $1200-2000 · 48h Hold (All vs Flat EMA <$120/h vs Steep EMA >=$120/h)
    const runStrict24 = (label, slopeMode) => {
      let exitIdx = -1, lastSig = -9999;
      let tr = 0, w = 0, net = 0, gp = 0, gl = 0, pk = 0, dd = 0;
      let teTr = 0, teNet = 0, teGP = 0, teGL = 0;
      for (let i = 1440; i < n - 2; i++) {
        const ts = m1.t[i];
        if (ts < effFrom) continue;
        if (ts > effTo) break;
        if (i <= exitIdx || i - lastSig < 60) continue;
        const anc = m1.c[i - 1440];
        const g = m1.c[i] - anc, absG = Math.abs(g);
        if (absG < 1200 || absG >= 2000) continue;
        const slope1h = Math.abs(ema200[i] - ema200[i - 60]);
        if (slopeMode === "FLAT" && slope1h >= 120) continue;
        if (slopeMode === "STEEP" && slope1h < 120) continue;
        const isBuy = g < 0;
        const entry = m1.o[i + 1];
        const tpPx = isBuy ? anc + safeSpread : anc - safeSpread;
        const tpRaw = Math.max(40, absG - safeSpread);
        const endIdx = Math.min(n - 1, i + 2880);
        let done = false, pnl = 0, ex = endIdx;
        for (let j = i + 1; j <= endIdx; j++) {
          if ((isBuy && m1.h[j] >= tpPx) || (!isBuy && m1.l[j] <= tpPx)) {
            done = true; pnl = tpRaw * lotScale; ex = j; break;
          }
        }
        if (!done) {
          const cl = m1.c[endIdx];
          pnl = (isBuy ? (cl - entry - safeSpread) : (entry - cl - safeSpread)) * lotScale;
        }
        exitIdx = ex; lastSig = i;
        tr++; net += pnl;
        if (net > pk) pk = net;
        if (pk - net > dd) dd = pk - net;
        if (pnl > 0) { w++; gp += pnl; } else if (pnl < 0) gl += Math.abs(pnl);
        if (m1.t[i + 1] >= splitSec) {
          teTr++; teNet += pnl;
          if (pnl > 0) teGP += pnl; else if (pnl < 0) teGL += Math.abs(pnl);
        }
      }
      return {
        label, trades: tr,
        winRate: tr ? ROUND((w / tr) * 100, 1) : 0,
        net: ROUND(net),
        pf: gl > 0 ? ROUND(gp / gl) : (gp > 0 ? 9.99 : 0),
        maxDd: ROUND(dd),
        teTrades: teTr,
        teNet: ROUND(teNet),
        tePF: teGL > 0 ? ROUND(teGP / teGL) : (teGP > 0 ? 9.99 : 0)
      };
    };
    const flatEma24hTest = [
      runStrict24("All Days (24h-Ago $1200-2000)", "ALL"),
      runStrict24("Flat EMA Only (<$120/h)", "FLAT"),
      runStrict24("Steep EMA Only (>=$120/h)", "STEEP")
    ];

    const orderKeys = gapBuckets.map(b => b.key);
    const gap2hRows = orderKeys.filter(k => byGap2h.has(k)).map(k => finalize(byGap2h.get(k)));
    const gapEmaRows = orderKeys.filter(k => byGapEma.has(k)).map(k => finalize(byGapEma.get(k)));
    const gap24hRows = orderKeys.filter(k => byGap24h.has(k)).map(k => finalize24(byGap24h.get(k)));
    const timeRows = ["Asia 00-07", "London 08-13", "NY 14-21", "Late 22-23"].filter(k => byTime.has(k)).map(k => finalize(byTime.get(k)));
    const momRows = ["Turned Back (Reversal)", "Still Pushing Away", "Flat EMA (<$120/h)", "Steep EMA (>=$120/h)", "Quiet Vol (ATR<$45)", "Normal Vol ($45-75)", "Spike Vol (ATR>=$75)"]
      .filter(k => byMomentum.has(k)).map(k => finalize(byMomentum.get(k)));

    const minSetupN = (effTo - effFrom) > 14 * 86400 ? 15 : 3;
    const prioritySetups = Array.from(setupsMap.values())
      .filter(s => s.n >= minSetupN)
      .map(s => {
        const f = finalize(s);
        const [anc, gap, sess, mom] = s.label.split("|");
        // Empirical Bayes smoothed comeback probability (prior = 55%, pseudo-count = 10)
        const sm4h = ((s.h4 + 5.5) / (s.n + 10)) * 100;
        const score = Math.round(Math.min(99, Math.max(1, sm4h * 0.65 + Math.min(25, f.simPF * 12) + Math.min(10, s.n / 12))));
        return {
          ...f,
          anchor: anc,
          gap,
          sess,
          mom,
          label: `${anc} ${gap} · ${sess} · ${mom === "TurnBack" ? "Reversal Bar" : "Push"}`,
          score
        };
      })
      .sort((a, b) => (b.simNet > 0 ? 1 : 0) - (a.simNet > 0 ? 1 : 0) || (b.score - a.score) || (b.simPF - a.simPF))
      .slice(0, 6);

    // Live current-state reading at the end of the selected window
    let liveNow = null;
    if (lastValidIdx >= 240) {
      const i = lastValidIdx;
      const curPx = ROUND(m1.c[i], 2);
      const anc2h = ROUND(m1.c[i - 120], 2);
      const ancE = ROUND(ema200[i], 2);
      const g2h = ROUND(curPx - anc2h, 0);
      const gE = ROUND(curPx - ancE, 0);
      const bk2h = bucketKey(Math.abs(g2h));
      const bkE = bucketKey(Math.abs(gE));
      const hG = new Date((m1.t[i] + GST_OFFSET_SEC) * 1000).getUTCHours();
      const sess = hG < 8 ? "Asia 00-07" : (hG < 14 ? "London 08-13" : (hG < 22 ? "NY 14-21" : "Late 22-23"));
      const atr = ROUND(m1Ind.atr20[i], 1);
      const st2 = bk2h && byGap2h.has(bk2h) ? finalize(byGap2h.get(bk2h)) : null;
      const stE = bkE && byGapEma.has(bkE) ? finalize(byGapEma.get(bkE)) : null;
      const anc24h = i >= 1440 ? ROUND(m1.c[i - 1440], 2) : null;
      const g24h = anc24h !== null ? ROUND(curPx - anc24h, 0) : 0;
      const bk24h = anc24h !== null ? bucketKey(Math.abs(g24h)) : "";
      const st24 = bk24h && byGap24h.has(bk24h) ? finalize24(byGap24h.get(bk24h)) : null;
      const slope1h = ROUND(ema200[i] - ema200[i - 60], 0);
      liveNow = {
        timeGst: fmtGst(m1.t[i]),
        price: curPx,
        sess,
        atr,
        emaSlope1h: slope1h,
        prev2h: { target: anc2h, gapRaw: g2h, dir: g2h > 0 ? "SELL" : (g2h < 0 ? "BUY" : "FLAT"), prob4h: st2 ? st2.ret4hPct : null, prob8h: st2 ? st2.ret8hPct : null, medMin: st2 ? st2.medMin : null, avgMae: st2 ? st2.avgMaeRaw : null },
        ema200: { target: ancE, gapRaw: gE, dir: gE > 0 ? "SELL" : (gE < 0 ? "BUY" : "FLAT"), prob4h: stE ? stE.ret4hPct : null, prob8h: stE ? stE.ret8hPct : null, medMin: stE ? stE.medMin : null, avgMae: stE ? stE.avgMaeRaw : null },
        prev24h: anc24h !== null ? { target: anc24h, gapRaw: g24h, dir: g24h > 0 ? "SELL" : (g24h < 0 ? "BUY" : "FLAT"), prob24h: st24 ? st24.ret24hPct : null, prob48h: st24 ? st24.ret48hPct : null, avgMaeHit: st24 ? st24.avgMaeHit : null, avgMae48h: st24 ? st24.avgMae48h : null } : null
      };
    }

    return {
      stepMin: step,
      step24Min: step24,
      liveNow,
      gap2hRows,
      gapEmaRows,
      gap24hRows,
      flatEma24hTest,
      timeRows,
      momRows,
      prioritySetups
    };
  };
  const returnToPrice = computeReturnToPrice();

  // Feed #1 comeback finding right into AI Thinking trace
  if (returnToPrice.prioritySetups.length) {
    const topRet = returnToPrice.prioritySetups[0];
    aiThinking.thoughts.unshift({
      step: "0. Priority #1 · Comeback to Previous Price",
      tone: topRet.simNet >= 0 ? "good" : "warn",
      text: `Top mean-reversion magnet: "${topRet.label}" returned ${topRet.ret4hPct}% within 4h (median ${topRet.medMin}m, avg overshoot $${topRet.avgMaeRaw}, ${topRet.n}x, sim ${topRet.simNet >= 0 ? "+" : ""}$${topRet.simNet}, PF ${topRet.simPF}).`
    });
  }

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
    returnToPrice,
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

// Replay ALL real MT4 orders (SSL, V-Shape, Spike, Patterns, Sideways, RNGREV, H-Line, ReEntry, AIPAT_, etc.)
// from their EXACT entry time, price, direction & lot on real M1 .hst candles (zero lookahead, SL-first tiebreak).
function parseMt4TimeToSec(str, offsetSec = 0) {
  if (!str) return 0;
  const m = String(str).trim().match(/^(\d{4})[.\-/](\d{2})[.\-/](\d{2})[ T](\d{2}):(\d{2})(?::(\d{2}))?/);
  if (!m) return 0;
  return Math.floor(Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6] || 0)) / 1000) - offsetSec;
}

function findBarIndexGE(arr, count, target) {
  let lo = 0, hi = count - 1, ans = -1;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    if (arr[mid] >= target) { ans = mid; hi = mid - 1; }
    else lo = mid + 1;
  }
  return ans;
}

function replayAllOrdersOnM1({
  terminalRoot,
  symbol = "BTCUSDm",
  spreadRaw = 20,
  tp1 = 500, sl1 = 1000,
  tp2 = 500, sl2 = 2000,
  tp3 = 1000, sl3 = 2000,
  tp4 = 500, sl4 = 20000,
  tp5 = 100, sl5 = 20000,
  tp6 = 200, sl6 = 20000,
  holdMin = 0, // 0 = NO per-trade hour cap (strictly capped at cutoffSec = exact Tester end!)
  cutoffTimeSrv = "",
  cutoffTimeGst = "",
  orders = []
}) {
  const data = loadM1AndDerived(terminalRoot, symbol);
  if (!data || !data.m1 || data.m1.count < 10) {
    return { available: false, reason: `No usable M1 .hst candle file found for ${symbol}.` };
  }
  const { m1, source } = data;
  const safeSpread = Math.max(0, Math.min(300, Number.isFinite(Number(spreadRaw)) ? Number(spreadRaw) : 20));
  const rawHold = Number(holdMin);
  const noTimeLimit = !Number.isFinite(rawHold) || rawHold <= 0;
  const safeHold = noTimeLimit ? 0 : Math.max(60, Math.min(10080, rawHold));
  const sTp1 = Math.max(50, Number(tp1) || 500),  sSl1 = Math.max(50, Number(sl1) || 1000);
  const sTp2 = Math.max(50, Number(tp2) || 500),  sSl2 = Math.max(50, Number(sl2) || 2000);
  const sTp3 = Math.max(50, Number(tp3) || 1000), sSl3 = Math.max(50, Number(sl3) || 2000);
  const sTp4 = Math.max(50, Number(tp4) || 500),  sSl4 = Math.max(100, Number(sl4) || 20000);
  const sTp5 = Math.max(10, Number(tp5) || 100),  sSl5 = Math.max(100, Number(sl5) || 20000);
  const sTp6 = Math.max(10, Number(tp6) || 200),  sSl6 = Math.max(100, Number(sl6) || 20000);

  // Strict Tester end cutoff (so entries AND exits stay 100% inside the exact same Tester period!)
  let cutoffSec = parseMt4TimeToSec(cutoffTimeSrv, 0);
  if (!cutoffSec) cutoffSec = parseMt4TimeToSec(cutoffTimeGst, GST_OFFSET_SEC);
  if (!cutoffSec) {
    for (const o of orders) {
      const c = parseMt4TimeToSec(o.closeTimeSrv, 0) || parseMt4TimeToSec(o.closeTimeGst, GST_OFFSET_SEC) || parseMt4TimeToSec(o.openTimeSrv, 0) || parseMt4TimeToSec(o.openTimeGst, GST_OFFSET_SEC);
      if (c > cutoffSec) cutoffSec = c;
    }
  }
  let cutoffIdx = m1.count - 1;
  if (cutoffSec > 0) {
    // Last bar <= cutoffSec
    let lo = 0, hi = m1.count - 1, ans = 0;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      if (m1.t[mid] <= cutoffSec) { ans = mid; lo = mid + 1; }
      else hi = mid - 1;
    }
    cutoffIdx = ans;
  }

  const mkAgg = (key, extra = {}) => ({
    ...extra, key,
    trades: 0, matched: 0,
    mt4W: 0, mt4GP: 0, mt4GL: 0, mt4Net: 0,
    aW: 0, aGP: 0, aGL: 0, aNet: 0,
    bW: 0, bGP: 0, bGL: 0, bNet: 0,
    cW: 0, cGP: 0, cGL: 0, cNet: 0,
    dW: 0, dGP: 0, dGL: 0, dNet: 0, dClsCnt: 0, dClsNet: 0, dOpnCnt: 0, dFltNet: 0,
    eW: 0, eGP: 0, eGL: 0, eNet: 0, eClsCnt: 0, eClsNet: 0, eOpnCnt: 0, eFltNet: 0,
    fW: 0, fGP: 0, fGL: 0, fNet: 0, fClsCnt: 0, fClsNet: 0, fOpnCnt: 0, fFltNet: 0,
    mfeSum: 0, maeSum: 0, lotsSum: 0
  });
  const bumpAgg = (ag, lots, mt4Net, rA, rB, rC, rD, stD, rE, stE, rF, stF, mfe, mae) => {
    ag.trades++; ag.lotsSum += lots; ag.mt4Net += mt4Net;
    if (mt4Net > 0) { ag.mt4W++; ag.mt4GP += mt4Net; } else if (mt4Net < 0) ag.mt4GL += Math.abs(mt4Net);
    if (rA !== null) {
      ag.matched++;
      ag.aNet += rA; if (rA > 0) { ag.aW++; ag.aGP += rA; } else if (rA < 0) ag.aGL += Math.abs(rA);
      ag.bNet += rB; if (rB > 0) { ag.bW++; ag.bGP += rB; } else if (rB < 0) ag.bGL += Math.abs(rB);
      ag.cNet += rC; if (rC > 0) { ag.cW++; ag.cGP += rC; } else if (rC < 0) ag.cGL += Math.abs(rC);
      ag.dNet += rD; if (rD > 0) { ag.dW++; ag.dGP += rD; } else if (rD < 0) ag.dGL += Math.abs(rD);
      if (stD === "OPEN") { ag.dOpnCnt++; ag.dFltNet += rD; } else { ag.dClsCnt++; ag.dClsNet += rD; }
      ag.eNet += rE; if (rE > 0) { ag.eW++; ag.eGP += rE; } else if (rE < 0) ag.eGL += Math.abs(rE);
      if (stE === "OPEN") { ag.eOpnCnt++; ag.eFltNet += rE; } else { ag.eClsCnt++; ag.eClsNet += rE; }
      ag.fNet += rF; if (rF > 0) { ag.fW++; ag.fGP += rF; } else if (rF < 0) ag.fGL += Math.abs(rF);
      if (stF === "OPEN") { ag.fOpnCnt++; ag.fFltNet += rF; } else { ag.fClsCnt++; ag.fClsNet += rF; }
      ag.mfeSum += mfe; ag.maeSum += mae;
    }
  };
  const finAgg = (ag) => {
    const pf = (gp, gl) => gl > 0 ? ROUND(gp / gl) : (gp > 0 ? 9.99 : 0);
    const wr = (w, n) => n ? ROUND((w / n) * 100, 1) : 0;
    return {
      key: ag.key,
      family: ag.family || ag.key,
      trades: ag.trades,
      matched: ag.matched,
      lots: ROUND(ag.lotsSum, 2),
      mt4WR: wr(ag.mt4W, ag.trades),
      mt4Net: ROUND(ag.mt4Net),
      mt4PF: pf(ag.mt4GP, ag.mt4GL),
      scAWR: wr(ag.aW, ag.matched), scANet: ROUND(ag.aNet), scAPF: pf(ag.aGP, ag.aGL),
      scBWR: wr(ag.bW, ag.matched), scBNet: ROUND(ag.bNet), scBPF: pf(ag.bGP, ag.bGL),
      scCWR: wr(ag.cW, ag.matched), scCNet: ROUND(ag.cNet), scCPF: pf(ag.cGP, ag.cGL),
      scDWR: wr(ag.dW, ag.matched), scDNet: ROUND(ag.dNet), scDPF: pf(ag.dGP, ag.dGL),
      scDClosedCnt: ag.dClsCnt, scDClosedNet: ROUND(ag.dClsNet), scDOpenCnt: ag.dOpnCnt, scDFloatNet: ROUND(ag.dFltNet),
      scEWR: wr(ag.eW, ag.matched), scENet: ROUND(ag.eNet), scEPF: pf(ag.eGP, ag.eGL),
      scEClosedCnt: ag.eClsCnt, scEClosedNet: ROUND(ag.eClsNet), scEOpenCnt: ag.eOpnCnt, scEFloatNet: ROUND(ag.eFltNet),
      scFWR: wr(ag.fW, ag.matched), scFNet: ROUND(ag.fNet), scFPF: pf(ag.fGP, ag.fGL),
      scFClosedCnt: ag.fClsCnt, scFClosedNet: ROUND(ag.fClsNet), scFOpenCnt: ag.fOpnCnt, scFFloatNet: ROUND(ag.fFltNet),
      diffANet: ROUND(ag.mt4Net - ag.aNet),
      diffBNet: ROUND(ag.mt4Net - ag.bNet),
      diffCNet: ROUND(ag.mt4Net - ag.cNet),
      diffDNet: ROUND(ag.mt4Net - ag.dNet),
      avgMfe: ag.matched ? ROUND(ag.mfeSum / ag.matched, 0) : 0,
      avgMae: ag.matched ? ROUND(ag.maeSum / ag.matched, 0) : 0
    };
  };

  const simSingle = (startIdx, isBuy, entryPx, tpRaw, slRaw, maxBars) => {
    const endIdx = maxBars > 0 ? Math.min(cutoffIdx, startIdx + maxBars) : cutoffIdx;
    if (startIdx > cutoffIdx) return { raw: 0, status: "OPEN", exitIdx: cutoffIdx };
    const tpPx = tpRaw > 0 ? (isBuy ? entryPx + tpRaw : entryPx - tpRaw) : (isBuy ? 1e18 : -1e18);
    const slPx = slRaw > 0 ? (isBuy ? entryPx - slRaw : entryPx + slRaw) : (isBuy ? -1e18 : 1e18);
    for (let j = startIdx; j <= endIdx; j++) {
      if (isBuy) {
        if (m1.l[j] <= slPx) return { raw: -slRaw, status: "SL_HIT", exitIdx: j };
        if (m1.h[j] >= tpPx) return { raw: tpRaw, status: "TP_HIT", exitIdx: j };
      } else {
        // SELL exits on Ask (= Bid + spread)
        if (m1.h[j] + safeSpread >= slPx) return { raw: -slRaw, status: "SL_HIT", exitIdx: j };
        if (m1.l[j] + safeSpread <= tpPx) return { raw: tpRaw, status: "TP_HIT", exitIdx: j };
      }
    }
    const cl = m1.c[endIdx];
    const raw = isBuy ? (cl - entryPx) : (entryPx - (cl + safeSpread));
    const isOpen = (maxBars <= 0) || (startIdx + maxBars > cutoffIdx);
    return { raw, status: isOpen ? "OPEN" : "TIME_EXIT", exitIdx: endIdx };
  };

  const tot = mkAgg("ALL");
  const famMap = new Map();
  const cmtMap = new Map();
  const perOrder = [];

  let dMinOpen = 0, dMaxClose = 0, dDurSum = 0, dDurMax = 0, dDurCnt = 0, buyCnt = 0, sellCnt = 0;
  let eMinOpen = 0, eMaxClose = 0, eDurSum = 0, eDurMax = 0, eDurCnt = 0;
  let fMinOpen = 0, fMaxClose = 0, fDurSum = 0, fDurMax = 0, fDurCnt = 0;
  const spansD = [], spansE = [], spansF = [];
  for (const o of orders) {
    const dirStr = String(o.type || "").toUpperCase();
    if (dirStr !== "BUY" && dirStr !== "SELL") continue;
    const isBuy = dirStr === "BUY";
    if (isBuy) buyCnt++; else sellCnt++;
    const lots = Math.max(0.01, Number(o.lots) || 0.01);
    const mt4Net = Number(o.netProfit) || 0;
    const comment = String(o.comment || o.normalizedComment || o.cleanComment || "UNNAMED").trim() || "UNNAMED";
    const family = String(o.family || "OTHER").trim() || "OTHER";
    let openSec = parseMt4TimeToSec(o.openTimeSrv, 0);
    if (!openSec) openSec = parseMt4TimeToSec(o.openTimeGst, GST_OFFSET_SEC);
    const idx = openSec > 0 ? findBarIndexGE(m1.t, m1.count, openSec) : -1;

    let rA = null, rB = null, rC = null, rD = null, rE = null, rF = null, stA = "NO_BAR", stB = "NO_BAR", stC = "NO_BAR", stD = "NO_BAR", stE = "NO_BAR", stF = "NO_BAR", mfe = 0, mae = 0, dDurMin = 0, dCloseGst = "";
    let entryPx = Number(o.openPrice) || 0;
    if (idx >= 0 && idx < m1.count) {
      if (entryPx <= 0) entryPx = isBuy ? m1.o[idx] + safeSpread : m1.o[idx];
      const resA = simSingle(idx, isBuy, entryPx, sTp1, sSl1, safeHold);
      const resB = simSingle(idx, isBuy, entryPx, sTp2, sSl2, safeHold);
      const resC = simSingle(idx, isBuy, entryPx, sTp3, sSl3, safeHold);
      const resD = simSingle(idx, isBuy, entryPx, sTp4, sSl4, safeHold);
      const resE = simSingle(idx, isBuy, entryPx, sTp5, sSl5, safeHold);
      const resF = simSingle(idx, isBuy, entryPx, sTp6, sSl6, safeHold);
      const oSec = m1.t[idx];
      const cSecD = m1.t[resD.exitIdx];
      dDurMin = Math.max(0, Math.round((cSecD - oSec) / 60));
      dCloseGst = fmtGst(cSecD);
      if (!dMinOpen || oSec < dMinOpen) dMinOpen = oSec;
      if (cSecD > dMaxClose) dMaxClose = cSecD;
      dDurSum += dDurMin; dDurCnt++; if (dDurMin > dDurMax) dDurMax = dDurMin;
      const cSecE = m1.t[resE.exitIdx], eDur = Math.max(0, Math.round((cSecE - oSec) / 60));
      if (!eMinOpen || oSec < eMinOpen) eMinOpen = oSec;
      if (cSecE > eMaxClose) eMaxClose = cSecE;
      eDurSum += eDur; eDurCnt++; if (eDur > eDurMax) eDurMax = eDur;
      const cSecF = m1.t[resF.exitIdx], fDur = Math.max(0, Math.round((cSecF - oSec) / 60));
      if (!fMinOpen || oSec < fMinOpen) fMinOpen = oSec;
      if (cSecF > fMaxClose) fMaxClose = cSecF;
      fDurSum += fDur; fDurCnt++; if (fDur > fDurMax) fDurMax = fDur;
      spansD.push({ s: idx, e: resD.exitIdx, isBuy, entryPx, lots, open: resD.status === "OPEN" });
      spansE.push({ s: idx, e: resE.exitIdx, isBuy, entryPx, lots, open: resE.status === "OPEN" });
      spansF.push({ s: idx, e: resF.exitIdx, isBuy, entryPx, lots, open: resF.status === "OPEN" });
      const endM = safeHold > 0 ? Math.min(cutoffIdx, idx + safeHold) : Math.min(cutoffIdx, resB.exitIdx);
      for (let j = idx; j <= endM; j++) {
        if (isBuy) {
          const fav = m1.h[j] - entryPx, adv = entryPx - m1.l[j];
          if (fav > mfe) mfe = fav;
          if (adv > mae) mae = adv;
        } else {
          const fav = entryPx - (m1.l[j] + safeSpread), adv = (m1.h[j] + safeSpread) - entryPx;
          if (fav > mfe) mfe = fav;
          if (adv > mae) mae = adv;
        }
      }
      rA = ROUND(resA.raw * lots); stA = resA.status;
      rB = ROUND(resB.raw * lots); stB = resB.status;
      rC = ROUND(resC.raw * lots); stC = resC.status;
      rD = ROUND(resD.raw * lots); stD = resD.status;
      rE = ROUND(resE.raw * lots); stE = resE.status;
      rF = ROUND(resF.raw * lots); stF = resF.status;
    }

    bumpAgg(tot, lots, mt4Net, rA, rB, rC, rD, stD, rE, stE, rF, stF, mfe, mae);
    if (!famMap.has(family)) famMap.set(family, mkAgg(family, { family }));
    bumpAgg(famMap.get(family), lots, mt4Net, rA, rB, rC, rD, stD, rE, stE, rF, stF, mfe, mae);
    if (!cmtMap.has(comment)) cmtMap.set(comment, mkAgg(comment, { family }));
    bumpAgg(cmtMap.get(comment), lots, mt4Net, rA, rB, rC, rD, stD, rE, stE, rF, stF, mfe, mae);

    perOrder.push({
      ticket: o.ticket,
      comment,
      family,
      dir: dirStr,
      lots,
      openTimeGst: o.openTimeGst || o.openTimeSrv || "",
      openPrice: ROUND(entryPx, 2),
      closingFn: o.closingFunction || "",
      mt4Net: ROUND(mt4Net),
      scA: rA, scAStatus: stA,
      scB: rB, scBStatus: stB,
      scC: rC, scCStatus: stC,
      scD: rD, scDStatus: stD,
      scE: rE, scEStatus: stE,
      scF: rF, scFStatus: stF,
      scDDurMin: dDurMin,
      scDCloseGst: dCloseGst,
      mfeRaw: ROUND(mfe, 0),
      maeRaw: ROUND(mae, 0)
    });
  }

  // Compute exact Peak Simultaneous Floating Loss (worst minute-close unrealized P/L across all open orders)
  const calcMaxFloatLoss = (spans) => {
    if (!spans.length) return 0;
    let minBar = cutoffIdx, maxBar = 0;
    for (const sp of spans) {
      if (sp.s < minBar) minBar = sp.s;
      if (sp.e > maxBar) maxBar = sp.e;
    }
    const step = (maxBar - minBar) > 25000 ? 15 : ((maxBar - minBar) > 5000 ? 5 : 1);
    let worst = 0;
    for (let j = minBar; j <= maxBar; j += step) {
      const px = m1.c[j];
      let flt = 0;
      for (let k = 0; k < spans.length; k++) {
        const sp = spans[k];
        if (sp.s <= j && (sp.open ? true : sp.e > j)) {
          flt += (sp.isBuy ? (px - sp.entryPx) : (sp.entryPx - (px + safeSpread))) * sp.lots;
        }
      }
      if (flt < worst) worst = flt;
    }
    // Also check exact cutoff bar
    const pxEnd = m1.c[cutoffIdx];
    let fltEnd = 0;
    for (const sp of spans) {
      if (sp.open && sp.s <= cutoffIdx) {
        fltEnd += (sp.isBuy ? (pxEnd - sp.entryPx) : (sp.entryPx - (pxEnd + safeSpread))) * sp.lots;
      }
    }
    if (fltEnd < worst) worst = fltEnd;
    return ROUND(worst);
  };
  const dMaxFloatDD = calcMaxFloatLoss(spansD);
  const eMaxFloatDD = calcMaxFloatLoss(spansE);
  const fMaxFloatDD = calcMaxFloatLoss(spansF);

  return {
    available: true,
    source,
    symbol,
    spreadRaw: safeSpread,
    cutoffGst: fmtGst(m1.t[cutoffIdx]),
    params: { tp1: sTp1, sl1: sSl1, tp2: sTp2, sl2: sSl2, tp3: sTp3, sl3: sSl3, tp4: sTp4, sl4: sSl4, tp5: sTp5, sl5: sSl5, tp6: sTp6, sl6: sSl6, holdMin: safeHold },
    summary: {
      ...finAgg(tot),
      buyCount: buyCnt,
      sellCount: sellCnt,
      cutoffGst: fmtGst(m1.t[cutoffIdx]),
      nodeStartGst: dMinOpen ? fmtGst(dMinOpen) : "",
      nodeEndGst: dMaxClose ? fmtGst(dMaxClose) : "",
      nodeSpanDays: (dMinOpen && dMaxClose) ? ROUND((dMaxClose - dMinOpen) / 86400, 1) : 0,
      nodeAvgDurMin: dDurCnt ? Math.round(dDurSum / dDurCnt) : 0,
      nodeMaxDurMin: dDurMax,
      nodeMaxFloatDD: dMaxFloatDD,
      nodeEStartGst: eMinOpen ? fmtGst(eMinOpen) : "",
      nodeEEndGst: eMaxClose ? fmtGst(eMaxClose) : "",
      nodeESpanDays: (eMinOpen && eMaxClose) ? ROUND((eMaxClose - eMinOpen) / 86400, 1) : 0,
      nodeEAvgDurMin: eDurCnt ? Math.round(eDurSum / eDurCnt) : 0,
      nodeEMaxDurMin: eDurMax,
      nodeEMaxFloatDD: eMaxFloatDD,
      nodeFStartGst: fMinOpen ? fmtGst(fMinOpen) : "",
      nodeFEndGst: fMaxClose ? fmtGst(fMaxClose) : "",
      nodeFSpanDays: (fMinOpen && fMaxClose) ? ROUND((fMaxClose - fMinOpen) / 86400, 1) : 0,
      nodeFAvgDurMin: fDurCnt ? Math.round(fDurSum / fDurCnt) : 0,
      nodeFMaxDurMin: fDurMax,
      nodeFMaxFloatDD: fMaxFloatDD
    },
    byFamily: Array.from(famMap.values()).map(finAgg).sort((a, b) => b.mt4Net - a.mt4Net),
    byComment: Array.from(cmtMap.values()).map(finAgg).sort((a, b) => b.mt4Net - a.mt4Net),
    orders: perOrder
  };
}

module.exports = {
  AI_PATTERNS,
  AI_SUGGESTIONS,
  runAiPatternLab,
  replayAllOrdersOnM1
};
