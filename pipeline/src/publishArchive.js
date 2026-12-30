import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";

// Older iPhone builds replace even a populated cache with an empty schedule.
// Serve the same completed tournament those users can open in the offline app.
const input = new URL("../../ios/SoccerOdds2026/Resources/tournament-2026.json", import.meta.url);
const source = readFileSync(input);
const digest = createHash("sha256").update(source).digest("hex");
// Only the reviewed public match data may flow from the app bundle to the web.
if (digest !== "98d1481cd3652e111b785147f94c30be70163521c16fc28de73fe4ef57f4e88d") {
  throw new Error("The tournament archive changed. Verify its contents before publishing.");
}

const { predictions, history, simulation, track_record } = JSON.parse(source);
const feeds = { predictions, odds_history: history, simulation, track_record };
for (const [name, data] of Object.entries(feeds)) {
  const file = new URL(`../../web/public/${name}.json`, import.meta.url);
  const json = JSON.stringify(data, null, name === "odds_history" ? 0 : 2);
  writeFileSync(file, json + "\n");
}
