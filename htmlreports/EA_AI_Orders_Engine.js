"use strict";

const fs = require("node:fs/promises");
const path = require("node:path");

const GST_OFFSET_MS = 4 * 60 * 60 * 1000;
const MEMORY_SCHEMA_VERSION = 1;
const MAX_OBSERVATIONS = 80;
const MAX_LEARNED_RUNS = 200;

function round2(n) {
  return Number.isFinite(n) ? Number(n.toFixed(2)) : 0;
}

function round1(n) {
  return Number.isFinite(n) ? Number(n.toFixed(1)) : 0;
}

function formatUtcTime(ms) {
  if (!Number.isFinite(ms) || ms <= 0) return "";
  return new Date(ms).toISOString().slice(0, 19).replace("T", " ");
}

function formatGstFromSrvSec(srvSec) {
  if (!Number.isFinite(srvSec) || srvSec <= 0) return "";
  return formatUtcTime(srvSec * 1000 + GST_OFFSET_MS);
}

function safeNum(v, fallback = 0) {
  const n = Number(v);
  return Number.isFinite(n) ? n : fallback;
}

function inferUsdPerRawPerLot(orders) {
  const ratios = [];
  for (const o of orders || []) {
    const lots = safeNum(o.lots, 0);
    const diff = Math.abs(safeNum(o.closePrice, 0) - safeNum(o.openPrice, 0));
    const pnl = Math.abs(safeNum(o.netProfit, 0));
    if (lots > 0 && diff >= 25 && pnl >= 0.2) {
      const r = pnl / (diff * lots);
      if (Number.isFinite(r) && r >= 0.1 && r <= 1000) ratios.push(r);
    }
  }
  if (!ratios.length) return 1.0; // BTCUSDm default: $100 raw * 0.01 lot = $1.00
  ratios.sort((a, b) => a - b);
  return Number(ratios[Math.floor(ratios.length / 2)].toFixed(4));
}

function bucketEmaDist(d) {
  const v = Math.abs(safeNum(d, 0));
  if (v < 200) return "0-200";
  if (v < 600) return "200-600";
  if (v < 1200) return "600-1200";
  if (v < 2500) return "1200-2500";
  return "2500+";
}

function bucketHourSession(hourStr) {
  const h = Number(hourStr);
  if (!Number.isFinite(h)) return "UNK";
  if (h >= 0 && h < 8) return "Asia 00-07";
  if (h >= 8 && h < 14) return "London 08-13";
  if (h >= 14 && h < 22) return "NY 14-21";
  return "Late 22-23";
}

function bucketLot(lots) {
  const l = safeNum(lots, 0);
  if (l <= 0.011) return "0.01";
  if (l <= 0.021) return "0.02";
  if (l <= 0.041) return "0.03-0.04";
  return "0.05+";
}

function bucketOsc(osc) {
  const v = safeNum(osc, 0);
  if (v <= 0) return "UNK";
  if (v < 1000) return "<1000";
  if (v < 2500) return "1000-2500";
  if (v < 4500) return "2500-4500";
  return "4500+";
}

function isOrderWin(o) {
  return safeNum(o.netProfit, 0) > 0.05 || Boolean(o.rescuedInBasket);
}

function isOrderPureLoss(o) {
  return safeNum(o.netProfit, 0) < -0.05 && !o.rescuedInBasket;
}

function normalizeGateShort(gate, headline) {
  const raw = String(gate || headline || "UNKNOWN")
    .replace(/^(BUY|SELL)\s+BLOCKED\s*\|\s*/i, "")
    .replace(/^SSL PROFIT REENTRY (BUY|SELL) BLOCKED\s*\|\s*/i, "REENTRY ")
    .replace(/\s+/g, " ")
    .trim();
  return raw || "UNKNOWN";
}

function extractBlockedPrice(b) {
  const reason = String(b.reason || "");
  const mProp = reason.match(/Proposed\s*=\s*([0-9]+(?:\.[0-9]+)?)/i);
  if (mProp) return Number(mProp[1]);
  const mAt = reason.match(/@\s*([0-9]{3,}(?:\.[0-9]+)?)/);
  if (mAt) return Number(mAt[1]);
  const mLvl = reason.match(/Lvl\s*=\s*([0-9]+(?:\.[0-9]+)?)/i);
  if (mLvl) return Number(mLvl[1]);
  return 0;
}

function parseExitActor(o) {
  const fn = String(o.closingFunction || "").trim();
  const er = String(o.exitReason || "").trim();
  const mSet = er.match(/\[SetBy:([^\s\-\]]+)/i);
  if (mSet) return `${fn || "CLOSE"} (${mSet[1]})`;
  const lmc = String(o.lastModifyCaller || "").trim();
  if (/TRAILING|BREAKEVEN/i.test(fn) && lmc) return `${fn} (${lmc})`;
  return fn || "OTHER";
}

function extractOrderFeatures(o) {
  return {
    family: o.commentFamily || "OTHER",
    dir: (o.type === "BUY" || o.type === "SELL") ? o.type : "OTHER",
    regime: o.oscRegime || "UNKNOWN",
    ema: bucketEmaDist(o.openEmaDist),
    session: bucketHourSession(o.openHourGst),
    hour: String(o.openHourGst || "00").padStart(2, "0"),
    lot: bucketLot(o.lots),
    osc: bucketOsc(o.oscRangeUSD),
    caller: String(o.createCaller || "UNKNOWN").trim() || "UNKNOWN",
    signal: String(o.normalizedComment || o.orderComment || "OTHER").trim() || "OTHER"
  };
}

