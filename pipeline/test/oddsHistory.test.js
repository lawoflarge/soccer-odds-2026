import { test } from "node:test";
import assert from "node:assert/strict";
import { updateHistory } from "../src/oddsHistory.js";

const matches = [{ id: "m1", kickoff: "2026-06-27T19:00:00Z", probs_1x2: { home: 44, draw: 28, away: 28 } }];

test("a live price cannot overwrite the last pregame sample", () => {
  const history = updateHistory({}, matches, "2026-06-27T18:59:59Z");
  const changed = { ...matches[0], probs_1x2: { home: 90, draw: 8, away: 2 } };
  for (const now of [changed.kickoff, "2026-06-27T20:15:00Z", "2026-06-28T00:00:01Z"]) {
    assert.deepEqual(updateHistory(history, [changed], now), history);
  }
  assert.deepEqual(updateHistory({}, [{ ...changed, kickoff: "invalid" }], "2026-06-27T18:00:00Z"), {});
});

test("updateHistory legt pro Match einen Tages-Snapshot an", () => {
  const h = updateHistory({}, matches, "2026-06-26T06:00:00Z");
  assert.equal(h.m1.length, 1);
  assert.deepEqual(h.m1[0], { t: "2026-06-26", home: 44, draw: 28, away: 28 });
});

test("updateHistory ist idempotent innerhalb eines Tages (überschreibt)", () => {
  let h = updateHistory({}, matches, "2026-06-26T06:00:00Z");
  h = updateHistory(h, [{ ...matches[0], probs_1x2: { home: 46, draw: 27, away: 27 } }], "2026-06-26T12:00:00Z");
  assert.equal(h.m1.length, 1);
  assert.equal(h.m1[0].home, 46);
});

test("updateHistory hängt an einem neuen Tag einen Eintrag an", () => {
  let h = updateHistory({}, matches, "2026-06-26T06:00:00Z");
  h = updateHistory(h, matches, "2026-06-27T06:00:00Z");
  assert.equal(h.m1.length, 2);
});
