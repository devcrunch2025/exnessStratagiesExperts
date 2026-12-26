"use strict";

const fs = require("node:fs");
const path = require("node:path");

const GST_OFFSET_SEC = 4 * 3600;
const ROUND = (x, d = 2) => Number.isFinite(x) ? Number(x.toFixed(d)) : 0;

const AI_PATTERNS = [
  {
    id: "AIPAT_M15_PB_SELL",
    name: "M15 Bearish 2-Bar Pullback Resume",
    tf: 15, dir: -1, kind: "TREND",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 4,
    rule: "M15 EMA20 < EMA60 < EMA200, 2 consecutive green pullback bars, then red resume bar with Body >= 55% -> SELL at next M1 open."
  },
  {
    id: "AIPAT_M15_FU_IMP_BUY",
    name: "M15 Bullish 2-Bar Confirmed Impulse",
    tf: 15, dir: 1, kind: "IMPULSE",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 3,
    rule: "M15 Bar 1 green expansion (>=1.5x ATR20, Body >= 60%), followed by Bar 2 green follow-up (Body >= 55%, Close > Bar 1 High) -> BUY."
  },
  {
    id: "AIPAT_M15_NY_BRK20_FADE",
    name: "M15 NY 20-Bar High Breakout Fade",
    tf: 15, dir: -1, kind: "FADE",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 4,
    rule: "M15 14:00-21:59 GST, candle closes > prior 20-bar High (>=1.2x ATR20, Body >= 60%) -> SELL fade."
  },
  {
    id: "AIPAT_M15_ASIA_EXP_BUY",
    name: "M15 Asia Bullish Expansion",
    tf: 15, dir: 1, kind: "IMPULSE",
    tpRaw: 1000, slRaw: 500, maxHoldMin: 720, cooldownBars: 3,
    rule: "M15 00:00-07:59 GST, strong green expansion (>=1.8x ATR20, Body >= 65%) -> BUY."
  },
  {
    id: "AIPAT_M1_ASIA_UP_FADE",
    name: "M1 Asia Uptrend Spike Fade",
    tf: 1, dir: -1, kind: "FADE",
    tpRaw: 400, slRaw: 200, maxHoldMin: 120, cooldownBars: 15,
    rule: "M1 00:00-07:59 GST, uptrend (EMA20>EMA100>EMA300 & C>EMA20), big green bar (1.5-2.5x ATR20, Body >= 65%) -> SELL fade."
  },
  {
    id: "AIPAT_M5_NY_HHMM_SELL",
    name: "M5 NY :00 / :30 Bearish Impulse",
    tf: 5, dir: -1, kind: "TIMING",
    tpRaw: 600, slRaw: 300, maxHoldMin: 360, cooldownBars: 3,
    rule: "M5 16:00-21:59 GST on exact :00 or :30 bar, red expansion (>=1.4x ATR20, Body >= 65%) -> SELL."
  },
  {
    id: "AIPAT_M5_FAIL_IMP_SELL",
    name: "M5 Failed Bullish Impulse Reversal",
    tf: 5, dir: -1, kind: "REVERSAL",
    tpRaw: 600, slRaw: 300, maxHoldMin: 360, cooldownBars: 3,
    rule: "M5 Bar 1 huge green impulse (>=1.8x ATR20, Body >= 60%), Bar 2 reverses red (Body >= 50%, Close < Bar 1 midpoint) -> SELL."
  },
  {
    id: "AIPAT_M1_RAW300_BUY",
    name: "M1 Raw $300+ Bullish Breakout",
    tf: 1, dir: 1, kind: "SPIKE",
    tpRaw: 500, slRaw: 250, maxHoldMin: 180, cooldownBars: 20,
    rule: "M1 any bar with total High-Low range >= $300 raw closing bullish -> BUY."
  }
];

