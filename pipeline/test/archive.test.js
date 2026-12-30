import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { isDeepStrictEqual } from "node:util";
import { phaseForDate, groupForTeam } from "../src/tournament.js";
import { computeTrackRecord } from "../src/trackRecord.js";

const read = (file) => readFileSync(new URL(file, import.meta.url), "utf8");
const archive = () => JSON.parse(read("../../ios/SoccerOdds2026/Resources/tournament-2026.json"));

test("the public fixture feed gives older iPhones all 104 original pregame forecasts", () => {
  const feed = JSON.parse(read("../../web/public/predictions.json"));
  assert.equal(feed.matches.length, 104);
  assert.ok(isDeepStrictEqual(feed, archive().predictions));
});

test("the public odds history stops at each match's last pregame sample", () => {
  const series = JSON.parse(read("../../web/public/odds_history.json"));
  assert.ok(isDeepStrictEqual(series, archive().history));
});

test("the public tournament simulation preserves the pre-tournament draw", () => {
  const simulation = JSON.parse(read("../../web/public/simulation.json"));
  assert.ok(isDeepStrictEqual(simulation, archive().simulation));
});

test("the original app's privacy link still reaches the policy shipped with the site", () => {
  const { redirects } = JSON.parse(read("../../vercel.json"));
  const policy = redirects?.find((rule) => rule.source === "/privacy");
  assert.equal(policy?.destination, "/privacy.html");
  assert.match(read("../../web/public/privacy.html"), /<title>[^<]*privacy/i);
});

test("support directs empty schedules to the completed tournament archive", () => {
  const support = read("../../web/public/support.html");
  const url = "/closest-world-cup-2026-matches.html";
  assert.ok(support.includes('href="' + url + '"'));
  assert.match(support, /<strong>All<\/strong>/);
  assert.ok(support.includes("Today"));
  assert.doesNotMatch(support, /pull to refresh|as bookmakers publish/i);
  const page = read("../../web/public" + url);
  assert.match(page, /<select\b[^>]*id="team"/);
  assert.match(page, /All 48 teams/);
  assert.match(page, /id="accuracy"/);
});

test("each team filter row shows the regulation score for that match", () => {
  const page = read("../../web/public/closest-world-cup-2026-matches.html");
  const [, ...scores] = read("../../web/public/regulation-2026.csv").trim().split(/\r?\n/);
  const expected = scores.map((line) => {
    const [home, away, kickoff, , a, b] = line.split(",");
    return [home, away, kickoff.slice(0, 10), a + "–" + b].join("|");
  });
  const actual = [...page.matchAll(/<th scope="row">([^]*?)<\/th>/g)].map(([, row]) => {
    const teams = [...row.matchAll(/<span>([^<]+)<\/span>/g)].map(([, team]) => team.replaceAll("&amp;", "&"));
    const date = row.match(/\d{4}-\d{2}-\d{2}/)?.[0];
    const score = row.match(/90 min (\d+–\d+)/)?.[1];
    return [...teams, date, score].join("|");
  });
  assert.equal(new Set(expected).size, 104);
  assert.deepEqual(actual.sort(), expected.sort());
});