function scoreAndClassifyGroup(stats, baseWinRate, crossEnvStats) {
  const n = stats.trades;
  const wins = stats.wins;
  const losses = stats.losses;
  const winRate = n > 0 ? (wins / n) * 100 : 0;
  const priorW = 10;
  const baseP = Math.max(0.05, Math.min(0.95, baseWinRate / 100));
  const bayesP = (wins + priorW * baseP) / (n + priorW);
  const bayesWR = bayesP * 100;
  const avgWin = stats.winCountRaw > 0 ? stats.grossProfit / stats.winCountRaw : 0;
  const avgLoss = stats.lossCountRaw > 0 ? stats.grossLoss / stats.lossCountRaw : 0;
  const payoffRatio = avgLoss > 0 ? avgWin / avgLoss : (avgWin > 0 ? 5.0 : 0);
  const pf = stats.grossLoss > 0 ? stats.grossProfit / stats.grossLoss : (stats.grossProfit > 0 ? 9.99 : 0);
  const ev = n > 0 ? stats.netProfit / n : 0;
  const ev01 = stats.lotsSum > 0 ? (stats.netProfit / (stats.lotsSum * 100)) : ev;
  const lossRateTail = n > 0 ? (stats.bigLoss10 / n) : 0;
  const holdPenalty = Math.min(18, Math.max(0, (stats.maxHoldMin - 360) / 120));

  // Composite 0-100 AI score combining Bayesian win rate, PF, EV, sample confidence, tail risk
  let score = 50;
  score += (bayesWR - baseWinRate) * 1.15;
  score += Math.max(-22, Math.min(26, (Math.min(pf, 4.0) - 1.0) * 14));
  score += Math.max(-18, Math.min(20, ev01 * 12));
  score -= lossRateTail * 45;
  score -= holdPenalty * 0.4;
  if (n < 5) score = 50 + (score - 50) * 0.35;
  else if (n < 12) score = 50 + (score - 50) * 0.65;
  score = Math.max(0, Math.min(100, Math.round(score)));

  const confidence = n >= 30 ? "HIGH" : n >= 10 ? "MED" : "LOW";
  let verdict = "WAIT";
  if (n >= 5 && score >= 62 && ev > 0.05 && pf >= 1.25) verdict = "CREATE";
  else if (n >= 5 && (score >= 48 || ev >= 0) && pf >= 0.95) verdict = "CAUTION";
  else if (n >= 8 && (score < 38 || (ev < -0.5 && pf < 0.75))) verdict = "AVOID";
  else verdict = "WAIT";

  // Check cross-environment agreement from persisted memory
  let crossEnvNote = "Current run only";
  let crossEnvAgree = "SINGLE";
  if (crossEnvStats) {
    const envs = ["TESTER", "DEMO", "LIVE"];
    const active = envs.filter(e => crossEnvStats[e] && crossEnvStats[e].trades >= 3);
    if (active.length >= 2) {
      const evs = active.map(e => crossEnvStats[e].netProfit / crossEnvStats[e].trades);
      const allPos = evs.every(x => x > 0);
      const allNeg = evs.every(x => x < 0);
      crossEnvAgree = allPos ? "AGREE_WIN" : (allNeg ? "AGREE_LOSS" : "MIXED");
      crossEnvNote = active.map(e => `${e}: ${crossEnvStats[e].trades}t ${crossEnvStats[e].netProfit >= 0 ? "+" : ""}$${crossEnvStats[e].netProfit.toFixed(2)}`).join(" | ");
    } else if (active.length === 1) {
      const e = active[0];
      crossEnvNote = `Memory ${e}: ${crossEnvStats[e].trades}t ${crossEnvStats[e].netProfit >= 0 ? "+" : ""}$${crossEnvStats[e].netProfit.toFixed(2)}`;
    }
  }

  // Build plain-English "Why"
  const reasons = [];
  const wrDiff = winRate - baseWinRate;
  if (Math.abs(wrDiff) >= 3) {
    reasons.push(`WR ${round1(winRate)}% (${wrDiff >= 0 ? "+" : ""}${round1(wrDiff)}pp vs base)`);
  } else {
    reasons.push(`WR ${round1(winRate)}% (near base ${round1(baseWinRate)}%)`);
  }
  if (stats.grossLoss > 0) {
    reasons.push(`PF ${round2(pf)}, EV ${ev >= 0 ? "+" : ""}$${round2(ev)}/t`);
  } else if (stats.grossProfit > 0) {
    reasons.push(`0 losing trades (+$${round2(stats.grossProfit)})`);
  }
  if (stats.bigLoss10 > 0) {
    reasons.push(`${stats.bigLoss10} loss >= $10`);
  }
  if (stats.maxHoldMin >= 360) {
    reasons.push(`max hold ${Math.round(stats.maxHoldMin / 60)}h`);
  }
  if (payoffRatio > 0 && avgLoss > 0) {
    if (payoffRatio < 0.45 && verdict !== "CREATE") reasons.push(`weak R:R ${round2(payoffRatio)} (avg L $${round2(avgLoss)})`);
    else if (payoffRatio >= 1.2) reasons.push(`strong R:R ${round2(payoffRatio)}`);
  }
  if (n < 10) reasons.push(`small sample (n=${n})`);
  if (crossEnvAgree === "AGREE_WIN") reasons.push("confirmed across envs");
  if (crossEnvAgree === "AGREE_LOSS") reasons.push("loses across envs");

  return {
    key: stats.key,
    label: stats.label,
    dimension: stats.dimension,
    trades: n,
    wins,
    losses,
    winRate: round1(winRate),
    bayesWinRate: round1(bayesWR),
    avgWin: round2(avgWin),
    avgLoss: round2(avgLoss),
    payoffRatio: round2(payoffRatio),
    profitFactor: round2(pf),
    evPerTrade: round2(ev),
    evPer01Lot: round2(ev01),
    netProfit: round2(stats.netProfit),
    grossProfit: round2(stats.grossProfit),
    grossLoss: round2(stats.grossLoss),
    bigLoss10: stats.bigLoss10,
    maxHoldMin: round1(stats.maxHoldMin),
    score,
    verdict,
    confidence,
    crossEnvAgree,
    crossEnvNote,
    why: reasons.join("; ")
  };
}

function buildSituationGroups(orders, baseWinRate, memorySituations) {
  const dims = [
    { name: "composite", keyFn: f => `${f.family}|${f.dir}|${f.regime}`, labelFn: f => `${f.family} · ${f.dir} · ${f.regime}` },
    { name: "emaSetup", keyFn: f => `${f.family}|${f.dir}|EMA:${f.ema}`, labelFn: f => `${f.family} · ${f.dir} · EMA ${f.ema}` },
    { name: "session", keyFn: f => `${f.family}|${f.session}`, labelFn: f => `${f.family} · ${f.session}` },
    { name: "signal", keyFn: f => `${f.signal}|${f.dir}`, labelFn: f => `${f.signal} · ${f.dir}` }
  ];
  const out = {};
  for (const dim of dims) {
    const map = new Map();
    for (const o of orders) {
      const f = extractOrderFeatures(o);
      const k = dim.keyFn(f);
      if (!map.has(k)) {
        map.set(k, {
          key: k,
          label: dim.labelFn(f),
          dimension: dim.name,
          trades: 0,
          wins: 0,
          losses: 0,
          winCountRaw: 0,
          lossCountRaw: 0,
          netProfit: 0,
          grossProfit: 0,
          grossLoss: 0,
          lotsSum: 0,
          bigLoss10: 0,
          maxHoldMin: 0
        });
      }
      const s = map.get(k);
      const pnl = safeNum(o.netProfit, 0);
      const dur = safeNum(o.durationMin, 0);
      s.trades++;
      s.netProfit += pnl;
      s.lotsSum += Math.max(0.01, safeNum(o.lots, 0.01));
      if (isOrderWin(o)) s.wins++;
      else if (isOrderPureLoss(o)) s.losses++;
      if (pnl > 0) { s.winCountRaw++; s.grossProfit += pnl; }
      else if (pnl < 0) { s.lossCountRaw++; s.grossLoss += Math.abs(pnl); }
      if (pnl <= -10) s.bigLoss10++;
      if (dur > s.maxHoldMin) s.maxHoldMin = dur;
    }
    const list = [];
    for (const st of map.values()) {
      const memRow = dim.name === "composite" && memorySituations ? memorySituations[st.key] : null;
      list.push(scoreAndClassifyGroup(st, baseWinRate, memRow));
    }
    list.sort((a, b) => (b.score - a.score) || (b.netProfit - a.netProfit) || (b.trades - a.trades));
    out[dim.name] = list;
  }
  return out;
}