function fmtGst(sec) {
  if (!Number.isFinite(sec) || sec <= 0) return "";
  return new Date((sec + GST_OFFSET_SEC) * 1000).toISOString().slice(0, 19).replace("T", " ");
}

function fmtSrv(sec) {
  if (!Number.isFinite(sec) || sec <= 0) return "";
  return new Date(sec * 1000).toISOString().slice(0, 19).replace("T", " ");
}

// Cache loaded M1 HST + derived M5/M15 arrays in memory keyed by file path + mtimeMs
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
      const tf = Number(m[2]);
      if (tf !== 1) continue;
      if (fSym !== symLower && fSym !== symLower + "m") continue;
      const fullPath = path.join(srvDir, f);
      try {
        const st = fs.statSync(fullPath);
        if (st.size < 208) continue;
        cands.push({
          fullPath,
          source: `${d.name}/${f}`,
          size: st.size,
          mtimeMs: st.mtimeMs,
          isTrial: d.name.toLowerCase().includes("trial15") ? 1 : 0
        });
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
    const hi = ver === 401 ? buf.readDoubleLE(off + 16) : buf.readDoubleLE(off + 20);
    const li = ver === 401 ? buf.readDoubleLE(off + 24) : buf.readDoubleLE(off + 12);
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
      if (m1.l[i] <= slPx) {
        return { status: "SL_HIT", exitIdx: i, closeSec: m1.t[i], closePx: slPx, rawPnl: -slRaw, pnlUSD: ROUND(-slRaw * lotScale), entryPx: entry, tpPx, slPx, openSec };
      }
      if (m1.h[i] >= tpPx) {
        return { status: "TP_HIT", exitIdx: i, closeSec: m1.t[i], closePx: tpPx, rawPnl: tpRaw, pnlUSD: ROUND(tpRaw * lotScale), entryPx: entry, tpPx, slPx, openSec };
      }
    } else {
      if (m1.h[i] >= slPx) {
        return { status: "SL_HIT", exitIdx: i, closeSec: m1.t[i], closePx: slPx, rawPnl: -slRaw, pnlUSD: ROUND(-slRaw * lotScale), entryPx: entry, tpPx, slPx, openSec };
      }
      if (m1.l[i] <= tpPx) {
        return { status: "TP_HIT", exitIdx: i, closeSec: m1.t[i], closePx: tpPx, rawPnl: tpRaw, pnlUSD: ROUND(tpRaw * lotScale), entryPx: entry, tpPx, slPx, openSec };
      }
    }
  }
  const cl = m1.c[endIdx];
  const rawPnl = isBuy ? (cl - entry - spreadRaw) : (entry - cl - spreadRaw);
  const stillOpen = (entryIdx + maxHoldMin) >= n;
  return {
    status: stillOpen ? "OPEN" : "TIME_EXIT",
    exitIdx: endIdx,
    closeSec: m1.t[endIdx],
    closePx: cl,
    rawPnl,
    pnlUSD: ROUND(rawPnl * lotScale),
    entryPx: entry,
    tpPx,
    slPx,
    openSec
  };
}

