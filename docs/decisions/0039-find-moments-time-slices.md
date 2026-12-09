# 0039 — Find Moments: each 10 minutes gets its own share of suggestions

**Status:** Accepted · 2026-12-09 (founder's "Find Moments gives no suggestions near the end of long games" fix).
Changes how [0029](0029-find-moments.md)'s per-hour limit is applied. Scoring, threshold, spacing and mark clearance
are unchanged. No schema change.

## Why
The picker kept only the strongest `ceil(minutes / 3)` suggestions (20 per hour) across the whole video. In a long game
the strongest cheers all reach the classifier's ceiling (crowd reaction capped at 1) and score within a point of each
other. The tie went to the quieter early-game crowd, because a cheer lifts higher above a quiet floor. On the founder's
68.9-minute Northwood vs Edison game, all 23 places went to the first 54 minutes and **minutes 55–69 got none**, though
they had 39 peaks above the threshold scoring up to 9.69 against a cut-off of 9.74
([investigation](../investigations/find-moments-tail.md)). The founder judged the suggestions themselves good, so the
scoring stays; only the limit changes.

## Decision
- **Slices.** The video is split into consecutive **10-minute slices** (`MomentPicker.Settings.sliceLength`, 600 s);
  the last may be shorter.
- **A limit per slice**, at the same rate: 20 per hour for the slice's length, **rounded up**, so a full slice gets 4
  and every slice of 2 minutes or more gets at least 1.
- **A last slice under 2 minutes joins the one before** (`minimumSliceLength`, 120 s). Deviation from the spec's
  "the last slice may be shorter": a 30-second tail as its own slice would get a whole place (rounding up), and a
  0-place slice would lose a final-buzzer cheer. Joined, those seconds compete inside a slice with room (an 11.5-minute
  last slice gets `ceil(11.5 / 3) = 4`).
- **Strongest first within each slice.** Peaks are taken strongest first across the whole video; each is kept only while
  its own slice has room. That is the same as choosing each slice's strongest and merging them in time order, and it
  keeps 0029's rules across slice boundaries: **20 s spacing** (the stronger of two close peaks wins even when they sit
  either side of a boundary) and **13 s clearance** from existing marks.
- **Ties** (common at the ceiling): equal scores go to the higher loudness lift, then the earlier time. This order
  already existed; it is now covered by tests, so the same numbers always give the same list.
- **A video of 10 minutes or less** is one slice with the old limit (`max(1, ceil(minutes / 3))`): unchanged.
- **Scan Again** runs the same picker, so it gets the slices. As in 0029's amendment, accepted and dismissed suggestions
  and their marks are kept, nothing new comes within 20 s of them or 13 s of a mark, and they don't use up their slice's
  places.
- `FindMomentsTailDiagnostics` (the skipped investigation harness) mirrors the slices and still checks its selection
  against `MomentPicker.pick`; it also prints the old whole-video choice for comparison.

## Effect on the total
Rounding up per slice adds a little over the old whole-video limit, under one per slice:

| Video | Before | Now |
|---|---|---|
| Under 10 min | `ceil(minutes / 3)` | the same |
| 60 min | 20 | 24 (4 × 6) |
| 68.9 min (Edison) | 23 | 27 (6 × 4 + 3) |
| 70 min | 24 | 28 |
| 90 min | 30 | 36 |

About 20 % more to review on a full game, in exchange for every 10 minutes being represented. Quiet slices give back
their unused places (no peaks above the threshold, no suggestions), so a game with a dead stretch gets fewer.

## Results
- **Tests** (`FindMomentsTests`): a 70-minute timeline whose first hour is full of ceiling-level cheers and whose last
  10 minutes has weaker real cheers gets 0 suggestions after 60:00 with the old limit and 4 with slices, 28 in total;
  slice sizes and the merged short tail; videos under 10 minutes pick exactly as before; spacing and mark clearance
  across the 10:00 boundary; ties decided the same way every time; Scan Again of the long game keeps decisions and still
  fills the last slice.
- **Simulator** (a generated 70-minute video, real classifier): the old limit put 0 of 24 in the last 6 minutes; slices
  give 28, 4 of them after 60:00 (60:42, 64:12, 66:32, 67:42). Same list on both test Simulators. See
  [testing](../testing/simulator-verification.md).
- **Not measured:** the Edison game itself. Its scan was deleted when it finished, so it needs a Scan Again on the
  founder's phone; the investigation's numbers predict the last slice gets its places.

## Tradeoffs
- More suggestions on long games (table above).
- A slice's 4th place can be weaker than a 5th-best peak in a busier slice: the list is spread through the game rather
  than strictly the 27 strongest.
- Slices are fixed 10-minute blocks from 0:00, not periods or halves; a cheer just after a boundary competes in the next
  slice.
- Per part, as before: each video of a multi-part game is sliced on its own.
