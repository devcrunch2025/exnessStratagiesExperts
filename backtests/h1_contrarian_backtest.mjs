import { readFile, writeFile, mkdir } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const HST_HEADER_SIZE = 148;
const HST_RECORD_SIZE = 60;
const DEFAULT_LOTS = 0.01;
const DEFAULT_TAKE_PROFIT_USD = 1;
const DEFAULT_STOP_LOSS_USD = 10;
const DEFAULT_CONTRACT_SIZE = 1;

export function parseHst(buffer) {
  if (buffer.length < HST_HEADER_SIZE) {
    throw new Error("HST file is shorter than its header.");
  }

  const version = buffer.readInt32LE(0);
  if (version !== 401) {
    throw new Error(`Unsupported HST version ${version}; expected version 401.`);
  }

  const symbol = buffer.toString("ascii", 68, 80).replace(/\0+$/u, "").trim();
  const period = buffer.readInt32LE(80);
  const digits = buffer.readInt32LE(84);
  if (!symbol || period !== 1 || digits < 0 || digits > 12) {
    throw new Error("HST must contain a symbol and M1 bars with valid price digits.");
  }

  const payloadSize = buffer.length - HST_HEADER_SIZE;
  if (payloadSize % HST_RECORD_SIZE !== 0) {
    throw new Error("HST file contains a truncated bar record.");
  }

  const point = 10 ** -digits;
  const bars = [];
  let previousTime = -Infinity;

  for (let offset = HST_HEADER_SIZE; offset < buffer.length; offset += HST_RECORD_SIZE) {
    const time = Number(buffer.readBigInt64LE(offset));
    const open = buffer.readDoubleLE(offset + 8);
    const high = buffer.readDoubleLE(offset + 16);
    const low = buffer.readDoubleLE(offset + 24);
    const close = buffer.readDoubleLE(offset + 32);
    const spreadPoints = buffer.readInt32LE(offset + 48);

    if (
      !Number.isSafeInteger(time)
      || time <= previousTime
      || ![open, high, low, close].every(Number.isFinite)
      || high < Math.max(open, close, low)
      || low > Math.min(open, close, high)
      || spreadPoints < 0
    ) {
      throw new Error(`Invalid HST bar at record ${bars.length}.`);
    }

    bars.push({ time, open, high, low, close, spreadPoints });
    previousTime = time;
  }

  if (bars.length === 0) {
    throw new Error("HST file contains no M1 bars.");
  }

  return { symbol, digits, point, bars };
}

function validateSettings(settings) {
  for (const key of ["lots", "takeProfitUsd", "stopLossUsd", "contractSize"]) {
    if (!Number.isFinite(settings[key]) || settings[key] <= 0) {
      throw new Error(`${key} must be a positive number.`);
    }
  }
  if (
    settings.spreadPoints !== undefined
    && (!Number.isInteger(settings.spreadPoints) || settings.spreadPoints < 0)
  ) {
    throw new Error("spreadPoints must be a non-negative integer.");
  }
}

function getExit(trade, bar, spreadPrice) {
  const bidOpen = bar.open;
  const bidHigh = bar.high;
  const bidLow = bar.low;
  const askOpen = bidOpen + spreadPrice;
  const askHigh = bidHigh + spreadPrice;
  const askLow = bidLow + spreadPrice;

  if (trade.direction === "BUY") {
    if (bidOpen <= trade.stopPrice) return { price: bidOpen, reason: "SL_GAP" };
    if (bidOpen >= trade.takeProfitPrice) return { price: bidOpen, reason: "TP_GAP" };
    const stopHit = bidLow <= trade.stopPrice;
    const targetHit = bidHigh >= trade.takeProfitPrice;
    if (stopHit) return { price: trade.stopPrice, reason: targetHit ? "SL_BOTH_TOUCHED" : "SL" };
    if (targetHit) return { price: trade.takeProfitPrice, reason: "TP" };
    return null;
  }

  if (askOpen >= trade.stopPrice) return { price: askOpen, reason: "SL_GAP" };
  if (askOpen <= trade.takeProfitPrice) return { price: askOpen, reason: "TP_GAP" };
  const stopHit = askHigh >= trade.stopPrice;
  const targetHit = askLow <= trade.takeProfitPrice;
  if (stopHit) return { price: trade.stopPrice, reason: targetHit ? "SL_BOTH_TOUCHED" : "SL" };
  if (targetHit) return { price: trade.takeProfitPrice, reason: "TP" };
  return null;
}

