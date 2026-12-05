import { search } from "./search.js";

const WhitespacePattern = "-/\\:()<>%._=&[] \t\n\r",
  UpperCasePattern = "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
  IgnoredScore = 0.9,
  SkippedScore = 0.15,
  LongStringLength = 151,
  MaxMatchStartPct = 0.15,
  MinMatchDensityPct = 0.75,
  MaxMatchDensityPct = 0.95,
  BeginningOfStringPct = 0.1;

function quickScore(
  itemString: string,
  abbreviation: string,
  hitMask: number[],
  noSkipReduction = false,
  searchRange = new Range(0, itemString.length),
  abbreviationRange = new Range(0, abbreviation.length),
  fullMatchedRange = new Range(),
) {
  if (!abbreviationRange.length) {
    // deduct some points for all remaining characters
    return IgnoredScore;
  }

  if (abbreviationRange.length > searchRange.length) {
    return 0;
  }

  const initialHitMaskLength = hitMask.length;

  for (let i = abbreviationRange.length; i > 0; i--) {
    const abbreviationSubstring = abbreviation.slice(
        abbreviationRange.location,
        abbreviationRange.location + i,
      ),
      matchedRange = rangeOfString(
        itemString,
        abbreviationSubstring,
        searchRange,
      );

    if (!matchedRange.isValid()) {
      continue;
    }

    if (matchedRange.location + abbreviationRange.length > searchRange.max()) {
      continue;
    }

    if (!fullMatchedRange.isValid()) {
      fullMatchedRange.location = matchedRange.location;
    } else {
      fullMatchedRange.location = Math.min(
        fullMatchedRange.location,
        matchedRange.location,
      );
    }

    fullMatchedRange.max(matchedRange.max());

    addIndexesInRange(hitMask, matchedRange);

    const remainingSearchRange = new Range(
        matchedRange.max(),
        searchRange.max() - matchedRange.max(),
      ),
      remainingScore = quickScore(
        itemString,
        abbreviation,
        hitMask,
        noSkipReduction,
        remainingSearchRange,
        new Range(abbreviationRange.location + i, abbreviationRange.length - i),
        fullMatchedRange,
      );

    if (remainingScore) {
      let score = remainingSearchRange.location - searchRange.location;
      const matchStartPercentage =
          fullMatchedRange.location / itemString.length,
        isShortString = itemString.length < LongStringLength,
        useSkipReduction =
          !noSkipReduction &&
          (isShortString || matchStartPercentage < MaxMatchStartPct);
      let matchStartDiscount = 1 - matchStartPercentage,
        // default to no match-sparseness discount, for cases
        // where there are spaces before the matched letters or
        // they're capitals
        matchRangeDiscount = 1;

      if (matchedRange.location > searchRange.location) {
        // some letters were skipped when finding this match, so
        // adjust the score based on whether spaces or capital
        // letters were skipped
        if (
          useSkipReduction &&
          WhitespacePattern.indexOf(
            itemString.charAt(matchedRange.location - 1),
          ) > -1
        ) {
          for (
            let j = matchedRange.location - 2;
            j >= searchRange.location;
            j--
          ) {
            if (WhitespacePattern.indexOf(itemString.charAt(j)) > -1) {
              score--;
            } else {
              // this reduces the penalty for skipped chars when we also didn't skip over any other words
              score -= SkippedScore;
            }
          }
        } else if (
          useSkipReduction &&
          UpperCasePattern.indexOf(itemString.charAt(matchedRange.location)) >
            -1
        ) {
          for (
            let j = matchedRange.location - 1;
            j >= searchRange.location;
            j--
          ) {
            if (UpperCasePattern.indexOf(itemString.charAt(j)) > -1) {
              score--;
            } else {
              score -= SkippedScore;
            }
          }
        } else {
          // reduce the score by the number of chars we've
          // skipped since the beginning of the search range
          // and discount the remainingScore based on how much
          // larger the match is than the abbreviation, unless
          // the match is in the first 10% of the string, the
          // match range isn't too sparse and the whole string
          // is not too long
          score -= matchedRange.location - searchRange.location;
          matchRangeDiscount = abbreviation.length / fullMatchedRange.length;
          if (
            isShortString &&
            matchStartPercentage <= BeginningOfStringPct &&
            matchRangeDiscount >= MinMatchDensityPct
          )
            matchRangeDiscount = 1;
          if (matchRangeDiscount >= MaxMatchDensityPct) matchStartDiscount = 1;
        }
      }

      // discount the scores of very long strings
      score +=
        remainingScore *
        Math.min(remainingSearchRange.length, LongStringLength) *
        matchRangeDiscount *
        matchStartDiscount;

      score /= searchRange.length;

      return score;
    }
    // The failed prefix must not leave matches behind when retrying.
    hitMask.length = initialHitMaskLength;
  }

  return 0;
}

class Range {
  location: number;
  length: number;

  constructor(location = -1, length = 0) {
    this.location = location;
    this.length = length;
  }
  max(max?: number) {
    if (max !== undefined) this.length = max - this.location;
    return this.location + this.length;
  }
  isValid() {
    return this.location > -1;
  }
}

function rangeOfString(
  string: string,
  substring: string,
  searchRange = new Range(0, string.length),
) {
  const stringToSearch = string.slice(searchRange.location, searchRange.max());
  const subStringIndex = search(stringToSearch, substring);
  const result = new Range();

  if (subStringIndex > -1) {
    result.location = subStringIndex + searchRange.location;
    result.length = substring.length;
  }

  return result;
}

function addIndexesInRange(indexes: number[], range: Range) {
  for (let i = range.location, len = range.max(); i < len; i++) {
    indexes.push(i);
  }

  return indexes;
}

export default quickScore;