test("the app's pregame snapshots match all published estimates and precede the scheduled kickoffs", () => {
  const { predictions, history } = archive();
  const [, ...rows] = read("../../web/public/world-cup-2026-pregame.csv").trim().split(/\r?\n/);
  const published = new Set(rows);
  assert.equal(published.size, 104);
  assert.equal(predictions.count, 104);
  assert.equal(new Set(predictions.matches.map((m) => m.id)).size, 104);
  assert.equal(Object.keys(history).length, 104);

  for (const match of predictions.matches) {
    const { id, teams, sampled_at, kickoff, probs_1x2, goal_markets, top_scores, phase } = match;
    const { home, draw, away } = probs_1x2;
    assert.ok(Date.parse(sampled_at) < Date.parse(kickoff));
    assert.equal(phase, phaseForDate(kickoff));
    if (phase === "group") {
      assert.equal(match.group, groupForTeam(teams.home));
      assert.equal(match.group, groupForTeam(teams.away));
    }

    const [a, b] = top_scores[0].score.split(":");
    const row = [teams.home, teams.away, sampled_at, kickoff, home, draw, away,
      Number(Math.abs(home - away).toFixed(1)), goal_markets.over_under_2_5,
      goal_markets.btts, a, b, top_scores[0].pct];
    assert.ok(published.delete(row.join(",")), teams.home + " vs " + teams.away);
    const series = history[id];
    assert.ok(series.length >= 2);
    assert.deepEqual(series.at(-1), { t: sampled_at.slice(0, 10), home, draw, away });
    for (let i = 1; i < series.length; i++) assert.ok(series[i - 1].t < series[i].t);
  }
  assert.equal(published.size, 0);
});

test("the title simulation was saved before the opening match and covers the same teams", () => {
  const { predictions, simulation } = archive();
  const kickoffs = predictions.matches.map((match) => Date.parse(match.kickoff));
  assert.ok(Date.parse(simulation.generated_at) < Math.min(...kickoffs));
  assert.equal(simulation.iterations, 10000);
  assert.equal(simulation.teams.length, 48);
  assert.deepEqual(new Set(simulation.teams.map((team) => team.team)),
    new Set(predictions.matches.flatMap((m) => [m.teams.home, m.teams.away])));
});

test("the historical probabilities and the complete pregame time series have not drifted", () => {
  const { simulation, history } = archive();
  const digest = (data) => createHash("sha256").update(JSON.stringify(data)).digest("hex");
  assert.equal(digest(simulation), "3271e033b6e006e3afca82aae95bd3f0ad6b652257536cc60404e2281ab2aeba");
  assert.equal(digest(history), "f19166eaee8c24e1a454cfe109486bcae426ddf958203a1084c55b88a385f1c4");
});

test("the phone and public scorecards both use all 104 regulation results", () => {
  const { predictions, track_record } = archive();
  const [, ...scores] = read("../../web/public/regulation-2026.csv").trim().split(/\r?\n/);
  assert.equal(scores.length, 104);
  const fixtures = new Map(predictions.matches.map((m) => [m.teams.home + "," + m.teams.away + "," + m.kickoff, m]));
  const settled = scores.map((row) => {
    const [home, away, kickoff, cutoff, first, second] = row.split(",");
    const key = [home, away, kickoff].join(",");
    const prediction = fixtures.get(key);
    assert.ok(prediction);
    fixtures.delete(key);
    assert.ok(Date.parse(prediction.sampled_at) < Date.parse(cutoff));
    assert.match(first, /^\d+$/);
    assert.match(second, /^\d+$/);
    assert.deepEqual(prediction.regulation, { home: Number(first), away: Number(second) });
    return { prediction, result: { home_goals: Number(first), away_goals: Number(second) } };
  });
  assert.equal(fixtures.size, 0);
  const publicRecord = JSON.parse(read("../../web/public/track_record.json"));
  assert.deepEqual(track_record, publicRecord);
  assert.deepEqual(track_record.by_market, computeTrackRecord(settled).by_market);
  assert.equal(track_record.settled_matches, 104);
  assert.deepEqual(track_record.by_market["1x2"], { n: 104, brier: 0.5, hit_rate: 0.615 });
  assert.equal(settled.filter(({ prediction: m }) => m.edge).length, 84);
  const hits = settled.filter(({ prediction, result }) => {
    const { home, draw, away } = prediction.probs_1x2;
    const chances = [home, draw, away];
    const actual = 1 + Math.sign(result.away_goals - result.home_goals);
    return chances.indexOf(Math.max(...chances)) === actual;
  });
  assert.equal(hits.length, 64);
});
