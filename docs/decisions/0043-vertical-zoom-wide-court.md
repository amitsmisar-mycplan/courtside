# 0043 — Vertical on wide-court footage: a Zoom choice in Mac folder exports, Wide by default; analyzer unchanged

**Status:** Accepted · 2026-12-15 (founder's "Mac step 5, Vertical keeps the play in frame on wide-court footage" brief).
Extends [0042](0042-mac-vertical-folder-export.md); evaluated under [0033](0033-auto-follow.md)'s rule. Built on
`fix/vertical-follow-wide-court`. Diagnosis and per-clip numbers:
[`docs/spikes/vertical-follow-wide-court.md`](../spikes/vertical-follow-wide-court.md).

## Why
The founder's Vertical of a Part 3 clip from "vs Huntington Beach High" (slow-mo, 23.5 s, hand-held from the bleachers)
missed the play while the Original was fine. He asked for a diagnosis first, then an evaluation of the analyzer at
Medium and Wide, an analyzer change only if it clearly wins, and a Zoom choice in the Mac's folder export.

## What the diagnosis found
- **One fixed window.** The clip's stored automatic aim track has a single point, so step 4's export showed one
  Medium window for all 23.5 s. Recomputing auto-follow gives the same point: the motion center jumps (0.80, 0.25,
  0.21, 0.54, 0.31, 0.77 … within seconds), and AutoAim can't find a second point worth adding.
- **H2 (near-camera movers pull the center): true.** The bottom band (spectators, a man walking past) and big
  near-camera patches pull the densest stretch, but capping them didn't help overall (variant C below).
- **H1 (Medium too narrow): supported in practice.** Every marked play fits inside Medium's half-width window, but
  with no room for the aim to be off: 240 of 349 seconds in frame at Medium, 311 at Wide.
- **H3 (smoothing or lag): not supported.** The smoothed, capped plan beats steering straight from the raw center.

## Evaluation (0033's rule)
- **Moments:** 26 moments, 349 sampled seconds (one a second):
  - 10 Huntington Beach moments: both baskets, fast breaks, half-court sets and the Part 3 clip;
  - the 16 Northwood clips from 0033, as the no-regression check.
- **Ground truth:** the core play (ball handler or shooter and the nearby play) marked per second from gridded
  frames, before any window was compared with it.
- **Counting:** a second is in when the window covers the core play, with 0.03 of the width allowed at each edge.
  The variants and the rule were frozen before counting.

| | Seconds | A: today's analyzer, Medium | B: today's analyzer, Wide | C Medium | C Wide |
|---|---|---|---|---|---|
| Huntington Beach (10 moments) | 141 | 105 | 130 | 99 | 126 |
| Northwood (16 clips, 0033) | 208 | 135 | 181 | 140 | 177 |
| **All 26** | **349** | **240** | **311** | **239** | **303** |
| Part 3 slow-mo alone | 24 | 16 | 20 | 16 | 22 |

C: each separate mover (a connected patch of moving pixels) weighs at most 0.3 % of the counted area, about one far
player, so a big near-camera mover can't outweigh a small group far away. The spike has the per-moment table.

## Decision
### The analyzer is unchanged
C keeps the play in frame in no more seconds than A at either zoom (239 against 240 at Medium, 303 against 311 at
Wide), and is worse in 7 moments at Medium and 6 at Wide. By the rule it does not ship.
- `MotionAnalyzer`, `AutoAim`, `MotionScanFile.currentVersion` and every saved scan and stored aim track stay as they
  are.
- The phone's auto-follow, Vertical and reels behave exactly as before.
- The harness and C are kept in the branch history only (commit `d35feef`), not in the app.

### Zoom choice in the Mac folder export
- **The choice.** The folder export sheet has a **Zoom** choice, **Wide / Medium / Tight**, under Format. It shows
  whenever the export makes a Vertical (Vertical or Both) and applies to every clip in the export.
- **Remembered.** `FolderExportSettings` keeps it as `lastFolderExportZoom` in `UserDefaults`. It defaults to **Wide**,
  which won the evaluation (311 against 240, worse in only 2 of 26 moments, by one second each).
- **Applied to every landscape clip.** Through `AutoFollowBatch`, for both kinds of clip: stored aim points are kept
  and aimed at the chosen zoom, and clips without them follow the action at it.
- **A clip that can't zoom that far** (for example 720p at Tight) uses the closest wider preset it allows
  (`FramingPreset.closest(to:videoSize:)`, the rule `FramingPreset.starting` already used for Medium).
- **Unchanged:**
  - reels stay at Medium (`AutoFollowBatch`'s default), and the phone's editor still opens at Medium;
  - nothing is stored on the clip, so no database change.

## What it does not fix
- **Wide still loses the play in 38 of 349 seconds (11 %).** Most of these are fast end-to-end breaks, where the camera
  pans faster than one window-width a second, or the camera led the play.
- **A clip whose motion center jumps still gets one fixed aim.** Wide's wider window holds more of the court around it;
  that is the whole of the improvement on the Part 3 clip (16 → 20 of 24).
- Fixing those per clip would take a stored zoom on the clip and a "Frame it…" on the Mac (aim points and zoom set by
  hand). That needs a database change and its own decision, and is not built.

## Alternatives considered
- **C (cap near-camera movers):** fails the rule; see above.
- **Ignoring the bottom of the picture:** near-sideline players on the Northwood footage reach 80 % of the height, so a
  fixed cut would drop real play. Not evaluated as a variant, since the brief allows one frozen variant C and the
  capped-mover version covered the same cause without a fixed line.
- **Changing AutoAim (more points, lower minimum gain):** outside the analyzer change the brief asked for. It wouldn't
  help a center that is wrong, only one that jumps. Listed as a possible follow-up.

## Tests
`ExportFolderVerticalTests`:
- the zoom starts Wide and is remembered;
- the zoom row matters only when a Vertical is made;
- the chosen zoom reaches a stored-aim plan at Wide, Medium and Tight, with the points kept;
- a following plan is made at Wide with AutoAim's keys at that zoom;
- a 720p clip asked for Tight uses the closest wider zoom.

The suite's session helper now passes Medium explicitly, so step 4's tests still check what they were written for.
The phone's Vertical and reel checks are unchanged.
