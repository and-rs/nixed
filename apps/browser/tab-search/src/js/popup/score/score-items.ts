import type { Scored, SearchFields } from "../item.js";
import arrayScore from "./array-score.js";
import quickScore from "./quick-score.js";
import simpleScore from "./simple-score.js";

const fuzzy = arrayScore(quickScore);
const simple = arrayScore(simpleScore);

export default function scoreItems<
  T extends SearchFields & { lastVisit?: number },
>(items: Scored<T>[], query: string): Scored<T>[] {
  const tokens = query.trim().split(/\s+/);
  if (!tokens[0]) return items;
  const length = tokens.reduce((total, token) => total + token.length, 0);
  let score = simple;
  if (length <= 28 && length / tokens.length <= 14) score = fuzzy;
  return score([...items], tokens).filter((item) => (item.score ?? 0) > 0);
}
