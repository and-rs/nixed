const CharPattern = /./g;
// use a NUL character to replace the matches so nothing in subsequent query
// tokens will match an existing match
const ReplacementChar = "\x00";

const numerically = (a: number, b: number) => a - b;
const keys = ["title", "displayURL"] as const;

function replaceMatches(string: string, matches: number[]) {
  const start = matches[0];
  const end = matches[matches.length - 1];
  if (start === undefined || end === undefined) return string;
  const replacementSection = string.slice(start, end + 1);
  const indexes = [...matches];
  let nextIndex = indexes.shift();

  return (
    string.slice(0, start) +
    replacementSection.replace(CharPattern, (char, i) => {
      if (start + i === nextIndex) {
        nextIndex = indexes.shift();

        return ReplacementChar;
      }
      return char;
    }) +
    string.slice(end + 1)
  );
}

function sumScores(tokenScores: number[]) {
  let total = 0;

  for (const score of tokenScores) {
    if (!score) {
      return 0;
    }

    total += score;
  }

  return total;
}

type Scorable = Scored<SearchFields & { lastVisit?: number }>;

export default function arrayScore(
  score: (text: string, token: string, matches: number[]) => number,
) {
  function compareScoredStrings(a: Scorable, b: Scorable) {
    const difference = (b.score ?? 0) - (a.score ?? 0);
    if (difference !== 0) return difference;
    if (a.lastVisit && b.lastVisit) return b.lastVisit - a.lastVisit;
    if (a.title.toLocaleLowerCase() < b.title.toLocaleLowerCase()) return -1;
    return 1;
  }

  return function scoreArray<T extends SearchFields & { lastVisit?: number }>(
    items: Scored<T>[],
    tokens: string[],
  ) {
    for (const item of items) {
      item.hitMasks = {};
      const tokenScores = new Array<number>(tokens.length).fill(0);

      for (const key of keys) {
        const hitMask: number[] = [];
        let string = item[key];
        for (const [i, token] of tokens.entries()) {
          if (!string) break;
          const tokenMatches: number[] = [];
          const tokenScore = score(string, token, tokenMatches);
          if (!tokenScore) continue;
          if (i + 1 < tokens.length)
            string = replaceMatches(string, tokenMatches);
          hitMask.push(...tokenMatches);
          tokenScores[i] = Math.max(tokenScore, tokenScores[i] ?? 0);
        }
        item.hitMasks[key] = hitMask.sort(numerically);
      }

      // Every token must match at least one field.
      item.score = sumScores(tokenScores);
    }

    items.sort(compareScoredStrings);

    return items;
  };
}

import type { Scored, SearchFields } from "../item.js";
