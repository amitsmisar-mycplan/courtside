# Spike: Vertical on wide-court footage (Mac step 5)

**Date:** 2026-12-15 · **Branch:** `fix/vertical-follow-wide-court` · **Outcome:** [decision 0043](../decisions/0043-vertical-zoom-wide-court.md)

## The report
Part 3, 1:15–1:28 of "vs Huntington Beach High". It's the slow-mo version: 23.5 s, 1920×1080, clip `777CCD7E`, stored as
"0.59 to 1.12", slow segment 8.32–11.82 s at 0.25×. The Original is good; the Vertical misses the play. The footage is
hand-held from the bleachers and pans, with spectators' heads in the bottom-left foreground. The founder's leads:
- around 9–13 s the window sits right of the play, on a big near-camera player (#23);
- around 1 s the window starts right of the play;
- from 15–21 s it drifts left and pulls in the heads.

His hypotheses: **H1** Medium is too narrow; **H2** the densest-40 % stretch is pulled by big near-camera movers;
**H3** smoothing or the 1-window-width-per-second cap makes the window lag.

## Method
- **Copies only.** All 46 clips of the Mac library's one game were copied, read-only, to a scratch folder outside the
  repo, along with the 16 Northwood clips from 0033's evaluation (copied read-only from the founder's Simulator data).
  The copies, contact sheets and every output were deleted afterwards. Nothing was committed but numbers.
- **Harness.** An environment-gated test ran on the 'Courtside Tests' Simulator; it is in the branch history, commit
  `d35feef`, and is removed in the next commit. For each clip it read the frames once and ran each analyzer variant.
  It built AutoAim's keys at Medium and at Wide, and wrote the window's left and right edge at each whole second, plus
  the per-frame moving-pixel maps for diagnosis.
- **Ground truth.** One frame a second per clip went into a gridded contact sheet, with lines every 10 % of the width.
  For each second I marked the core play: the ball handler or shooter and the nearby play, as a [left, right] share
  of the width. All 26 moments (349 seconds) were marked before any window was compared with them.
- **Counting rule** (frozen before counting): a second is "in" when the window covers the core play, with 0.03 of the
  width allowed at each edge for marking error.

## What the data says

### First, a cause outside the three hypotheses: one fixed window
Clip `777CCD7E` has a stored automatic aim track with **one** point (x = 0.454). Step 4's folder export uses stored
tracks as they are, so the founder's Vertical was one fixed Medium window, about 0.20–0.70 of the width, for all
23.5 s. Recomputing auto-follow live gives the same single point (0.458), so the stored track isn't stale. AutoAim
settles on one point because the motion center it gets jumps around too much to follow:

| s | 0 | 1 | 4 | 5 | 6 | 7 | 8 | 9 | 11 | 13 | 16 | 20 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Core play (marked) | .35–.55 | .30–.60 | .20–.50 | .25–.55 | .40–.80 | .55–.90 | .50–.95 | .45–.85 | .40–.80 | .40–.75 | .35–.70 | .20–.55 |
| Analyzer center x | .80 | .76 | .37 | .73 | .25 | .21 | .54 | .31 | .77 | .63 | .42 | .28 |

Adding a point never cuts the average miss by AutoAim's minimum gain, so the greedy plan stops at one aim, at the
median. At Medium that window misses 8 of 24 sampled seconds (6–11 s and 13–14 s), where the play has moved into the
right half. Both of us see the play out of frame at 9–13 s. The founder places the window right of the play; my marks
put the play right of a window that never moves. His re-export at Wide and Medium settles it either way (checklist in
`docs/testing/device-acceptance.md`). There is no drift at 15–21 s in the window itself; the camera pans left, so the
heads come into the still window.

### H2, near-camera movers: true, but fixing it alone doesn't help
- At 4.3–5.3 s the bottom band of the picture (70–92 % of the height) carries 266–471 moving pixels. Those are
  near-camera spectators and a man walking past.
- At 4.26 s the largest moving patch is 352 grid pixels, 40 rows tall, against 27 pixels for the biggest far player
  at 16.4 s.
- At 7.27 s the bottom band's center is at 0.21 (the foreground heads), while the court band (40–70 % of the height)
  sits at 0.45–0.58, nearer the play.

So big near-camera movers do pull the densest stretch. Variant C capped each separate mover (a connected patch of
moving pixels) at 0.3 % of the counted area, about one far player. It took the pull away, but gave scattered small
movers (the bench, the crowd, the far baseline) more say. Overall it was no better (table below).

