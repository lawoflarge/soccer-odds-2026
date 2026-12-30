# Soccer Odds 2026

Explore the pregame forecasts for all 104 matches of the completed 2026 tournament.

The app shows how likely each team was to win, the chance of a draw, likely scores and goal estimates. The website compares each forecast with the result after 90 minutes plus stoppage time.

> **Independent app.** Soccer Odds 2026 has no affiliation with any soccer governing body. It offers information and entertainment only. It accepts no bets.

## How it works

The tournament ended on July 19, 2026. The odds provider's upcoming schedule is now empty. Older iPhones replace the whole fixture list with each successful response, even an empty one.

The public feeds come from the reviewed [tournament archive](ios/SoccerOdds2026/Resources/tournament-2026.json). Each forecast keeps its original sample time. The tournament simulation predates the opening game. The scorecard covers all 104 regulation results. The historical modeling code is still available in `pipeline/src`.

## Repository layout

```
pipeline/   Node (ESM) data pipeline — devig, Poisson/Dixon-Coles, JSON build (unit-tested)
web/        Static Vercel host for predictions.json
ios/        SwiftUI app (see docs/superpowers/plans/*-ios-app.md)
docs/       Design spec + implementation plans
.github/    Existing Actions workflow to publish changes to the static files
```

## `predictions.json` schema

```jsonc
{
  "updated": "2026-07-19T13:13:37.337Z",   // Last pregame sample across all matches
  "count": 104,
  "matches": [
    {
      "id": "evt_...",
      "teams": { "home": "Mexico", "away": "South Africa" },
      "sampled_at": "2026-06-11T15:57:33.878Z",
      "kickoff": "2026-06-11T19:00:00Z",
      "probs_1x2": { "home": 67.8, "draw": 22.3, "away": 9.9 },
      "top_scores": [ { "score": "1:0", "pct": 15.5 } ],
      "goal_markets": { "over_under_2_5": 44.1, "btts": 37.7 }
    }
  ]
}
```

## Build and verify the four public feeds

```bash
cd pipeline
npm run build
node --test
```

The build requires Node 18 or later and runs offline. It verifies the archive before writing the four public files. If the archive changes, verify the estimates, release times, results and public fields before updating the checksum in `pipeline/src/publishArchive.js`.

## Status

Vercel serves [the match feed](https://soccer-odds-2026.vercel.app/predictions.json), odds history, simulation and scorecard as static JSON. The app can cache them for offline use.

## License

Private project. All rights reserved.