function parseIsoDateToSec(dateStr, isEnd = false) {
  if (!dateStr) return 0;
  const m = String(dateStr).trim().match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (!m) return 0;
  const ms = Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), isEnd ? 23 : 0, isEnd ? 59 : 0, isEnd ? 59 : 0);
  // Input dates from viewer default to GST; subtract 4h conservatively only when caller specifies
  return Math.floor(ms / 1000);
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
  const lotScale = safeLot * 1.0; // BTCUSDm: $100 raw * 0.01 lot = $1.00

  let fromSec = 0, toSec = 0;
  if (!fullHistory) {
    const off = tz === "server" ? 0 : GST_OFFSET_SEC;
    if (dateFrom) fromSec = Math.max(0, parseIsoDateToSec(dateFrom, false) - off);
    if (dateTo) toSec = Math.max(0, parseIsoDateToSec(dateTo, true) - off);
  }
  const effFrom = fromSec > 0 ? fromSec : m1.t[0];
  const effTo = toSec > 0 ? toSec : m1.t[m1.count - 1];
  const splitSec = m1.t[Math.floor(m1.count * 0.65)]; // Fixed global 65/35 chronological split (Feb-Sep vs Sep-Dec)

  const enabledSet = Array.isArray(enabledIds) && enabledIds.length ? new Set(enabledIds) : null;
  const allTrades = [];
  const patternSummaries = [];

  for (const pat of AI_PATTERNS) {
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

    for (let i = startI; i < bars.count - 1; i++) {
      const nextBarSec = bars.t[i + 1];
      if (nextBarSec < effFrom) continue;
      if (nextBarSec > effTo) break;
      if (i - lastSignalBar < pat.cooldownBars) continue;

      const r0 = ind.rng[i];
      if (r0 <= 0) continue;
      const b0 = ind.body[i];
      const br0 = b0 / r0;
      const d0 = ind.dir[i];
      const a = Math.max(pat.tf === 1 ? 10 : 20, ind.atr20[i - 1]);
      const rel0 = r0 / a;
      const dtGst = new Date((bars.t[i] + GST_OFFSET_SEC) * 1000);
      const hG = dtGst.getUTCHours();
      const minG = dtGst.getUTCMinutes();

      let matched = false;
      let detail = "";

      if (pat.id === "AIPAT_M15_PB_SELL") {
        const dn = ind.eF[i] < ind.eM[i] && ind.eM[i] < ind.eS[i];
        if (dn && ind.dir[i - 2] === 1 && ind.dir[i - 1] === 1 && d0 === -1 && br0 >= 0.55) {
          matched = true;
          detail = `EMA20<60<200 | 2 green pullback -> red Rng=$${ROUND(r0, 0)} (${ROUND(rel0, 1)}x ATR), Body=${ROUND(br0 * 100, 0)}%`;
        }
      } else if (pat.id === "AIPAT_M15_FU_IMP_BUY") {
        const r1 = ind.rng[i - 1], b1 = ind.body[i - 1];
        const br1 = r1 > 0 ? b1 / r1 : 0;
        if ((r1 / a) >= 1.5 && br1 >= 0.60 && ind.dir[i - 1] === 1 && d0 === 1 && br0 >= 0.55 && bars.c[i] > bars.h[i - 1]) {
          matched = true;
          detail = `Bar1 ${ROUND(r1 / a, 1)}x ATR (${ROUND(br1 * 100, 0)}% body) -> Bar2 close>${ROUND(bars.h[i - 1], 1)} (Body=${ROUND(br0 * 100, 0)}%)`;
        }
      } else if (pat.id === "AIPAT_M15_NY_BRK20_FADE") {
        if (hG >= 14 && hG <= 21 && rel0 >= 1.2 && br0 >= 0.60) {
          let hi20 = -1;
          for (let k = i - 20; k < i; k++) if (bars.h[k] > hi20) hi20 = bars.h[k];
          if (bars.c[i] > hi20) {
            matched = true;
            detail = `NY ${String(hG).padStart(2, "0")}:${String(minG).padStart(2, "0")} GST | Broke 20-bar Hi $${ROUND(hi20, 1)} (Rng=$${ROUND(r0, 0)}, ${ROUND(rel0, 1)}x ATR, Body=${ROUND(br0 * 100, 0)}%) -> FADE SELL`;
          }
        }
      } else if (pat.id === "AIPAT_M15_ASIA_EXP_BUY") {
        if (hG < 8 && rel0 >= 1.8 && br0 >= 0.65 && d0 === 1) {
          matched = true;
          detail = `Asia ${String(hG).padStart(2, "0")}:${String(minG).padStart(2, "0")} GST | Bull Exp Rng=$${ROUND(r0, 0)} (${ROUND(rel0, 1)}x ATR), Body=${ROUND(br0 * 100, 0)}%`;
        }
      } else if (pat.id === "AIPAT_M1_ASIA_UP_FADE") {
        const up = ind.eF[i] > ind.eM[i] && ind.eM[i] > ind.eS[i] && bars.c[i] > ind.eF[i];
        if (hG < 8 && up && rel0 >= 1.5 && rel0 < 2.5 && br0 >= 0.65 && d0 === 1) {
          matched = true;
          detail = `Asia Uptrend ${String(hG).padStart(2, "0")}:${String(minG).padStart(2, "0")} GST | Spike Rng=$${ROUND(r0, 0)} (${ROUND(rel0, 1)}x ATR), Body=${ROUND(br0 * 100, 0)}% -> FADE SELL`;
        }
      } else if (pat.id === "AIPAT_M5_NY_HHMM_SELL") {
        if (hG >= 16 && hG <= 21 && (minG === 0 || minG === 30) && rel0 >= 1.4 && br0 >= 0.65 && d0 === -1) {
          matched = true;
          detail = `NY :${String(minG).padStart(2, "0")} Bar (${String(hG).padStart(2, "0")}:${String(minG).padStart(2, "0")} GST) | Bear Exp Rng=$${ROUND(r0, 0)} (${ROUND(rel0, 1)}x ATR), Body=${ROUND(br0 * 100, 0)}%`;
        }
      } else if (pat.id === "AIPAT_M5_FAIL_IMP_SELL") {
        const r1 = ind.rng[i - 1], b1 = ind.body[i - 1];
        const br1 = r1 > 0 ? b1 / r1 : 0;
        const mid1 = (bars.o[i - 1] + bars.c[i - 1]) / 2;
        if ((r1 / a) >= 1.8 && br1 >= 0.60 && ind.dir[i - 1] === 1 && d0 === -1 && br0 >= 0.50 && bars.c[i] < mid1) {
          matched = true;
          detail = `Bar1 bull ${ROUND(r1 / a, 1)}x ATR -> Bar2 red close<mid $${ROUND(mid1, 1)} (Body=${ROUND(br0 * 100, 0)}%)`;
        }
      } else if (pat.id === "AIPAT_M1_RAW300_BUY") {
        if (r0 >= 300 && d0 === 1) {
          matched = true;
          detail = `M1 Bull Spike Rng=$${ROUND(r0, 0)} (>= $300 raw), Body=${ROUND(br0 * 100, 0)}%`;
        }
      }

      if (!matched) continue;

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

      if (!enabledSet || enabledSet.has(pat.id)) {
        allTrades.push({
          patternId: pat.id,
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
        });
      }
    }

    let winMo = 0, totMo = 0;
    for (const [, v] of months) { totMo++; if (v > 0) winMo++; }
    patternSummaries.push({
      id: pat.id,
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
      monthly: Object.fromEntries(Array.from(months.entries()).sort().map(([k, v]) => [k, ROUND(v)]))
    });
  }

  // Chronological portfolio curve for enabled patterns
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

  // Keep open trades + newest closed trades (up to maxTradesReturned)
  const sortedNewest = [...allTrades].reverse();
  const openFirst = sortedNewest.filter(t => t.status === "OPEN");
  const closedRest = sortedNewest.filter(t => t.status !== "OPEN");
  const returnedTrades = [...openFirst, ...closedRest].slice(0, Math.max(100, Math.min(4000, maxTradesReturned)));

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
    patterns: patternSummaries,
    equityCurve: equityCurve.length > 300
      ? equityCurve.filter((_, i) => i % Math.ceil(equityCurve.length / 300) === 0 || i === equityCurve.length - 1)
      : equityCurve,
    totalTradesMatching: allTrades.length,
    trades: returnedTrades
  };
}

module.exports = {
  AI_PATTERNS,
  runAiPatternLab
};