function closeTrade(trade, exit, time, settings) {
  trade.closeTime = time;
  trade.closePrice = exit.price;
  trade.exitReason = exit.reason;
  trade.status = "CLOSED";
  trade.pnlUsd = (exit.price - trade.entryPrice)
    * settings.lots
    * settings.contractSize
    * (trade.direction === "BUY" ? 1 : -1);
}

function markToMarket(trade, lastBar, spreadPrice, settings) {
  const exitPrice = trade.direction === "BUY"
    ? lastBar.close
    : lastBar.close + spreadPrice;
  return (exitPrice - trade.entryPrice)
    * settings.lots
    * settings.contractSize
    * (trade.direction === "BUY" ? 1 : -1);
}

export function runBacktest(data, options = {}) {
  const settings = {
    lots: DEFAULT_LOTS,
    takeProfitUsd: DEFAULT_TAKE_PROFIT_USD,
    stopLossUsd: DEFAULT_STOP_LOSS_USD,
    contractSize: DEFAULT_CONTRACT_SIZE,
    ...options,
  };
  validateSettings(settings);

  if (!data?.bars?.length || !Number.isFinite(data.point) || data.point <= 0) {
    throw new Error("Backtest requires parsed M1 bars and a valid price point.");
  }

  const hourlyBars = [];
  const hourIndex = new Map();
  for (const bar of data.bars) {
    const hour = Math.floor(bar.time / 3600);
    const index = hourIndex.get(hour);
    if (index === undefined) {
      hourIndex.set(hour, hourlyBars.length);
      hourlyBars.push({ hour, open: bar.open, high: bar.high, low: bar.low, close: bar.close });
    } else {
      const current = hourlyBars[index];
      current.high = Math.max(current.high, bar.high);
      current.low = Math.min(current.low, bar.low);
      current.close = bar.close;
    }
  }

  const cashPerPriceUnit = settings.lots * settings.contractSize;
  const takeProfitDistance = settings.takeProfitUsd / cashPerPriceUnit;
  const stopLossDistance = settings.stopLossUsd / cashPerPriceUnit;
  const openTrades = [];
  const trades = [];
  let entries = 0;
  let maxConcurrentTrades = 0;
  let realizedUsd = 0;
  let currentHour = null;
  let minSpreadPoints = Infinity;
  let maxSpreadPoints = -Infinity;
  let totalSpreadPoints = 0;

  for (const bar of data.bars) {
    const spreadPoints = settings.spreadPoints ?? bar.spreadPoints;
    const spreadPrice = spreadPoints * data.point;
    minSpreadPoints = Math.min(minSpreadPoints, spreadPoints);
    maxSpreadPoints = Math.max(maxSpreadPoints, spreadPoints);
    totalSpreadPoints += spreadPoints;

    const stillOpen = [];
    for (const trade of openTrades) {
      const exit = getExit(trade, bar, spreadPrice);
      if (exit) {
        closeTrade(trade, exit, bar.time, settings);
        trades.push(trade);
        realizedUsd += trade.pnlUsd;
      } else {
        stillOpen.push(trade);
      }
    }
    openTrades.length = 0;
    openTrades.push(...stillOpen);

    const hour = Math.floor(bar.time / 3600);
    if (hour === currentHour) continue;
    currentHour = hour;

    const currentHourIndex = hourIndex.get(hour);
    if (currentHourIndex < 2) continue;

    const previousClose = hourlyBars[currentHourIndex - 1].close;
    const earlierClose = hourlyBars[currentHourIndex - 2].close;
    const direction = previousClose < earlierClose
      ? "BUY"
      : previousClose > earlierClose
        ? "SELL"
        : null;
    if (!direction) continue;

    const entryPrice = direction === "BUY" ? bar.open + spreadPrice : bar.open;
    const trade = {
      id: ++entries,
      direction,
      entryTime: bar.time,
      entryPrice,
      takeProfitPrice: entryPrice + (direction === "BUY" ? takeProfitDistance : -takeProfitDistance),
      stopPrice: entryPrice + (direction === "BUY" ? -stopLossDistance : stopLossDistance),
      status: "OPEN",
      closeTime: null,
      closePrice: null,
      exitReason: null,
      pnlUsd: null,
    };
    openTrades.push(trade);
    maxConcurrentTrades = Math.max(maxConcurrentTrades, openTrades.length);

    const exit = getExit(trade, bar, spreadPrice);
    if (exit) {
      closeTrade(trade, exit, bar.time, settings);
      openTrades.pop();
      trades.push(trade);
      realizedUsd += trade.pnlUsd;
    }
  }

  const wins = trades.filter((trade) => trade.pnlUsd > 0);
  const losses = trades.filter((trade) => trade.pnlUsd < 0);
  const grossProfitUsd = wins.reduce((sum, trade) => sum + trade.pnlUsd, 0);
  const grossLossUsd = losses.reduce((sum, trade) => sum + trade.pnlUsd, 0);
  const lastBar = data.bars[data.bars.length - 1];
  const lastSpreadPoints = settings.spreadPoints ?? lastBar.spreadPoints;
  const floatingUsd = openTrades.reduce(
    (sum, trade) => sum + markToMarket(trade, lastBar, lastSpreadPoints * data.point, settings),
    0,
  );

  return {
    summary: {
      symbol: data.symbol,
      bars: data.bars.length,
      start: new Date(data.bars[0].time * 1000).toISOString(),
      end: new Date(lastBar.time * 1000).toISOString(),
      lots: settings.lots,
      contractSizeUsdPerPriceUnitPerLot: settings.contractSize,
      takeProfitUsd: settings.takeProfitUsd,
      stopLossUsd: settings.stopLossUsd,
      tradesOpened: entries,
      tradesClosed: trades.length,
      openTrades: openTrades.length,
      maxConcurrentTrades,
      wins: wins.length,
      losses: losses.length,
      breakeven: trades.length - wins.length - losses.length,
      winRatePercent: trades.length ? (wins.length / trades.length) * 100 : 0,
      grossProfitUsd,
      grossLossUsd,
      netClosedUsd: realizedUsd,
      floatingUsd,
      netIncludingOpenUsd: realizedUsd + floatingUsd,
      profitFactor: grossLossUsd ? grossProfitUsd / Math.abs(grossLossUsd) : null,
      spreadPoints: {
        min: minSpreadPoints,
        max: maxSpreadPoints,
        average: totalSpreadPoints / data.bars.length,
        source: settings.spreadPoints === undefined ? "HST bars" : "fixed override",
      },
    },
    trades: [
      ...trades,
      ...openTrades.map((trade) => ({
        ...trade,
        pnlUsd: markToMarket(trade, lastBar, lastSpreadPoints * data.point, settings),
      })),
    ],
  };
}