function trainNaiveBayesModel(orders) {
  const chron = [...orders].sort((a, b) => (safeNum(a.closeMsSrv, 0) - safeNum(b.closeMsSrv, 0)) || (a.ticket - b.ticket));
  const n = chron.length;
  if (n < 12) {
    return {
      available: false,
      note: `Need at least 12 closed trades to train & validate the self-learning model (currently ${n}).`,
      trainCount: n,
      holdoutCount: 0,
      trainAccuracy: 0,
      holdoutAccuracy: 0,
      baselineWinRate: n ? round1((chron.filter(isOrderWin).length / n) * 100) : 0,
      precisionCreate: 0,
      calibration: [],
      topPositiveDrivers: [],
      topNegativeDrivers: []
    };
  }

  const featureKeys = ["family", "dir", "regime", "ema", "session", "lot", "osc", "caller"];
  const splitIdx = Math.max(8, Math.floor(n * 0.7));
  const trainSet = chron.slice(0, splitIdx);
  const holdoutSet = chron.slice(splitIdx);

  const fit = (rows) => {
    let winTotal = 0, lossTotal = 0;
    const featCounts = {};
    const featValues = {};
    for (const fk of featureKeys) {
      featCounts[fk] = new Map();
      featValues[fk] = new Set();
    }
    for (const o of rows) {
      const win = isOrderWin(o);
      if (win) winTotal++; else lossTotal++;
      const f = extractOrderFeatures(o);
      for (const fk of featureKeys) {
        const val = f[fk];
        featValues[fk].add(val);
        if (!featCounts[fk].has(val)) featCounts[fk].set(val, { w: 0, l: 0, net: 0, n: 0 });
        const c = featCounts[fk].get(val);
        c.n++;
        c.net += safeNum(o.netProfit, 0);
        if (win) c.w++; else c.l++;
      }
    }
    return { winTotal, lossTotal, total: rows.length, featCounts, featValues };
  };

  const predictProb = (model, o) => {
    const f = extractOrderFeatures(o);
    let logOdds = Math.log((model.winTotal + 1) / (model.lossTotal + 1));
    // Gentle dampening weight across correlated features prevents overconfident 0.9999 probs
    const wgt = 0.62;
    for (const fk of featureKeys) {
      const val = f[fk];
      const k = Math.max(2, model.featValues[fk].size);
      const c = model.featCounts[fk].get(val) || { w: 0, l: 0 };
      const pW = (c.w + 1.5) / (model.winTotal + 1.5 * k);
      const pL = (c.l + 1.5) / (model.lossTotal + 1.5 * k);
      logOdds += wgt * Math.log(pW / pL);
    }
    return 1 / (1 + Math.exp(-Math.max(-8, Math.min(8, logOdds))));
  };

  const trainModel = fit(trainSet);
  const evalSet = (model, rows) => {
    let correct = 0;
    let predWin = 0, predWinActualWin = 0;
    const calBuckets = [
      { label: "< 45% (Avoid)", min: 0, max: 0.45, trades: 0, wins: 0, net: 0 },
      { label: "45-60% (Wait)", min: 0.45, max: 0.60, trades: 0, wins: 0, net: 0 },
      { label: "60-75% (Caution/Create)", min: 0.60, max: 0.75, trades: 0, wins: 0, net: 0 },
      { label: "75%+ (High Conf. Create)", min: 0.75, max: 1.01, trades: 0, wins: 0, net: 0 }
    ];
    for (const o of rows) {
      const p = predictProb(model, o);
      const actual = isOrderWin(o);
      const pred = p >= 0.5;
      if (pred === actual) correct++;
      if (p >= 0.65) { predWin++; if (actual) predWinActualWin++; }
      const b = calBuckets.find(x => p >= x.min && p < x.max) || calBuckets[calBuckets.length - 1];
      b.trades++;
      if (actual) b.wins++;
      b.net += safeNum(o.netProfit, 0);
    }
    return {
      accuracy: rows.length ? round1((correct / rows.length) * 100) : 0,
      precisionCreate: predWin ? round1((predWinActualWin / predWin) * 100) : 0,
      predCreateCount: predWin,
      calibration: calBuckets.map(b => ({
        label: b.label,
        trades: b.trades,
        wins: b.wins,
        actualWinRate: b.trades ? round1((b.wins / b.trades) * 100) : 0,
        netProfit: round2(b.net),
        avgNet: b.trades ? round2(b.net / b.trades) : 0
      }))
    };
  };

  const trainEval = evalSet(trainModel, trainSet);
  const holdoutEval = evalSet(trainModel, holdoutSet);
  const fullModel = fit(chron);
  const baseP = (fullModel.winTotal + 1) / (fullModel.total + 2);
  const baseLogOdds = Math.log(baseP / (1 - baseP));

  const drivers = [];
  for (const fk of featureKeys) {
    const k = Math.max(2, fullModel.featValues[fk].size);
    for (const [val, c] of fullModel.featCounts[fk].entries()) {
      if (c.n < 5) continue;
      const pW = (c.w + 1.5) / (fullModel.winTotal + 1.5 * k);
      const pL = (c.l + 1.5) / (fullModel.lossTotal + 1.5 * k);
      const logLift = Math.log(pW / pL);
      const wr = (c.w / c.n) * 100;
      const ev = c.net / c.n;
      drivers.push({
        feature: fk,
        value: val,
        label: `${fk}=${val}`,
        trades: c.n,
        winRate: round1(wr),
        netProfit: round2(c.net),
        evPerTrade: round2(ev),
        logLift: Number(logLift.toFixed(3)),
        impactPct: round1((1 / (1 + Math.exp(-(baseLogOdds + logLift))) - baseP) * 100)
      });
    }
  }
  const pos = [...drivers].filter(d => d.logLift > 0.05).sort((a, b) => (b.logLift * Math.log(b.trades + 1)) - (a.logLift * Math.log(a.trades + 1))).slice(0, 10);
  const neg = [...drivers].filter(d => d.logLift < -0.05).sort((a, b) => (a.logLift * Math.log(a.trades + 1)) - (b.logLift * Math.log(b.trades + 1))).slice(0, 10);

  return {
    available: true,
    note: `Trained on oldest 70% (${trainSet.length} trades), validated out-of-sample on newest 30% (${holdoutSet.length} trades).`,
    trainCount: trainSet.length,
    holdoutCount: holdoutSet.length,
    trainAccuracy: trainEval.accuracy,
    holdoutAccuracy: holdoutEval.accuracy,
    baselineWinRate: round1((fullModel.winTotal / fullModel.total) * 100),
    precisionCreate: holdoutEval.precisionCreate,
    predCreateCount: holdoutEval.predCreateCount,
    calibration: holdoutEval.calibration,
    topPositiveDrivers: pos,
    topNegativeDrivers: neg
  };
}

function buildDriftMonitor(orders, baseWinRate, baseEv) {
  const chron = [...orders].sort((a, b) => (safeNum(a.closeMsSrv, 0) - safeNum(b.closeMsSrv, 0)) || (a.ticket - b.ticket));
  const winSize = Math.min(25, chron.length);
  if (winSize < 10) {
    return {
      status: "INSUFFICIENT_DATA",
      recentTrades: winSize,
      recentWinRate: winSize ? round1((chron.filter(isOrderWin).length / winSize) * 100) : 0,
      recentNet: round2(chron.reduce((s, o) => s + safeNum(o.netProfit, 0), 0)),
      recentEv: winSize ? round2(chron.reduce((s, o) => s + safeNum(o.netProfit, 0), 0) / winSize) : 0,
      winRateDelta: 0,
      evDelta: 0,
      summary: `Need >=10 closed trades for drift monitoring (currently ${winSize}).`
    };
  }
  const recent = chron.slice(-winSize);
  const rWins = recent.filter(isOrderWin).length;
  const rNet = recent.reduce((s, o) => s + safeNum(o.netProfit, 0), 0);
  const rWR = (rWins / winSize) * 100;
  const rEv = rNet / winSize;
  const wrDelta = rWR - baseWinRate;
  const evDelta = rEv - baseEv;
  let status = "STABLE";
  if (wrDelta >= 7 || evDelta >= 0.35) status = "IMPROVING";
  else if (wrDelta <= -8 || evDelta <= -0.45) status = "DEGRADING";

  return {
    status,
    recentTrades: winSize,
    recentWinRate: round1(rWR),
    recentNet: round2(rNet),
    recentEv: round2(rEv),
    winRateDelta: round1(wrDelta),
    evDelta: round2(evDelta),
    summary: `Last ${winSize} trades: ${round1(rWR)}% WR (${wrDelta >= 0 ? "+" : ""}${round1(wrDelta)}pp vs baseline), Net ${rNet >= 0 ? "+" : ""}$${round2(rNet)} (EV ${rEv >= 0 ? "+" : ""}$${round2(rEv)}/t).`
  };
}

// Binary search first candle index with candle[0] >= targetSec
function findCandleIndex(candles, targetSec) {
  let lo = 0, hi = candles.length - 1, ans = candles.length;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    if (candles[mid][0] >= targetSec) { ans = mid; hi = mid - 1; }
    else lo = mid + 1;
  }
  return ans;
}