### H1, Medium too narrow: supported in practice
- Every marked core play fits inside Medium's window (at most 0.45 wide against 0.5), so Medium isn't too narrow in
  principle.
- But it leaves almost no room for the aim to be off: today's analyzer keeps the play in frame in 240 of 349 seconds
  at Medium, and **311 of 349 at Wide**.
- On the Part 3 clip, Wide's three-point plan holds it in 20 of 24 seconds (16 at Medium).

### H3, smoothing or lag: not supported
Steering straight from the raw analyzer center does worse than the smoothed, capped plan: 175 against 240 at Medium,
287 against 311 at Wide. The smoothing and the cap help. The misses are where the center is wrong or jumping, not
where the window trails a center that is right.

## Results (frozen rule, seconds in frame)

| Moment | What happens | Seconds | A Medium | A Wide | C Medium | C Wide |
|---|---|---|---|---|---|---|
| Part 3 slow-mo (`777CCD7E`) | Break to the HB basket, then a half-court set; heads in the foreground | 24 | 16 | 20 | 16 | 22 |
| `A8136C47` | HB-basket free throw, then a half-court set | 13 | 4 | 13 | 4 | 13 |
| `BC917BD2` | Eagle-end half-court; ref near the camera | 13 | 13 | 13 | 13 | 13 |
| `C395CC21` | HB basket; near-camera ref and heads | 13 | 12 | 13 | 12 | 12 |
| `1F5F5EE3` | Transition, fast break | 14 | 10 | 14 | 9 | 11 |
| `A07BE2AF` | Break from the eagle end to the HB end | 13 | 10 | 10 | 10 | 10 |
| `8E9A484E` | Eagle-end half-court; near-camera spectators at the right | 13 | 8 | 13 | 8 | 13 |
| `38F61670` | Half-court, a fast break at 6–8 s, then HB | 13 | 9 | 11 | 9 | 11 |
| `AFE66463` | Heavy foreground; inbound, then a break | 12 | 11 | 11 | 8 | 8 |
| `B77F77C3` | HB half-court, then a break to the eagle end | 13 | 12 | 12 | 10 | 13 |
| **Huntington Beach (10)** | | **141** | **105** | **130** | **99** | **126** |
| **Northwood, 0033's 16 clips** | | **208** | **135** | **181** | **140** | **177** |
| **All 26** | | **349** | **240** | **311** | **239** | **303** |

Northwood per clip (A Medium / A Wide / C Medium / C Wide, of 13):

| c39 | c40 | c41 | c42 | c43 | c44 | c45 | c46 |
|---|---|---|---|---|---|---|---|
| 7/13/7/13 | 13/13/13/13 | 8/10/8/10 | 5/12/5/12 | 6/12/9/11 | 10/12/10/12 | 11/13/8/13 | 7/11/7/9 |

| c47 | c48 | c49 | c50 | c51 | c52 | c53 | c55 |
|---|---|---|---|---|---|---|---|
| 7/6/5/6 | 8/10/6/11 | 9/11/11/11 | 2/9/9/11 | 10/13/11/13 | 13/12/11/12 | 6/11/7/7 | 13/13/13/13 |

## Conclusions
- **Zoom is the lever.** Wide (B) beats Medium (A) by 71 seconds (240 → 311). It is worse in only two moments, each
  by one second: Northwood c47 (7 → 6 of 13) and c52 (13 → 12).
- **The analyzer change (C) fails the rule.** It is not clearly better than A at either zoom: 239 against 240 at
  Medium, 303 against 311 at Wide. It is worse than A in 7 moments at Medium and in 6 at Wide. The analyzer stays as it is.
- **Even Wide loses the play in 38 of 349 seconds (11 %).** The worst are Northwood c47 (6 of 13), c50, c53 and
  `A07BE2AF` (10 of 13): fast end-to-end breaks where one aim per second of camera pan can't keep up, or the camera
  operator panned ahead of the play.
- **Reels.** A 9:16 reel frames its clips with the same `AutoFollowBatch` at Medium, so they have the same gap: these
  numbers say Wide would hold the play in about 89 % of sampled seconds against 69 %. Reels are unchanged here, and
  this is listed as an extra.

## One reviewer, coarse marks
The marks are one reviewer's judgment from small frames, often without a visible ball, to the nearest 0.05 of the
width. The difference between A and B is far larger than that error; the difference between A and C is not.