function parsePositiveNumber(value, name) {
  const parsed = Number(value);
  if (!Number.isFinite(parsed) || parsed <= 0) {
    throw new Error(`${name} must be a positive number.`);
  }
  return parsed;
}

function parseArguments(args) {
  const parsed = {
    lots: DEFAULT_LOTS,
    takeProfitUsd: DEFAULT_TAKE_PROFIT_USD,
    stopLossUsd: DEFAULT_STOP_LOSS_USD,
    contractSize: DEFAULT_CONTRACT_SIZE,
  };
  let inputPath;
  let tradesCsvPath;
  const flags = new Map([
    ["--lots", "lots"],
    ["--tp-usd", "takeProfitUsd"],
    ["--sl-usd", "stopLossUsd"],
    ["--contract-size", "contractSize"],
    ["--spread-points", "spreadPoints"],
  ]);

  for (let index = 0; index < args.length; index += 1) {
    const arg = args[index];
    if (arg === "--help" || arg === "-h") return { help: true };
    if (arg === "--trades-csv") {
      tradesCsvPath = args[index + 1];
      if (!tradesCsvPath) throw new Error("--trades-csv requires a file path.");
      index += 1;
      continue;
    }
    const key = flags.get(arg);
    if (key) {
      const value = args[index + 1];
      if (value === undefined) throw new Error(`${arg} requires a value.`);
      parsed[key] = key === "spreadPoints"
        ? Number(value)
        : parsePositiveNumber(value, arg);
      index += 1;
      continue;
    }
    if (arg.startsWith("-")) throw new Error(`Unknown option: ${arg}`);
    if (inputPath) throw new Error("Provide only one HST file.");
    inputPath = arg;
  }

  if (!inputPath) throw new Error("Provide the path to an MT4 M1 HST file.");
  if (parsed.spreadPoints !== undefined) {
    if (!Number.isInteger(parsed.spreadPoints) || parsed.spreadPoints < 0) {
      throw new Error("--spread-points must be a non-negative integer.");
    }
  }
  return { ...parsed, inputPath, tradesCsvPath };
}