function replayDirection(candles, startIdx, endSec, entryPx, dir, spreadRaw, thresholdRaw) {
  const spreadAdj = Math.max(0, spreadRaw);
  const isBuy = dir === "BUY";
  let mfeRaw = 0;
  let maeRaw = 0;
  let endRaw = 0;
  let hitTargetFirst = 0; // 1 = favorable first, -1 = adverse first, 0 = neither
  let peakMfeBeforeAdv = 0;
  let advHitBeforeFav = false;
  let lastClose = entryPx;
  let barsChecked = 0;

  for (let i = startIdx; i < candles.length; i++) {
    const bar = candles[i];
    if (bar[0] > endSec) break;
    barsChecked++;
    const hi = bar[2];
    const lo = bar[3];
    const cl = bar[4];
    lastClose = cl;

    const fav = isBuy ? (hi - entryPx - spreadAdj) : (entryPx - lo - spreadAdj);
    const adv = isBuy ? (lo - entryPx - spreadAdj) : (entryPx - hi - spreadAdj);

    if (fav > mfeRaw) mfeRaw = fav;
    if (adv < maeRaw) maeRaw = adv;

    if (hitTargetFirst === 0) {
      if (adv <= -thresholdRaw) {
        hitTargetFirst = -1;
        advHitBeforeFav = true;
      } else if (fav >= thresholdRaw) {
        hitTargetFirst = 1;
      }
    }
    if (!advHitBeforeFav && fav > peakMfeBeforeAdv) {
      peakMfeBeforeAdv = fav;
    }
  }
  if (!barsChecked) return null;
  endRaw = isBuy ? (lastClose - entryPx - spreadAdj) : (entryPx - lastClose - spreadAdj);
  return {
    mfeRaw,
    maeRaw,
    endRaw,
    peakMfeBeforeAdv,
    hitTargetFirst,
    barsChecked
  };
}

function analyzeBlockedMissedProfit({ blockedEvents, candles, candleTfMin, horizonMin, baseLot, usdPerRawPerLot, spreadRaw }) {
  if (!candles || candles.length < 5) {
    return { available: false, reason: "No overlapping MT4 .hst candles available for forward blocked-order replay.", summary: null, byGate: [], topMissed: [], topSaved: [] };
  }
  const thresholdRaw = 200; // $200 raw move = $2.00 at 0.01 lot
  const lotScale = baseLot * usdPerRawPerLot;
  const horizonSec = horizonMin * 60;
  const dedupMs = 5 * 60 * 1000;
  const lastSeenByKey = new Map();

  const chron = [...(blockedEvents || [])]
    .filter(b => (b.direction === "BUY" || b.direction === "SELL") && Number.isFinite(b.msSrv) && b.msSrv > 0)
    .sort((a, b) => a.msSrv - b.msSrv);

  let rawCount = chron.length;
  let uniqueSetups = 0;
  let evaluated = 0;
  let missedWins = 0, savedLosses = 0, chopNeutral = 0;
  let missedProfitUSD = 0, savedLossUSD = 0, peakMfeTotalUSD = 0;

  const gateMap = new Map();
  const sampleEvents = [];
  const capUnique = 2500;
  const stride = chron.length > 10000 ? 2 : 1; // keep huge runs snappy

  for (let idx = 0; idx < chron.length; idx += stride) {
    const b = chron[idx];
    const gate = normalizeGateShort(b.gate, b.headline);
    const dKey = `${b.direction}|${gate}`;
    const prevMs = lastSeenByKey.get(dKey) || 0;
    if (b.msSrv - prevMs < dedupMs) {
      if (gateMap.has(gate)) gateMap.get(gate).rawBlocks++;
      continue;
    }
    lastSeenByKey.set(dKey, b.msSrv);
    uniqueSetups++;
    if (!gateMap.has(gate)) {
      gateMap.set(gate, {
        gate,
        rawBlocks: 0,
        uniqueSetups: 0,
        evaluated: 0,
        missedWins: 0,
        savedLosses: 0,
        chopNeutral: 0,
        missedProfitUSD: 0,
        savedLossUSD: 0,
        peakMfeUSD: 0,
        sumEndUSD: 0
      });
    }
    const g = gateMap.get(gate);
    g.rawBlocks++;
    g.uniqueSetups++;
    if (evaluated >= capUnique) continue;

    const srvSec = Math.floor(b.msSrv / 1000);
    let cIdx = findCandleIndex(candles, srvSec);
    if (cIdx >= candles.length) cIdx = candles.length - 1;
    // Allow matching current enclosing bar
    if (cIdx > 0 && candles[cIdx][0] > srvSec && srvSec - candles[cIdx - 1][0] <= candleTfMin * 60) {
      cIdx--;
    }
    const refBar = candles[cIdx];
    if (!refBar || Math.abs(refBar[0] - srvSec) > Math.max(900, candleTfMin * 120)) continue;

    const parsedPx = extractBlockedPrice(b);
    const entryPx = (parsedPx > 0 && Math.abs(parsedPx - refBar[1]) / refBar[1] < 0.08) ? parsedPx : refBar[1];
    const rep = replayDirection(candles, cIdx, srvSec + horizonSec, entryPx, b.direction, spreadRaw, thresholdRaw);
    if (!rep) continue;

    evaluated++;
    g.evaluated++;

    // Symmetric realistic simulation: first-hit +/-$200 raw counts exactly +/-$200 raw (apples-to-apples),
    // else horizon close. Uncapped peakMfeUSD is tracked separately for runner context.
    let simRaw = rep.endRaw;
    let outcome = "CHOP";
    if (rep.hitTargetFirst === 1) {
      simRaw = thresholdRaw;
      outcome = "MISSED_WIN";
    } else if (rep.hitTargetFirst === -1) {
      simRaw = -thresholdRaw;
      outcome = "SAVED_LOSS";
    } else if (rep.endRaw >= 100) {
      simRaw = Math.min(thresholdRaw, rep.endRaw);
      outcome = "MISSED_WIN";
    } else if (rep.endRaw <= -100) {
      simRaw = Math.max(-thresholdRaw, rep.endRaw);
      outcome = "SAVED_LOSS";
    }

    const simUSD = simRaw * lotScale;
    const peakMfeUSD = Math.max(0, rep.peakMfeBeforeAdv) * lotScale;
    g.sumEndUSD += rep.endRaw * lotScale;
    g.peakMfeUSD += peakMfeUSD;
    peakMfeTotalUSD += peakMfeUSD;

    if (outcome === "MISSED_WIN") {
      missedWins++;
      g.missedWins++;
      missedProfitUSD += Math.max(0, simUSD);
      g.missedProfitUSD += Math.max(0, simUSD);
    } else if (outcome === "SAVED_LOSS") {
      savedLosses++;
      g.savedLosses++;
      savedLossUSD += Math.abs(Math.min(0, simUSD));
      g.savedLossUSD += Math.abs(Math.min(0, simUSD));
    } else {
      chopNeutral++;
      g.chopNeutral++;
    }

    sampleEvents.push({
      timeGst: b.timeGst || formatGstFromSrvSec(srvSec),
      direction: b.direction,
      gate,
      method: b.method || "UNKNOWN",
      entryPx: round2(entryPx),
      mfeRaw: round1(rep.mfeRaw),
      maeRaw: round1(rep.maeRaw),
      endRaw: round1(rep.endRaw),
      simUSD: round2(simUSD),
      peakMfeUSD: round2(peakMfeUSD),
      outcome,
      reason: String(b.reason || "").slice(0, 140)
    });
  }

  const byGate = Array.from(gateMap.values()).map(g => {
    const netVal = g.savedLossUSD - g.missedProfitUSD;
    let verdict = "NEUTRAL";
    if (g.evaluated >= 3 && netVal >= 2) verdict = "GOOD GUARD";
    else if (g.evaluated >= 3 && netVal <= -2) verdict = "COSTING PROFIT";
    else if (g.missedWins > g.savedLosses && g.missedProfitUSD > g.savedLossUSD) verdict = "SLIGHT MISS";
    else if (g.savedLosses > g.missedWins && g.savedLossUSD > g.missedProfitUSD) verdict = "HELPFUL";
    return {
      gate: g.gate,
      rawBlocks: g.rawBlocks,
      uniqueSetups: g.uniqueSetups,
      evaluated: g.evaluated,
      missedWins: g.missedWins,
      savedLosses: g.savedLosses,
      chopNeutral: g.chopNeutral,
      missedProfitUSD: round2(g.missedProfitUSD),
      savedLossUSD: round2(g.savedLossUSD),
      netGateValueUSD: round2(netVal),
      peakMfeUSD: round2(g.peakMfeUSD),
      avgEndUSD: g.evaluated ? round2(g.sumEndUSD / g.evaluated) : 0,
      verdict
    };
  }).sort((a, b) => a.netGateValueUSD - b.netGateValueUSD || b.missedProfitUSD - a.missedProfitUSD);

  const topMissed = [...sampleEvents].filter(x => x.outcome === "MISSED_WIN").sort((a, b) => b.simUSD - a.simUSD).slice(0, 20);
  const topSaved = [...sampleEvents].filter(x => x.outcome === "SAVED_LOSS").sort((a, b) => a.simUSD - b.simUSD).slice(0, 15);

  return {
    available: true,
    horizonMin,
    baseLot,
    spreadRaw,
    thresholdRaw,
    summary: {
      rawBlocks: rawCount,
      uniqueSetups,
      evaluated,
      missedWins,
      savedLosses,
      chopNeutral,
      missedProfitUSD: round2(missedProfitUSD),
      savedLossUSD: round2(savedLossUSD),
      netGateValueUSD: round2(savedLossUSD - missedProfitUSD),
      peakMfeTotalUSD: round2(peakMfeTotalUSD)
    },
    byGate,
    topMissed,
    topSaved
  };
}

