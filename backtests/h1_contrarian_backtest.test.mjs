import assert from "node:assert/strict";
import test from "node:test";

import { parseHst, runBacktest } from "./h1_contrarian_backtest.mjs";

function bar(hour, minute, open, high, low, close, spreadPoints = 0) {
  return {
    time: Date.UTC(2026, 0, 1, hour, minute) / 1000,
    open,
    high,
    low,
    close,
    spreadPoints,
  };
}

function makeData(bars) {
  return { symbol: "BTCUSDm", digits: 2, point: 0.01, bars };
}

function makeHst() {
  const buffer = Buffer.alloc(148 + 60);
  buffer.writeInt32LE(401, 0);
  buffer.write("BTCUSDm", 68, "ascii");
  buffer.writeInt32LE(1, 80);
  buffer.writeInt32LE(2, 84);

  const offset = 148;
  buffer.writeBigInt64LE(1_767_225_600n, offset);
  buffer.writeDoubleLE(100, offset + 8);
  buffer.writeDoubleLE(102, offset + 16);
  buffer.writeDoubleLE(99, offset + 24);
  buffer.writeDoubleLE(101, offset + 32);
  buffer.writeInt32LE(4, offset + 48);
  return buffer;
}

test("parses an MT4 HST v401 M1 bar and its spread", () => {
  const parsed = parseHst(makeHst());
  assert.equal(parsed.symbol, "BTCUSDm");
  assert.equal(parsed.digits, 2);
  assert.equal(parsed.bars.length, 1);
  assert.equal(parsed.bars[0].high, 102);
  assert.equal(parsed.bars[0].low, 99);
  assert.equal(parsed.bars[0].spreadPoints, 4);
});

test("rejects unsupported or truncated HST data", () => {
  assert.throws(() => parseHst(Buffer.alloc(147)), /shorter than its header/u);
  const invalidVersion = makeHst();
  invalidVersion.writeInt32LE(400, 0);
  assert.throws(() => parseHst(invalidVersion), /Unsupported HST version/u);
});

test("buys after a lower H1 close and closes at the dollar take profit", () => {
  const data = makeData([
    bar(0, 0, 100, 101, 99, 100),
    bar(1, 0, 100, 101, 89, 90),
    bar(2, 0, 90, 92, 89, 91),
  ]);

  const result = runBacktest(data, { contractSize: 100 });
  assert.equal(result.summary.tradesOpened, 1);
  assert.equal(result.trades[0].direction, "BUY");
  assert.equal(result.trades[0].exitReason, "TP");
  assert.equal(result.trades[0].pnlUsd, 1);
});

test("opens at most one trade per H1 candle and permits overlapping trades", () => {
  const data = makeData([
    bar(0, 0, 100, 100.2, 99.8, 100),
    bar(1, 0, 100, 100.2, 98.8, 99),
    bar(2, 0, 99, 99.2, 98.8, 99),
    bar(2, 30, 99, 99.2, 98.8, 98),
    bar(3, 0, 98, 98.2, 97.8, 97),
  ]);

  const result = runBacktest(data, { contractSize: 100 });
  assert.equal(result.summary.tradesOpened, 2);
  assert.equal(result.summary.openTrades, 2);
  assert.equal(result.summary.maxConcurrentTrades, 2);
});

test("sells after a higher H1 close", () => {
  const data = makeData([
    bar(0, 0, 90, 90.2, 89.8, 90),
    bar(1, 0, 90, 100.2, 89.8, 100),
    bar(2, 0, 100, 100.2, 99.8, 100),
  ]);

  const result = runBacktest(data, { contractSize: 100 });
  assert.equal(result.trades[0].direction, "SELL");
});

test("uses the stop loss first when a minute bar touches both levels", () => {
  const data = makeData([
    bar(0, 0, 100, 101, 99, 100),
    bar(1, 0, 100, 101, 89, 90),
    bar(2, 0, 90, 92, 79, 91),
  ]);

  const result = runBacktest(data, { contractSize: 100 });
  assert.equal(result.trades[0].exitReason, "SL_BOTH_TOUCHED");
  assert.equal(result.trades[0].pnlUsd, -10);
});