function formatCsvValue(value) {
  if (value === null || value === undefined) return "";
  const text = String(value);
  return /[",\r\n]/u.test(text) ? `"${text.replace(/"/gu, '""')}"` : text;
}

async function writeTradesCsv(filePath, trades) {
  const columns = [
    "id",
    "direction",
    "entryTime",
    "entryPrice",
    "takeProfitPrice",
    "stopPrice",
    "closeTime",
    "closePrice",
    "exitReason",
    "status",
    "pnlUsd",
  ];
  const lines = [columns.join(",")];
  for (const trade of trades) {
    lines.push(columns.map((column) => {
      const value = column.endsWith("Time") && trade[column] !== null
        ? new Date(trade[column] * 1000).toISOString()
        : trade[column];
      return formatCsvValue(value);
    }).join(","));
  }
  await mkdir(dirname(filePath), { recursive: true });
  await writeFile(filePath, `${lines.join("\r\n")}\r\n`, "utf8");
}

function printUsage() {
  console.log(`Usage:
  node backtests/h1_contrarian_backtest.mjs <BTCUSDm-M1.hst> [options]

Options:
  --lots <number>            Lot size (default: 0.01)
  --tp-usd <number>          Take-profit amount per order (default: 1)
  --sl-usd <number>          Stop-loss amount per order (default: 10)
  --contract-size <number>   USD P&L per 1.0 price move per 1 lot (default: 1)
  --spread-points <integer>  Override the HST spread for every bar
  --trades-csv <path>        Write per-trade results to CSV
  --help                     Show this help`);
}

async function main() {
  const args = parseArguments(process.argv.slice(2));
  if (args.help) {
    printUsage();
    return;
  }

  const data = parseHst(await readFile(args.inputPath));
  const options = {
    lots: args.lots,
    takeProfitUsd: args.takeProfitUsd,
    stopLossUsd: args.stopLossUsd,
    contractSize: args.contractSize,
  };
  if (args.spreadPoints !== undefined) options.spreadPoints = args.spreadPoints;

  const result = runBacktest(data, options);
  console.log(JSON.stringify(result.summary, null, 2));
  if (args.tradesCsvPath) {
    await writeTradesCsv(args.tradesCsvPath, result.trades);
    console.log(`Trade details written to ${args.tradesCsvPath}`);
  }
  if (result.summary.spreadPoints.max === 0) {
    console.warn("Warning: all tested bars have zero spread; these results exclude spread, commission, and swap costs.");
  }
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