function analyzePostExitLeftOnTable({ orders, candles, candleTfMin, horizonMin, usdPerRawPerLot }) {
  if (!candles || candles.length < 5) {
    return { available: false, reason: "No overlapping MT4 .hst candles available for post-exit replay.", summary: null, byExit: [], topRunners: [] };
  }
  const thresholdRaw = 200;
  const horizonSec = horizonMin * 60;
  const exitMap = new Map();
  const runners = [];

  let evaluated = 0, earlyExits = 0, reversalsDodged = 0;
  let totalLeftUSD = 0, totalLeft01USD = 0, totalDodgedUSD = 0, totalActualNet = 0;

  for (const o of orders || []) {
    if ((o.type !== "BUY" && o.type !== "SELL") || !Number.isFinite(o.closeMsSrv) || o.closeMsSrv <= 0 || safeNum(o.closePrice, 0) <= 0) continue;
    const srvSec = Math.floor(o.closeMsSrv / 1000);
    let cIdx = findCandleIndex(candles, srvSec);
    if (cIdx >= candles.length) continue;
    if (cIdx > 0 && candles[cIdx][0] > srvSec && srvSec - candles[cIdx - 1][0] <= candleTfMin * 60) {
      cIdx--;
    }
    const refBar = candles[cIdx];
    if (!refBar || Math.abs(refBar[0] - srvSec) > Math.max(900, candleTfMin * 120)) continue;

    // 0 spread adjustment for post-exit continuation (already paid spread on open)
    const rep = replayDirection(candles, cIdx, srvSec + horizonSec, o.closePrice, o.type, 0, thresholdRaw);
    if (!rep) continue;

    const lots = Math.max(0.01, safeNum(o.lots, 0.01));
    const leftRaw = Math.max(0, rep.peakMfeBeforeAdv);
    const leftCappedRaw = Math.min(2000, leftRaw);
    const leftUSD = leftCappedRaw * lots * usdPerRawPerLot;
    const left01USD = leftCappedRaw * 0.01 * usdPerRawPerLot;
    const dodgedRaw = rep.hitTargetFirst === -1 ? Math.abs(Math.min(0, rep.maeRaw)) : 0;
    const dodgedUSD = Math.min(2000, dodgedRaw) * lots * usdPerRawPerLot;
    const isEarly = rep.hitTargetFirst === 1 || leftRaw >= thresholdRaw;
    const isDodged = rep.hitTargetFirst === -1;

    evaluated++;
    totalActualNet += safeNum(o.netProfit, 0);
    if (isEarly) {
      earlyExits++;
      totalLeftUSD += leftUSD;
      totalLeft01USD += left01USD;
    }
    if (isDodged) {
      reversalsDodged++;
      totalDodgedUSD += dodgedUSD;
    }

    const actor = parseExitActor(o);
    if (!exitMap.has(actor)) {
      exitMap.set(actor, {
        actor,
        trades: 0,
        actualNet: 0,
        earlyExits: 0,
        reversalsDodged: 0,
        leftOnTableUSD: 0,
        leftOnTable01USD: 0,
        dodgedUSD: 0,
        sumEndDeltaRaw: 0
      });
    }
    const ex = exitMap.get(actor);
    ex.trades++;
    ex.actualNet += safeNum(o.netProfit, 0);
    if (isEarly) { ex.earlyExits++; ex.leftOnTableUSD += leftUSD; ex.leftOnTable01USD += left01USD; }
    if (isDodged) { ex.reversalsDodged++; ex.dodgedUSD += dodgedUSD; }
    ex.sumEndDeltaRaw += rep.endRaw;

    if (leftUSD >= 1.5 || isEarly) {
      runners.push({
        ticket: o.ticket,
        timeGst: o.closeTimeGst || formatGstFromSrvSec(srvSec),
        type: o.type,
        lots,
        signal: o.normalizedComment || o.orderComment || "",
        exitActor: actor,
        closePrice: round2(o.closePrice),
        actualNet: round2(o.netProfit),
        extraRaw: round1(leftRaw),
        leftOnTableUSD: round2(leftUSD),
        endAfterRaw: round1(rep.endRaw),
        outcome: isDodged ? "REVERSAL_AFTER" : (isEarly ? "RAN_FURTHER" : "CHOP")
      });
    }
  }

  const byExit = Array.from(exitMap.values()).map(ex => {
    const netProtect = ex.dodgedUSD - ex.leftOnTableUSD;
    const verdict = ex.trades >= 3
      ? (netProtect >= 5 ? "SAVING EQUITY" : (netProtect <= -5 ? "EXITS EARLY" : "BALANCED"))
      : "LOW SAMPLE";
    return {
      actor: ex.actor,
      trades: ex.trades,
      actualNet: round2(ex.actualNet),
      earlyExits: ex.earlyExits,
      earlyPct: ex.trades ? round1((ex.earlyExits / ex.trades) * 100) : 0,
      reversalsDodged: ex.reversalsDodged,
      dodgedPct: ex.trades ? round1((ex.reversalsDodged / ex.trades) * 100) : 0,
      leftOnTableUSD: round2(ex.leftOnTableUSD),
      leftOnTable01USD: round2(ex.leftOnTable01USD),
      dodgedUSD: round2(ex.dodgedUSD),
      netProtectionUSD: round2(netProtect),
      avgEndDeltaRaw: ex.trades ? round1(ex.sumEndDeltaRaw / ex.trades) : 0,
      verdict
    };
  }).sort((a, b) => b.leftOnTableUSD - a.leftOnTableUSD);

  runners.sort((a, b) => b.leftOnTableUSD - a.leftOnTableUSD);

  return {
    available: true,
    horizonMin,
    summary: {
      evaluated,
      totalActualNet: round2(totalActualNet),
      earlyExits,
      earlyExitPct: evaluated ? round1((earlyExits / evaluated) * 100) : 0,
      reversalsDodged,
      reversalsDodgedPct: evaluated ? round1((reversalsDodged / evaluated) * 100) : 0,
      leftOnTableUSD: round2(totalLeftUSD),
      leftOnTable01USD: round2(totalLeft01USD),
      dodgedReversalUSD: round2(totalDodgedUSD),
      netProtectionUSD: round2(totalDodgedUSD - totalLeftUSD)
    },
    byExit,
    topRunners: runners.slice(0, 20)
  };
}

function scanUncapturedSwings({ orders, blockedEvents, candles, baseLot, usdPerRawPerLot, minSwingRaw = 1000 }) {
  if (!candles || candles.length < 15) {
    return { available: false, reason: "No overlapping MT4 .hst candles for swing opportunity scan.", count: 0, totalRawMove: 0, totalMissedUSD: 0, swings: [] };
  }
  // Aggregate into 5-minute buckets for clean swing zigzag detection
  const bucketSec = 300;
  const bars = [];
  for (const c of candles) {
    const bt = Math.floor(c[0] / bucketSec) * bucketSec;
    const last = bars.length ? bars[bars.length - 1] : null;
    if (last && last[0] === bt) {
      if (c[2] > last[2]) last[2] = c[2];
      if (c[3] < last[3]) last[3] = c[3];
      last[4] = c[4];
    } else {
      bars.push([bt, c[1], c[2], c[3], c[4]]);
    }
  }
  if (bars.length < 10) {
    return { available: true, count: 0, totalRawMove: 0, totalMissedUSD: 0, swings: [] };
  }

  // ZigZag pivot extraction (threshold = minSwingRaw)
  const pivots = [];
  let dir = 0; // 1 = seeking high, -1 = seeking low
  let hiIdx = 0, loIdx = 0;
  for (let i = 1; i < bars.length; i++) {
    if (bars[i][2] > bars[hiIdx][2]) hiIdx = i;
    if (bars[i][3] < bars[loIdx][3]) loIdx = i;
    if (dir === 0) {
      if (bars[hiIdx][2] - bars[loIdx][3] >= minSwingRaw) {
        if (hiIdx > loIdx) {
          pivots.push({ t: bars[loIdx][0], px: bars[loIdx][3], kind: "L" });
          dir = 1;
        } else {
          pivots.push({ t: bars[hiIdx][0], px: bars[hiIdx][2], kind: "H" });
          dir = -1;
        }
      }
    } else if (dir === 1) {
      if (bars[i][2] >= bars[hiIdx][2]) hiIdx = i;
      if (bars[hiIdx][2] - bars[i][3] >= minSwingRaw) {
        pivots.push({ t: bars[hiIdx][0], px: bars[hiIdx][2], kind: "H" });
        dir = -1;
        loIdx = i;
      }
    } else {
      if (bars[i][3] <= bars[loIdx][3]) loIdx = i;
      if (bars[i][2] - bars[loIdx][3] >= minSwingRaw) {
        pivots.push({ t: bars[loIdx][0], px: bars[loIdx][3], kind: "L" });
        dir = 1;
        hiIdx = i;
      }
    }
  }
  // Close final leg
  if (dir === 1 && hiIdx > 0) pivots.push({ t: bars[hiIdx][0], px: bars[hiIdx][2], kind: "H" });
  else if (dir === -1 && loIdx > 0) pivots.push({ t: bars[loIdx][0], px: bars[loIdx][3], kind: "L" });

  // Restrict to actual report window so padding bars outside orders/blocks aren't flagged as "missed"
  const orderTimes = [];
  for (const o of orders || []) {
    if (Number.isFinite(o.openMsSrv) && o.openMsSrv > 0) orderTimes.push(o.openMsSrv / 1000);
    if (Number.isFinite(o.closeMsSrv) && o.closeMsSrv > 0) orderTimes.push(o.closeMsSrv / 1000);
  }
  for (const b of blockedEvents || []) {
    if (Number.isFinite(b.msSrv) && b.msSrv > 0) orderTimes.push(b.msSrv / 1000);
  }
  const winStart = orderTimes.length ? Math.min(...orderTimes) - 1800 : bars[0][0];
  const winEnd = orderTimes.length ? Math.max(...orderTimes) + 1800 : bars[bars.length - 1][0];

  const ordIntervals = (orders || [])
    .filter(o => Number.isFinite(o.openMsSrv) && Number.isFinite(o.closeMsSrv))
    .map(o => ({ t0: o.openMsSrv / 1000, t1: o.closeMsSrv / 1000, type: o.type }));
  const blkPts = (blockedEvents || [])
    .filter(b => Number.isFinite(b.msSrv) && b.msSrv > 0)
    .map(b => ({ t: b.msSrv / 1000, dir: b.direction, gate: normalizeGateShort(b.gate, b.headline) }));

  const swings = [];
  let totalRawMove = 0;
  for (let i = 1; i < pivots.length; i++) {
    const p0 = pivots[i - 1];
    const p1 = pivots[i];
    if (p1.t < winStart || p0.t > winEnd) continue;
    const rawMove = Math.abs(p1.px - p0.px);
    if (rawMove < minSwingRaw) continue;
    const swDir = p1.px > p0.px ? "BUY" : "SELL";
    const durMin = Math.max(5, Math.round((p1.t - p0.t) / 60));
    // Check whether EA held or opened any order in swDir during first 60% of swing
    const checkEnd = p0.t + (p1.t - p0.t) * 0.6;
    const captured = ordIntervals.some(o => o.type === swDir && o.t0 <= checkEnd && o.t1 >= p0.t);
    if (captured) continue;

    // Find top blocking gate inside [p0.t - 300, checkEnd]
    const nearbyGates = new Map();
    for (const b of blkPts) {
      if (b.dir === swDir && b.t >= p0.t - 300 && b.t <= checkEnd) {
        nearbyGates.set(b.gate, (nearbyGates.get(b.gate) || 0) + 1);
      }
    }
    const topGate = Array.from(nearbyGates.entries()).sort((a, b) => b[1] - a[1])[0];
    totalRawMove += rawMove;
    swings.push({
      startGst: formatGstFromSrvSec(p0.t),
      endGst: formatGstFromSrvSec(p1.t),
      durationMin: durMin,
      direction: swDir,
      startPrice: round2(p0.px),
      endPrice: round2(p1.px),
      rawMove: round1(rawMove),
      missedUSD: round2(rawMove * baseLot * usdPerRawPerLot),
      likelyReason: topGate ? `Blocked: ${topGate[0]} (${topGate[1]}x)` : "No EA order / signal opened in direction"
    });
  }
  swings.sort((a, b) => b.rawMove - a.rawMove);

  return {
    available: true,
    minSwingRaw,
    baseLot,
    count: swings.length,
    totalRawMove: round1(totalRawMove),
    totalMissedUSD: round2(totalRawMove * baseLot * usdPerRawPerLot),
    swings: swings.slice(0, 25)
  };
}

function buildActionablePlaybook({ situations, blockedMiss, postExit, swings, drift, model }) {
  const createRules = (situations.composite || [])
    .filter(s => s.verdict === "CREATE")
    .slice(0, 5)
    .map(s => ({
      title: s.label,
      badge: `Score ${s.score} · ${s.confidence}`,
      detail: `${s.why}. Net ${s.netProfit >= 0 ? "+" : ""}$${s.netProfit} across ${s.trades} trades.`
    }));

  const avoidRules = (situations.composite || [])
    .filter(s => s.verdict === "AVOID" || (s.trades >= 5 && s.netProfit < -5))
    .sort((a, b) => a.netProfit - b.netProfit)
    .slice(0, 5)
    .map(s => ({
      title: s.label,
      badge: `Avoid · ${s.confidence}`,
      detail: `${s.why}. Net $${s.netProfit} across ${s.trades} trades.`
    }));

  const missedFixes = [];
  if (blockedMiss && blockedMiss.available) {
    const worstGates = blockedMiss.byGate.filter(g => g.netGateValueUSD < -1).slice(0, 3);
    for (const g of worstGates) {
      missedFixes.push({
        title: `Gate: ${g.gate}`,
        badge: `Net -$${Math.abs(g.netGateValueUSD).toFixed(2)} missed`,
        detail: `Blocked ${g.missedWins} winning setups ($${g.missedProfitUSD.toFixed(2)} missed) vs ${g.savedLosses} losing setups ($${g.savedLossUSD.toFixed(2)} saved). Consider relaxing or adding trend-alignment exemption.`
      });
    }
    const bestGates = blockedMiss.byGate.filter(g => g.netGateValueUSD > 2).sort((a, b) => b.netGateValueUSD - a.netGateValueUSD).slice(0, 2);
    for (const g of bestGates) {
      missedFixes.push({
        title: `Keep Gate: ${g.gate}`,
        badge: `Saved +$${g.netGateValueUSD.toFixed(2)}`,
        detail: `Avoided ${g.savedLosses} losing setups ($${g.savedLossUSD.toFixed(2)} saved) vs $${g.missedProfitUSD.toFixed(2)} missed. Keep ON.`
      });
    }
  }
  if (postExit && postExit.available) {
    const earlyActor = postExit.byExit.filter(e => e.verdict === "EXITS EARLY").slice(0, 2);
    for (const e of earlyActor) {
      missedFixes.push({
        title: `Exit: ${e.actor}`,
        badge: `Left $${e.leftOnTableUSD.toFixed(2)}`,
        detail: `${e.earlyExits}/${e.trades} (${e.earlyPct}%) kept running further vs ${e.reversalsDodged} (${e.dodgedPct}%) reversed (dodged $${e.dodgedUSD.toFixed(2)}).`
      });
    }
  }
  if (swings && swings.available && swings.count > 0) {
    missedFixes.push({
      title: `Uncaptured >= $${swings.minSwingRaw} Swings`,
      badge: `${swings.count} swings · $${swings.totalMissedUSD.toFixed(2)}`,
      detail: `Largest missed swing: ${swings.swings[0].direction} $${swings.swings[0].rawMove} raw (${swings.swings[0].startGst}) — ${swings.swings[0].likelyReason}.`
    });
  }

  return {
    createRules,
    avoidRules,
    missedFixes,
    driftStatus: drift.status,
    holdoutNote: model.available
      ? `Out-of-sample holdout accuracy: ${model.holdoutAccuracy}% vs ${model.baselineWinRate}% baseline (${model.precisionCreate}% precision on high-confidence CREATE calls).`
      : model.note
  };
}

function createEmptyMemory() {
  return {
    schemaVersion: MEMORY_SCHEMA_VERSION,
    updatedAt: null,
    totalRunsLearned: 0,
    totalTradesLearned: 0,
    learnedRuns: {},
    situations: {},
    gates: {},
    exits: {},
    observations: []
  };
}

async function loadAiMemory(memoryFilePath) {
  try {
    const raw = await fs.readFile(memoryFilePath, "utf8");
    const parsed = JSON.parse(raw);
    if (!parsed || typeof parsed !== "object") return createEmptyMemory();
    return {
      schemaVersion: MEMORY_SCHEMA_VERSION,
      updatedAt: parsed.updatedAt || null,
      totalRunsLearned: Number(parsed.totalRunsLearned) || 0,
      totalTradesLearned: Number(parsed.totalTradesLearned) || 0,
      learnedRuns: (parsed.learnedRuns && typeof parsed.learnedRuns === "object") ? parsed.learnedRuns : {},
      situations: (parsed.situations && typeof parsed.situations === "object") ? parsed.situations : {},
      gates: (parsed.gates && typeof parsed.gates === "object") ? parsed.gates : {},
      exits: (parsed.exits && typeof parsed.exits === "object") ? parsed.exits : {},
      observations: Array.isArray(parsed.observations) ? parsed.observations : []
    };
  } catch {
    return createEmptyMemory();
  }
}

async function saveAiMemory(memoryFilePath, memory) {
  const tmpPath = `${memoryFilePath}.tmp`;
  await fs.writeFile(tmpPath, JSON.stringify(memory, null, 2), "utf8");
  await fs.rename(tmpPath, memoryFilePath);
}

function applyRunToMemory(memory, analysis) {
  const env = String(analysis.env || "DEMO").toUpperCase();
  const runId = String(analysis.runId || "LIVE");
  const totalTrades = safeNum(analysis.overview?.closedTrades, 0);
  const netProfit = round2(analysis.overview?.netProfit || 0);
  const sig = `${env}|${runId}|${totalTrades}|${netProfit.toFixed(2)}`;

  if (memory.learnedRuns[sig]) {
    return { updated: false, alreadyLearned: true, signature: sig, message: `Run ${env} ${runId} (${totalTrades} trades, $${netProfit}) is already learned in memory.` };
  }

  const nowIso = new Date().toISOString();
  const changes = [];

  // Record composite situations with verdict-change observation
  for (const s of (analysis.situations?.composite || [])) {
    if (!memory.situations[s.key]) {
      memory.situations[s.key] = { label: s.label, TESTER: null, DEMO: null, LIVE: null, lastVerdict: s.verdict };
    }
    const row = memory.situations[s.key];
    const prevVerdict = row.lastVerdict;
    if (!row[env]) row[env] = { trades: 0, wins: 0, losses: 0, netProfit: 0, grossLoss: 0 };
    row[env].trades += s.trades;
    row[env].wins += s.wins;
    row[env].losses += s.losses;
    row[env].netProfit = round2(row[env].netProfit + s.netProfit);
    row[env].grossLoss = round2(row[env].grossLoss + s.grossLoss);
    if (prevVerdict && prevVerdict !== s.verdict && s.trades >= 5) {
      changes.push(`${s.label}: ${prevVerdict} -> ${s.verdict} (${s.winRate}% WR, $${s.netProfit})`);
    }
    row.lastVerdict = s.verdict;
  }

  // Record gate replay memory
  if (analysis.missedBlocked?.available) {
    for (const g of analysis.missedBlocked.byGate || []) {
      if (!memory.gates[g.gate]) memory.gates[g.gate] = { TESTER: null, DEMO: null, LIVE: null };
      if (!memory.gates[g.gate][env]) {
        memory.gates[g.gate][env] = { uniqueSetups: 0, missedWins: 0, savedLosses: 0, missedProfitUSD: 0, savedLossUSD: 0 };
      }
      const gm = memory.gates[g.gate][env];
      gm.uniqueSetups += g.uniqueSetups;
      gm.missedWins += g.missedWins;
      gm.savedLosses += g.savedLosses;
      gm.missedProfitUSD = round2(gm.missedProfitUSD + g.missedProfitUSD);
      gm.savedLossUSD = round2(gm.savedLossUSD + g.savedLossUSD);
    }
  }

  // Record exit replay memory
  if (analysis.postExit?.available) {
    for (const e of analysis.postExit.byExit || []) {
      if (!memory.exits[e.actor]) memory.exits[e.actor] = { TESTER: null, DEMO: null, LIVE: null };
      if (!memory.exits[e.actor][env]) {
        memory.exits[e.actor][env] = { trades: 0, earlyExits: 0, reversalsDodged: 0, leftOnTableUSD: 0, dodgedUSD: 0 };
      }
      const em = memory.exits[e.actor][env];
      em.trades += e.trades;
      em.earlyExits += e.earlyExits;
      em.reversalsDodged += e.reversalsDodged;
      em.leftOnTableUSD = round2(em.leftOnTableUSD + e.leftOnTableUSD);
      em.dodgedUSD = round2(em.dodgedUSD + e.dodgedUSD);
    }
  }

  memory.learnedRuns[sig] = {
    env,
    runId,
    learnedAt: nowIso,
    version: analysis.version || "",
    trades: totalTrades,
    winRate: analysis.overview?.winRate || 0,
    netProfit,
    missedBlockedUSD: analysis.missedBlocked?.summary?.missedProfitUSD || 0,
    savedBlockedUSD: analysis.missedBlocked?.summary?.savedLossUSD || 0,
    leftOnTableUSD: analysis.postExit?.summary?.leftOnTableUSD || 0,
    topEdge: analysis.situations?.composite?.[0]?.label || "",
    drift: analysis.drift?.status || ""
  };

  // Prune old learnedRun entries if excessive
  const runKeys = Object.keys(memory.learnedRuns);
  if (runKeys.length > MAX_LEARNED_RUNS) {
    runKeys.sort((a, b) => (memory.learnedRuns[a].learnedAt || "").localeCompare(memory.learnedRuns[b].learnedAt || ""));
    while (runKeys.length > MAX_LEARNED_RUNS) delete memory.learnedRuns[runKeys.shift()];
  }

  memory.totalRunsLearned = Object.keys(memory.learnedRuns).length;
  memory.totalTradesLearned += totalTrades;
  memory.updatedAt = nowIso;

  const obs = {
    time: nowIso,
    env,
    runId,
    trades: totalTrades,
    netProfit,
    winRate: analysis.overview?.winRate || 0,
    drift: analysis.drift?.status || "STABLE",
    missedBlockedUSD: analysis.missedBlocked?.summary?.missedProfitUSD ?? null,
    savedBlockedUSD: analysis.missedBlocked?.summary?.savedLossUSD ?? null,
    leftOnTableUSD: analysis.postExit?.summary?.leftOnTableUSD ?? null,
    headline: `Observed ${env} ${runId}: ${totalTrades} trades (${analysis.overview?.winRate || 0}% WR, ${netProfit >= 0 ? "+" : ""}$${netProfit})` +
      (analysis.missedBlocked?.available ? ` | Blocked miss $${analysis.missedBlocked.summary.missedProfitUSD} vs saved $${analysis.missedBlocked.summary.savedLossUSD}` : ""),
    changes: changes.slice(0, 8)
  };
  memory.observations.unshift(obs);
  if (memory.observations.length > MAX_OBSERVATIONS) memory.observations.length = MAX_OBSERVATIONS;

  return { updated: true, alreadyLearned: false, signature: sig, observation: obs };
}

function summarizeMemory(memory) {
  const envs = ["TESTER", "DEMO", "LIVE"];
  const crossSituations = Object.entries(memory.situations || {}).map(([key, row]) => {
    let totalTrades = 0, totalWins = 0, totalNet = 0;
    const byEnv = {};
    for (const e of envs) {
      const s = row[e];
      if (!s || !s.trades) continue;
      totalTrades += s.trades;
      totalWins += s.wins;
      totalNet += s.netProfit;
      byEnv[e] = `${s.trades}t ${round1((s.wins / s.trades) * 100)}% ${s.netProfit >= 0 ? "+" : ""}$${round2(s.netProfit)}`;
    }
    const envCount = Object.keys(byEnv).length;
    return {
      key,
      label: row.label || key,
      envsCovered: envCount,
      trades: totalTrades,
      winRate: totalTrades ? round1((totalWins / totalTrades) * 100) : 0,
      netProfit: round2(totalNet),
      evPerTrade: totalTrades ? round2(totalNet / totalTrades) : 0,
      testerSummary: byEnv.TESTER || "—",
      demoSummary: byEnv.DEMO || "—",
      liveSummary: byEnv.LIVE || "—",
      lastVerdict: row.lastVerdict || "—"
    };
  }).filter(x => x.trades > 0).sort((a, b) => (b.envsCovered - a.envsCovered) || (b.netProfit - a.netProfit));

  return {
    schemaVersion: memory.schemaVersion,
    updatedAt: memory.updatedAt,
    totalRunsLearned: memory.totalRunsLearned,
    totalTradesLearned: memory.totalTradesLearned,
    crossSituations: crossSituations.slice(0, 60),
    observations: (memory.observations || []).slice(0, 30)
  };
}

function analyzeAiOrders({
  orders = [],
  blockedEvents = [],
  sessions = [],
  candles = [],
  candleSource = null,
  candleTfMin = 5,
  env = "DEMO",
  runId = "",
  symbol = "BTCUSDm",
  version = "",
  horizonMin = 60,
  baseLot = 0.01,
  spreadRaw = 20,
  memory = null
}) {
  const safeHorizon = [15, 30, 60, 120, 240].includes(Number(horizonMin)) ? Number(horizonMin) : 60;
  const safeLot = Math.max(0.01, Math.min(1.0, safeNum(baseLot, 0.01)));
  const safeSpread = Math.max(0, Math.min(500, safeNum(spreadRaw, 20)));
  const usdPerRawPerLot = inferUsdPerRawPerLot(orders);

  let wins = 0, losses = 0, netProfit = 0, grossProfit = 0, grossLoss = 0;
  for (const o of orders) {
    const p = safeNum(o.netProfit, 0);
    netProfit += p;
    if (p > 0) grossProfit += p;
    else if (p < 0) grossLoss += Math.abs(p);
    if (isOrderWin(o)) wins++;
    else if (isOrderPureLoss(o)) losses++;
  }
  const n = orders.length;
  const baseWinRate = n ? (wins / n) * 100 : 0;
  const baseEv = n ? netProfit / n : 0;

  const situations = buildSituationGroups(orders, baseWinRate, memory ? memory.situations : null);
  const model = trainNaiveBayesModel(orders);
  const drift = buildDriftMonitor(orders, baseWinRate, baseEv);

  const missedBlocked = analyzeBlockedMissedProfit({
    blockedEvents,
    candles,
    candleTfMin,
    horizonMin: safeHorizon,
    baseLot: safeLot,
    usdPerRawPerLot,
    spreadRaw: safeSpread
  });
  const postExit = analyzePostExitLeftOnTable({
    orders,
    candles,
    candleTfMin,
    horizonMin: safeHorizon,
    usdPerRawPerLot
  });
  const swings = scanUncapturedSwings({
    orders,
    blockedEvents,
    candles,
    baseLot: safeLot,
    usdPerRawPerLot,
    minSwingRaw: 1000
  });

  const playbook = buildActionablePlaybook({ situations, blockedMiss: missedBlocked, postExit, swings, drift, model });

  const totalRunSig = `${String(env).toUpperCase()}|${runId || "LIVE"}|${n}|${round2(netProfit).toFixed(2)}`;
  const alreadyLearned = Boolean(memory && memory.learnedRuns && memory.learnedRuns[totalRunSig]);

  // Extract latest market observation info from last session/order/block
  const latestOrder = [...orders].sort((a, b) => safeNum(b.closeMsSrv, 0) - safeNum(a.closeMsSrv, 0))[0] || null;
  const latestBlock = [...blockedEvents].sort((a, b) => safeNum(b.msSrv, 0) - safeNum(a.msSrv, 0))[0] || null;

  return {
    generatedAt: new Date().toISOString(),
    env: String(env).toUpperCase(),
    runId: runId || (String(env).toUpperCase() === "TESTER" ? "" : String(env).toUpperCase()),
    runSignature: totalRunSig,
    alreadyLearned,
    symbol,
    version,
    horizonMin: safeHorizon,
    baseLot: safeLot,
    spreadRaw: safeSpread,
    usdPerRawPerLot,
    candleMeta: {
      available: Boolean(candles && candles.length >= 5),
      source: candleSource,
      tfMin: candleTfMin,
      bars: candles ? candles.length : 0
    },
    overview: {
      closedTrades: n,
      wins,
      losses,
      winRate: round1(baseWinRate),
      netProfit: round2(netProfit),
      grossProfit: round2(grossProfit),
      grossLoss: round2(grossLoss),
      profitFactor: grossLoss > 0 ? round2(grossProfit / grossLoss) : (grossProfit > 0 ? 99.99 : 0),
      evPerTrade: round2(baseEv),
      blockedCount: blockedEvents.length,
      bestSituationsCount: (situations.composite || []).filter(x => x.verdict === "CREATE").length,
      avoidSituationsCount: (situations.composite || []).filter(x => x.verdict === "AVOID").length
    },
    latestObservation: {
      lastOrderTimeGst: latestOrder ? latestOrder.closeTimeGst : "",
      lastOrderSummary: latestOrder ? `#${latestOrder.ticket} ${latestOrder.type} ${latestOrder.normalizedComment} (${latestOrder.netProfit >= 0 ? "+" : ""}$${round2(latestOrder.netProfit)})` : "None",
      lastRegime: latestOrder ? (latestOrder.oscRegime || "UNKNOWN") : "—",
      lastBlockTimeGst: latestBlock ? latestBlock.timeGst : "",
      lastBlockSummary: latestBlock ? `${latestBlock.direction} | ${normalizeGateShort(latestBlock.gate, latestBlock.headline)}` : "None"
    },
    situations,
    model,
    drift,
    missedBlocked,
    postExit,
    swings,
    playbook,
    memorySummary: memory ? summarizeMemory(memory) : summarizeMemory(createEmptyMemory())
  };
}

module.exports = {
  analyzeAiOrders,
  loadAiMemory,
  saveAiMemory,
  applyRunToMemory,
  summarizeMemory,
  createEmptyMemory
};
