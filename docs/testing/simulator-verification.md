# Simulator verification (steps 1–5)

## Automated tests — 20/20 passing

```
xcodebuild -project Courtside/Courtside.xcodeproj -scheme Courtside -destination 'platform=iOS Simulator,name=Courtside Tests' test
```

- `ClipWindowTests` — all five spec cases (t=2s clamp, 1s before end, exactly 0, exactly duration, zero-length game) plus nudge and settings clamping
- `StorageManagerTests` — relative filenames only, backup exclusion on `Games/` and `Clips/`
- `ClipExportTests` — real HEVC export of a generated, rotated video: duration within 0.1 s, rotation preserved (gotcha #7), first frame within one frame of target

## Manual walkthrough — 2026-09-26, iPhone 17 Simulator, iOS 27

Test material: 5-minute generated video with a timecode on every frame.

| Check | Result |
|---|---|
| Import from Photos, copied into `Documents/Games/` | ✅ |
| `Games/` has backup-exclude attribute | ✅ |
| Duration correct (5:00); label uses embedded creation date | ✅ |
| Marking screen landscape-locked, playing | ✅ |
| Marks at 1×, 1.5×, 2×; ticks on scrub bar | ✅ |
| Debounce: two quick taps → one mark | ✅ |
| Undo removes the last mark | ✅ |
| Control strip taps don't place marks | ✅ |
| 5 clips extracted, windows = [mark − 10 s, mark + 3 s] | ✅ |
| Frame 10 s into each clip shows the tapped timecode | ✅ (all 5, incl. 2× marks) |
| Keep/Delete prompt with size | ✅ |
| Detail grid with midpoint thumbnails | ✅ |
| Nudge end +1 s: same file replaced, thumbnail regenerated | ✅ |
| Share sheet opens | ✅ |
| Delete game removes video, clips, thumbnails, rows | ✅ |

Fixed during the walkthrough: game page briefly laid out in landscape after Done; redundant Cancel on the Keep/Delete alert.

## Full-length run — 2026-09-30, iPhone 17 Simulator

Test material: a 55:35 phone **screen recording of a YouTube stream** of a youth game (1.89 GB, H.264,
portrait 1080×2316, ~23 fps, no audio). The game fills a band across the middle of the frame; the last minutes are
YouTube's "More videos" page. Kept private in `~/Documents/Courtside Test Videos/` — not in git, not shared.

| Check | Result |
|---|---|
| Import 1.89 GB from Photos | ✅ ~10 s (same-volume clone, so the progress bar barely shows) |
| Duration and label | ✅ 55:35; label "Game — Sep 10, 2026" from the recording date |
| 20 marks spread over 0:11–43:20, 12 at 1× then 8 at 2× | ✅ 20 ticks, count 20, Undo shown after each |
| 2 s debounce | ✅ rapid taps were collapsed (had to pace test taps ≥ 2 s apart) |
| Extract 20 clips | ✅ 20/20, 0 failures, no partial files left; **7 min 49 s** total (~23 s/clip, software HEVC) |
| Clip windows and length | ✅ every clip exactly [mark − 10 s, mark + 3 s], 13.00 s |
| Portrait preserved | ✅ every clip 1080×2316, same framing as source |
| Each clip contains the tapped moment | ✅ 19/20 matched the source frame at the mark exactly; the 20th is on a static screen (source frames identical ±2 s), so it can't be distinguished — window and duration correct |
| Keep = forever | ✅ Keep stored `keepsVideo`; game page shows "is kept. Delete…"; no expiry |

**Finding:** portrait videos are tiny in the landscape-locked marking screen — the whole portrait frame is fitted into
the landscape height, so the game is a small strip. See [open question 3](../status/open-questions.md).

## Slow motion — 2026-10-01, iPhone 17 Simulator

Test material: generated games with an on-screen timecode, a moving ball and a 440 Hz tone — 60 fps landscape,
30 fps portrait, 24 fps (in `~/Documents/Courtside Test Videos/Synthetic/`). Your spec's seven steps:

| # | Check | Result |
|---|---|---|
| 1 | 60 fps clip → 0.25× render | ✅ 23.50 s (= 13 − 3.5 + 14); frames land where the math says — 16 s into the render shows the tapped moment; audio tone → **silence** (rms 0.000) through the slow part → tone; landscape transform kept |
| 2 | 30 fps → 0.25× disabled, 0.5× works | ✅ "This video was recorded at 30 fps, so 0.25× isn't available."; 0.5× render 6.00 s, **portrait rotation identical to source** |
| 3 | 24 fps → slow mo disabled | ✅ "…24 fps, which doesn't have enough frames for slow motion." No controls, no empty preview |
| 4 | Drag segment to both clip edges | ✅ clamps to 0.0–13.0 s; dragging clears the stale preview |
| 5 | Delete clip | ✅ clip file, slow-mo file, thumbnail and row all removed |
| 6 | Re-render at another speed | ✅ 0.25× → 0.5×: only the new `-slowmo-0.5.mov` remains |
| 7 | Preview ×10 without rendering | ✅ memory flat at 398–403 MB (one-time +17 MB on first preview for the decoder) |

Also checked: migration of the existing 20-clip store (6 new columns, all rows intact); new clips store `markSeconds`;
default slow window 8.0–11.5 s centred on the tap; storage totals include slow-mo files; Original / Slow Mo toggle.

**Bugs found and fixed during this run**
- Slow Mo sheet stuck on "Checking the video…" — the session was never asked to read the frame rate.
- Rendering a clip that is slowed **end to end with sound** failed ("couldn't be exported"): the audio track would be
  nothing but silence. Now the render has no audio track in that case. Regression test added.
- Polish: "Save Slow Mo" label wrapped (now "Save"); empty preview shown at 24 fps; "1 marks" / "1 Clips".

## Real camera footage — 2026-10-06, iPhone 17 Simulator

17 videos shot Oct 4 (15 phone: 4K landscape ~30 fps with audio, 1.5 s – 4.5 min; 2 DJI: 1080p 30 fps stored sideways with a
rotation flag). Kept in `~/Documents/Courtside Test Videos/` — not in git. Resulting clips copied to `Clips - Oct 4 test/`.

| Check | Result |
|---|---|
| Import 875 MB 4K video | ✅ ~2 s |
| DJI rotation (stored 1080×1920, shows 1920×1080) | ✅ plays upright in marking, clip player, clips and slow mo |
| Clip export, DJI 1080p | ✅ 2 clips in 104 s, 30 fps, audio kept |
| Clip export, phone 4K | ✅ 13 s 4K clip in **120 s** (software HEVC — device will be much faster), 24 MB |
| 1.5 s video, tap at its end | ✅ one clip covering the whole video (0–1.51 s), no error |
| Slow mo, 30 fps footage | ✅ 0.5× only, with the 30 fps explanation |
| Slow mo render, real footage | ❌ → ✅ failed with -16364; fixed by H.264 fallback ([decision 0009](../decisions/0009-slowmo-h264-fallback.md)). DJI and 4K renders: 16.5 s, rotation kept, **real gym audio** before/after, silent during |
| Slow mo, 1.5 s clip | ⚠️ switched off with "recorded at 26 fps" — the phone shot 30 fps; very short clips under-report. Accepted as is (open question 4) |
| Incomplete file (`…111052.mp4`, first transfer) | Detected outside the app (no index/`moov` box); the re-sent copy is fine |

**Finding:** none of the parent's footage is 60 fps, so 0.25× never appears with it (phones default to 4K30).

## 2026-10-30 — Oct 7 / Oct 14 footage, unplayable-video notice

14 new videos (Oct 7: 3 phone + 5 DJI; Oct 14: 6 phone), all 30 fps. Kept in
`~/Documents/Courtside Test Videos/Test Clips Oct 30/` — not in git.

| Check | Result |
|---|---|
| Upright phone video (`20261007_165634`, stored 3840×2160 with a 90° rotation) | ✅ plays upright in marking; 4 clips made, upright |
| Simulator lost its audio device (error -66680 → AVPlayer -11800/-12746) | Black marking screen with a *pause* button, no message. Simulator-only; fixed by restarting the Simulator |
| Same failure, after the fix | ✅ "This video can't be played right now — Nothing has been deleted…"; taps don't place marks. Checked with a broken stand-in file; the real video was set aside and restored |

## Full-screen slow-mo preview — 2026-10-30, iPhone 17 Simulator

Decision [0012](../decisions/0012-slowmo-fullscreen-preview.md). Footage from `Test Clips Oct 30` (not in git), one
clip each. Note: `DJI_20261004_103320_13` is stored 1080×1920 with a 90° rotation tag, so it *shows* landscape; the
portrait cases are `20261007_165634` (phone, shows 2160×3840) and `DJI_20261007_173820_19` (1080×1920, no rotation).

| Check | Result |
|---|---|
| Poster in the sheet | ✅ frame at the tap, real shape: portrait posters tall (height capped), landscape 16:9 |
| Portrait phone clip (`20261007_165634`) | ✅ stays portrait, fills the width edge to edge, no letterbox |
| 6.4 s portrait DJI clip (`…173820_19`) | ✅ fills portrait; slow part 1.3–4.8 s so it starts from 0; loops (10 s output, still playing 13 s later from the start) |
| 4K landscape (`20261004_130544`) | ✅ screen turns to landscape by itself, fits without cropping; back to portrait on close |
| Rotation-tagged DJI (`…103320_13`) | ✅ treated as landscape, upright |
| Tap to pause / resume | ✅ portrait and landscape; pause symbol stays while paused |
| Close → editor | ✅ speed, slow part, everything unchanged |
| Reopen, same settings | ✅ instant (same item), restarts before the slow part |
| Change the slow part, reopen | ✅ new composition plays the new segment |
| Change speed | Not possible on this footage (all 30 fps → 0.5× only); covered by `SlowMoPreviewTests` with a 60 fps clip |
| Memory across opens (4K clip, `footprint`) | 104 MB before → 121 MB after 5 opens → 133 MB after 5 rebuilds → **123 MB after 15**; 121 MB with the sheet closed. Flat — no growth per open |

One preview tap in the very first session didn't pause; not reproduced in later tries (several first taps worked). The
Simulator's screenshots lag the screen by a moment, which explained a similar "missed" mark tap. Watch for it on the device.

## Game library — 2026-10-30, iPhone 17 Simulator

Decision [0013](../decisions/0013-game-library.md).

| Check | Result |
|---|---|
| v1 store upgrade (4 games, 9 clips, marks, slow-mo names) | ✅ backed up, installed over it: every game, mark and clip identical; 4 new columns, all empty |
| Existing names | ✅ still shown as titles ("Game — Oct 4, 2026") |
| Edit: opponent, score, notes | ✅ opponent field ready to type; Next → score (number pad); row shows "vs Lakers  54–48" |
| Details survive relaunch | ✅ force-quit and relaunch: opponent, score, notes kept (also read straight from the store) |
| Import creates a game | ✅ created before any question; date from the video (Oct 14); "Later" → "Untitled game", newest first |
| Swipe to delete | ✅ confirmation names the clips; the game's video file removed, other 4 games' files and 9 clips untouched |
| Empty state | ✅ fresh iPhone 18 Pro Simulator: message + "Record a Game" + "Import a Video" (Files / Photos menu) |
| Recording creates a game | Unit test (no camera in the Simulator): created untitled, before any footage is at risk |

## Undo and clip delete — 2026-10-30, iPhone 17 Simulator

Decision [0014](../decisions/0014-undo-stack-and-clip-delete.md).

| Check | Result |
|---|---|
| Tap 5, undo 3 (playback marking) | ✅ button "Undo 5" → three taps → the last three marks removed, first two kept (read from the store) |
| Same on a recorded game | Unit test only (no camera in the Simulator); same code path |
| Swipe a clip → Delete | ✅ record and clip file removed |
| Select 2 → Delete | ✅ "Delete 2 clips?" confirmation; both files gone, no leftover files (thumbnails included); other games' 6 clips untouched |

Simulator note: taps sent within ~1 s of a screen appearing, or right after a relaunch, are sometimes dropped by the
Simulator's input connection. Pace scripted taps; check on a device.

## Trim a clip — 2026-10-30, iPhone 17 Simulator

Decision [0015](../decisions/0015-clip-trim.md). Test clip on the 4:28 Oct 4 game: tap at 0:11.8, clip 0:01.8–0:14.8.

| Check | Result |
|---|---|
| Trim screen | ✅ frame strip 0:00–0:26.8 (30 s before the tap clamped to the video start; 15 s after), handles, tap line, "13.0 sec", "10.0 s before · 3.0 s after"; Save and Reset off until something changes |
| Drag past the start / end | ✅ stops at 0:00 and at tap + 15 s → 26.8 s |
| Drag the end onto the start | ✅ stops at 2.0 sec |
| Dragging exports nothing | ✅ clip file unchanged (size and date), no `.partial` file |
| Reset to Default | ✅ back to 10 s / 3 s; Save off again |
| Save (end +5 s) | ✅ progress bar, Cancel off; ~3.5 min for 4K in the Simulator. Range 0:01.8–0:19.8, tap unchanged, same filename, 25.9 → 35.7 MB, file count unchanged, no `.partial` |
| Relaunch | ✅ clip shows 0:01–0:19 · 18 sec with a new thumbnail; the file is 18.02 s |
| Full game video gone | ✅ Trim disabled: "The full game video was deleted, so this clip can't be trimmed." (flag set briefly in the store, then restored; no file touched) |

## Save to Photos — 2026-10-30, iPhone 17 Simulator

Decision [0016](../decisions/0016-export-to-photos.md).

| Check | Result |
|---|---|
| Permission prompt | ✅ add-only, shown on first save before any rendering, with the new usage text |
| Don't Allow | ✅ "Courtside can't save to Photos" + Open Settings (opens Settings); nothing rendered, no temp file |
| Vertical, 13 s upright phone clip (9:16, 4K) | ✅ **46 s**; 1080×1920 HEVC, 13.00 s video, audio 0.00–12.96 s; fills the frame, upright |
| Vertical, 18 s landscape 4K clip | ✅ **70 s**; 1080×1920, video fit to width over a blurred copy, audio 0.00–17.99 s |
| Original | ✅ ~1 s, the clip file itself (3840×2160), not re-encoded; clip kept |
| Cancel at 18 % | ✅ back to the format choice; temp folder empty (export + partial gone); nothing added to Photos |
| Temp files after save | ✅ `tmp/Exports` empty |
| Sheet label | ✅ Original says "9:16" with a tall icon for an upright clip, "16:9" for landscape |

Simulator encoding is software; a device should be much faster. **Not verified:** device timing, how the saved video looks
in the Photos app and Instagram/TikTok, audio sync by ear.

## Game labels — 2026-11-02, iPhone 17 Simulator

Real footage: the 4K `20261031_132814` recording (the leftover "Recovered" game), on the existing store.
- [x] Existing store opened on the new schema: every game, mark and clip kept; team and tournament empty
- [x] Edit screen shows Team, Opponent, Tournament, Date; saved "Eagles" / "Lakers" / "Fall Classic"
- [x] Title became "Eagles vs Lakers"; list row second line "Fall Classic · Nov 2, 2026 at 08:22"; other games unchanged
- [x] Settings → Game labels: "My team" field and "Label on exported clips" (Open and close by default)
- [x] Export sheet: "Adding label, takes longer" under Original; progress reads "Making video with label…"
- [x] Original (16:9, 9.7 s clip) frames from the saved file: label lower-left at 1 s and 8.5 s, nothing at 5 s
- [x] Vertical (9:16) frames: label at 1 s on the blurred area below the video, above the caption band; nothing at 5 s
- Screenshots and frames stayed on this Mac (scratchpad); none are in the repo
- [ ] Tournament suggestions (unit-tested; no second game with a tournament in this store yet)

## Label on Share — 2026-11-02, iPhone 17 Simulator
- [x] Share on a labelled game's 6 s clip: progress sheet ("Making video with label…", "Adding label, takes longer", Cancel)
- [x] Share sheet opened with the labelled copy (12.8 MB); label visible at 1 s in that file
- [x] Closing the share sheet removed the copy (`tmp/Exports` empty) and the progress sheet
- Fast path (label Off / no label text) and Cancel: unit-tested

## Not yet verified

- [ ] Real game **filmed on a phone camera** from the stands (landscape, with audio, 30/60 fps, rotation metadata) — the 2026-09-30 run used a screen recording
- [ ] Determinate import progress on a slow source (Files app / external drive) — Photos import is a near-instant clone
- [ ] Save Video to Photos (add-permission prompt appears only on save)
- [ ] Import from the Files app (security-scoped access)
- [ ] Insufficient-disk-space message on import
- [x] Slow motion on real phone footage (30 fps, real audio) — 2026-10-06
- [ ] Slow motion on 60 fps phone footage; whether real iPhones need the H.264 fallback
- [ ] Save to Photos on a device: vertical export time for a 13 s clip, plays correctly in Photos, audio in sync by ear
- [ ] Full-screen slow-mo preview on a device: turning to landscape while held upright, and speed change with 60 fps footage

## Faster label export — 2026-11-02, "Courtside Tests" Simulator (iPhone 17 Pro, iOS 27)

`LabelExportTimingTests` (skipped unless `TEST_RUNNER_COURTSIDE_TIMING_SOURCES` lists videos) cuts a 13 s clip from the
middle of each source through `ClipExtractor` into a temporary folder, times the exports, and removes everything it
made. Sources (read only): `20261004_105657.mp4` (4K HEVC) and `DJI_20261004_103320_13_null_video.mp4` (1080p).
One run each; seconds.

| What | 4K before | 4K after | 1080p before | 1080p after |
|---|---|---|---|---|
| No label, no frames drawn (frames copied) | 0.2 | 0.1 | 0.1 | 0.1 |
| Every frame re-made, nothing drawn, full size | — | 184.6 | — | 68.5 |
| Every frame re-made, nothing drawn, 1080p preset | — | 66.8 | — | 67.0 |
| Save to Photos, labelled (default) | 177.7 | **64.8** | 67.7 | 66.4 |
| Share, labelled (default) | 179.1 | **64.7** | 66.0 | 66.3 |
| Save to Photos, labelled, Full quality | — | 175.2 | — | 66.1 |
| Share, labelled, Full quality | — | 176.2 | — | 66.7 |
| Share right after saving (cached) | — | **0.0** | — | **0.0** |

Output: 4K labelled at 1080p is 1920×1080, 19.3 MB (Full quality 3840×2160, 25.9 MB). The time is the decode and
encode of every frame that drawing forces, not the label: drawing nothing through the same path costs the same.

Unit tests (`FasterLabelExportTests`): 1080p cap sizes (landscape, portrait upright, Vertical, never scaled up), label
present at 1080p, Full quality keeps size, cache reuse and invalidation (quality, label text, rewritten source), clip and
game deletion and launch cleanup remove cached copies, at most 4 kept, unlabelled Vertical still removed.

**Not yet checked in the Simulator UI:** the Settings picker and the elapsed time in the progress sheets (Simulator
access to "Courtside Tests" wasn't granted during this run).

## Games with more than one video — 2026-11-03, "Courtside Tests" Simulator (iPhone 17 Pro, iOS 27)

New app build on the test device. Video: the 5 s 4K clip `20261004_130244.mp4` in the device's Photos, added twice
(the same video may be added again, decision 0022).
- Import from the Games list as today: "vs Lakers", one part. The game page looked as before, with a new "Add Video"
  button under "Watch and Mark Plays".
- Add Video → Import from Photos: "Adding Video", then back to the game page with **2 Parts**: "Part 1 · 0:05" and
  "Part 2 · 0:05", each "0 marks · 26.1 MB". The totals read 0:10 and 52.3 MB, and "Watch and Mark Plays" made way for
  the Parts list.
- Tapped Part 2 and marked once (count 1). Done opened clip-making, which made 1 clip. The prompt read "Keep this
  game's videos? (26.1 MB)", only Part 2, the part with clips. Keep.
- Tapped Part 1: its marking screen started at 0 marks (Part 2's mark not shown), and one mark was placed. Clip-making
  ran with no prompt, because the game was already kept.
- Game page: "2 Clips" listed as "Part 1 · 0:00 – 0:05", then "Part 2 · 0:00 – 0:05". Both clips were clamped to their
  own 5 s part, and the kept line read "This game's videos (52.3 MB) are kept."
- Clip player: "Part 2 · 0:00 – 0:05 · 5 sec".
- Relaunched: the Games list shows one row for the game: 1 clip, 0:10, 63 MB.
- Fixed during the check: the part rows' text took the button's accent tint; it now uses plain colours.

Unit tests: `PartsMigrationTests` (old-format store → one part with everything intact; runs once; store backed up once)
and `MultiPartGameTests` (model, clamping, same tap time in two parts, trim bounds, per-part marking and Undo, resume
across parts, per-part expiry, prompt Delete, missing-file check, recovery, clip and game deletion).

Leftovers on this device from cut-off test runs earlier today: three "Recovered" 1:00 games and three small clip files
from test videos. They were left as they are.

## Clip quality — 2026-11-03, "Courtside Tests" Simulator (iPhone 17 Pro, iOS 27)

`ClipQualityTimingTests` (skipped unless `TEST_RUNNER_COURTSIDE_TIMING_SOURCES` lists videos) imports each source as a
game, taps once in the middle, makes the 13 s clip through `ClipExtractor`, trims it out by 2 s on each side, at each
setting, and removes everything it made. Sources (read only), the same as for 0021: `20261004_105657.mp4` (4K HEVC) and
`DJI_20261004_103320_13_null_video.mp4` (1080p). One run each; seconds.

| What | 4K before | 4K Full quality | 4K 1080p | 1080p before | 1080p Full quality | 1080p 1080p |
|---|---|---|---|---|---|---|
| Make 13 s clip | 307.9 | 187.8 | **67.8** | 131.3 | 78.0 | 80.9 |
| Trim to 17 s | 327.7 | 234.5 | **101.4** | 128.4 | 101.9 | 104.5 |

"Before" is the old code, measured first while the Mac was more loaded; "Full quality" is the same behavior measured in
the same run as "1080p", so those two columns are the fair comparison. Clip files: 4K at 1080p 1920×1080, 19.3 MB (Full
quality 3840×2160, 25.9 MB); 1080p sources 1920×1080 either way.

Unit tests (`ClipQualityTests`, 10): 4K landscape gives a 1920×1080 clip of the right length; 4K portrait stored
rotated and stored upright both give 1080×1920; 1920×1080, 1280×720 and 320×180 sources keep their size; Full quality
keeps 3840×2160; new clips through `ClipExtractor` follow the setting; trim follows the setting both ways; an existing
clip's file, size and window are untouched when the setting changes and clips are made again; a labelled 1080p export of
a 1080p clip keeps a 1920×1080 canvas; the default is 1080p.

Settings UI (app built and installed on "Courtside Tests"): "Clip quality" sits in its own section under Clip length, shows
"1080p (faster)" by default, and its menu offers "1080p (faster)" (checked) and "Full quality", with the footer "For new
clips and trims. 1080p is several times faster to make from 4K game videos. Clips you already have stay as they are."

## Vertical zoom — 2026-11-03, "Courtside Tests" Simulator (iPhone 17 Pro, iOS 27)

Unit and export tests (`VerticalZoomTests`, 17): zoom limits from the 1.5× cap (4K 100 %, 1920×1080 77 %, 1280×720 36 %,
320×180 none); zoom 0 matches the old layout exactly and zoom 1 fills the frame; window centered by default, 9:16, full
height at 100 %, wider than the video at 0 %; aim clamped inside the video, no up/down room within the slider's range;
portrait and square clips not framed; Share's plan stays Original; last zoom defaults to 60 % and is remembered after a
save; the sheet asks for framing only for landscape clips and shows the limit note at the cap; cached labelled copies
keyed by zoom and aim (same look reuses, a new zoom replaces). Exported frames from banded 4K and 1080p test videos at
zoom 0, 60 % and 100 % (1080p held to 77 %), plus 100 % aimed full left: every output is 1080×1920 and each column shows
the band the window math predicts; at 100 % the top and bottom rows are video, not blur; the label box stays inside the
lower-left safe area (≥ 5 % from the left, ends by 76 % across, between 20 % and 50 % up) and darkens what's under it at
every zoom; a portrait source gives the same frame with or without framing; a slow-mo render can be framed.

Export cost (`VerticalZoomTimingTests`, real footage, labelled Vertical save of a 13 s clip, seconds): 4K old layout 58.4,
zoom 0 % 64.9, 60 % 70.6, 100 % 74.1; 1080p old layout 58.0, 0 % 58.8, 60 % 70.6, 100 % (held to 77 %) 74.0. Outputs
1080×1920, 16–19 MB. See [0024](../decisions/0024-vertical-zoom.md#export-cost).

In the app (built and installed on "Courtside Tests"; game "vs Lakers", the 5 s 4K Part 1 clip): Save to Photos →
Vertical opens the full-height sheet with the still and the 9:16 window, "Zoom 60%" by default, centered. Dragged to 0 %
(window spans the width, hint "Blurred background above and below the video") and to 100 % (window full height, hint
"The sides outside the frame are cropped"), then dragged the window right. The zoom used last is the next default
(60 %, then 0 %, then 100 %). Saved at each; frames read back from the saved videos: 1080×1920 each; 60 % fills most of
the height with thin blur bands, 0 % is the old strip with the label in the blur below, 100 % fills the frame aimed
right with the label over the video. Photos add-only access was granted on this Simulator for the test (founder's
answer). Not seen in the UI: the "Zoom limited by video quality" note, since this Simulator has no landscape clip under
4K; it's covered by the session test. The three saved videos are left in that Simulator's Photos.

## Auto-follow — 2026-11-18, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE", iOS 27

**Unit tests** (`AutoFollowTests`, 15):
- **Analyzer**, on synthetic textured frames: a mover on the left and on the right; two movers together; a group and a
  lone mover; motion only in the edge strips (ignored, falls back to the center); no motion (center); a camera pan
  undone, with a scoreboard fixed to the screen ignored.
- **Aim points:** a play crossing the court becomes ≤ 5 eased points within the cap; a brief outlier is ignored; gaps
  are filled; zoom 0 needs none.
- **Cache:** checked against the file size; removed with the clip, the game and the slow-mo version; the launch sweep
  removes strays.
- **Sheet:** on by default for a clip with no aim; a drag or Add Aim Point turns the points manual; off stores one
  centered point and stays off on reopening; off by default until switched on.
- **Same scan path:** a queued scan matches a direct one.
- **Existing suites pass unchanged:** `AimKeyframesTests`, `FramingPresetTests`, `VerticalZoomTests`.

**Evaluation** (`AutoFollowEvaluationTests`, skipped unless `COURTSIDE_AUTOFOLLOW_EVAL` is set): 18 real moments
exported at Medium with and without auto-follow. The table and the default decision are in
[decision 0033](../decisions/0033-auto-follow.md#evaluation-the-default-rule). No media was kept.

**Screens** (branch build; both Simulators' data backed up first and restored after; files match, text size back to
Large, motion scans removed):
- **On, 17 Pro.** The switch is on and the frame is aimed at the action. "Follows the action automatically. Adjust if
  it's off." replaces the two steps, and the side warning is gone.
- **Video box height.** 612 px on the 17 Pro, the same as on main.
- **Wide.** It works too: the auto points are redone for the wider frame (2 points).
- **Off.** The two steps and the warning come back, and the video box stays 612 px. The Simulator's synthetic tap
  doesn't flip the new-style switch; a short swipe does. Check a real finger on the phone.
- **SE (720p-class test clip).** Auto-follow aims at the moving dot. Wide / Medium only, "Shows about 55%". The video
  box is 385 px (192 pt), the same as before.
- **Largest text, both phones.** The video is at its 160 pt minimum and the page scrolls. "Auto-follow" and its line
  wrap; nothing is cut off down to Save Vertical.
- **VoiceOver.** The switch's label is "Auto-follow" (the `Toggle` label). The progress line reads as one element.

## Framing presets — 2026-11-17, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE", iOS 27

Unit tests (`FramingPresetTests`, 6; `VerticalZoomTests` and `AimKeyframesTests` updated for the Medium default): Wide
keeps 2/3 and Medium 1/2 of the width on 4K and 1080p (zooms 0.231 and 0.463 on 0024's scale, the same window the export
uses); Tight is `maxZoom` (1.0 for 4K at 31.6 %, 0.771 for 1080p at 37.5 %); 720p offers Wide and Medium (Medium held at
the 0.362 cap), a 320×180 clip Wide alone; a 2560×1080 clip still lands on its shares. The session starts at Medium, reads
50 / 65 / 40 % for Medium / Wide / Tight on 1080p (45 % at the old 60 % default), warns with one aim point or on Tight and
not when the whole width shows, deselects the choice when Advanced moves the zoom, starts at Medium again after a save,
and keeps one zoom for the whole export.

In the app (data backed up first and restored afterwards; before screenshots are main's, from the clearer-screens check):
- 17 Pro, 4K landscape clip: Medium selected, "Shows about 50% of the court width.", the side warning; Wide 65 %, Tight
  30 %. Advanced opens the slider at 46 % for Medium. Video box 612 px tall, as before (613).
- SE, low-resolution landscape clip: Wide and Medium only (Medium is the clip's limit, 55 %). Video box 385 px, as before.
  A version that added "as close as this video's quality allows" to the readout wrapped to two lines and cost the video
  17 pt, so that note stays under Advanced.
- Largest text, both: the video at its 160 pt minimum as before; the segmented labels stay at their system size.

## Clearer Slow Mo and Vertical screens — 2026-11-17, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE", iOS 27

Copy and layout only: no export, model, storage or timing change, so no new unit tests; the full suite still passes.
Screenshots of both screens were taken on main first and again on this branch, at default and the largest text size
(data backed up first and restored afterwards; the one slow-mo render made during the check deleted).
- **Slow Mo** (17 Pro, 30 fps clip; SE, 60 fps clip): the video shows only a play icon (capped size, so it stays inside
  its circle at the largest text); Preview and "Save Slow Mo" share a row, Preview at its own width, and stack full width
  at the largest text instead of truncating. The summary reads "Slow part: 3.5 s. Final video: 16 s. About 2.8 MB." (SE)
  and the hint and the "your tap" label sit under the timeline, "your tap" under the yellow line (kept inside the
  timeline when the tap is at an end).
- **After Save Slow Mo** (17 Pro): back on the clip with Slow Mo selected and the note over the bottom of the video,
  which fades after 8 s; the video box doesn't move (the note is drawn over it).
- **Vertical** (17 Pro, 4K landscape; SE, low-resolution landscape): titled "Vertical Video"; outside the frame at 70 %
  dark with a 3 pt outline; "Only the bright part is kept." on the picture (capped size, one line); the two numbered
  steps; "Add Aim Point" turns into "Delete Aim Point" on a point; SE shows "This video's quality limits zoom to 36%."
  The video box is the same height as on main in every case (SE default 192 pt; largest text 160 pt, the minimum).

## Find Moments review layout — 2026-11-17, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE", iOS 27

Unit tests (`MomentReviewSessionTests`, 8): opening selects the first pending moment; a decided moment stays listed
until it fades, then leaves, and the next pending one is selected; deciding the last one stops the preview; reopening
with everything reviewed selects nothing; Undo brings a moment back, selects it and removes the mark Accept made;
undoing the last reviewed one turns "Show Reviewed" off; deciding twice does nothing; the full-screen arrows step
through the list, wrap, skip reviewed moments, and don't show for a single moment.

In the app (data backed up first and restored afterwards; the imported videos deleted):
- 17 Pro, `20261031_151837` (landscape, 4:21, 2 moments): the preview is 326 pt and filled (was a 280 pt box, 226 pt
  picture). Accept → "Added", the row faded out, the next moment played, the Undo bar and "Show 1 Reviewed" appeared.
- Full screen from the button: sideways, the whole picture, Accept moved on; with nothing left the picture dims with
  "All reviewed" and Back to List. Turning the simulator sideways from the list opened full screen with the arrows;
  next arrow, Dismiss (Undo bar at the top), the shrink button back to the list upright.
- Reopening with both accepted: header "2 added", "All reviewed" in the list and the preview; Show 2 Reviewed → Undo
  both → back to "2 to review".
- SE, `20261031_144105` (tagged portrait, 6:11, 3 moments): the preview fits the whole portrait picture (267 pt box);
  full screen stays upright. The picture itself is sideways, as it is on main: the file was filmed with the phone turned.
- Largest text (SE): the preview is 30% of the height; Dismiss and Accept stack full width.

## Player tags — 2026-11-12, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE" (iPhone SE 3rd gen), iOS 27

Unit tests (`PlayerTagTests`, 6):
- A store saved by the app before player tags (games with two parts, marks, clips, Find Moments suggestions) opens with
  every clip untagged and nothing else changed; a tag on a Part 2 clip survives reopening.
- Tag several clips across parts, retag (one tag per clip), untag. Names are trimmed and numbers keep digits only;
  an empty name is refused; each new player gets the next unused color.
- Filter: All, My Player, Untagged, a specific player and an unknown player give the right clips in order; a remembered
  filter whose player is gone, or My Player with none chosen, falls back to All.
- Deleting a player untags their clips and clears My Player; clips, marks and clip files are untouched (checked from a
  fresh context and on disk). Deleting a clip and then a whole game leaves the player and its other clips.
- The filter and My Player are stored and read back after a flush (as on a relaunch), for every filter. The tests use
  the app's own settings and put the two keys back afterwards, so they leave no settings file behind.

In the app (data backed up first, restored afterwards):
- **Clip screen size, main build vs this branch, same clips:** video box 563 pt (17 Pro, multi-part clip, longest info
  line) and 431 pt (SE) in both, measured from screenshots; also 431 pt on the SE tagged with a 20-character name. At the
  largest text size both builds are at the 180 pt minimum. A first version made the line 1 pt taller (the person icon);
  the chip is now drawn over a zero-height placeholder.
- Existing data migrated in place (5 games on the 17 Pro, 2 on the SE, counts unchanged).
- Tag from the chip with Add Player inline; filter chips appear once a player exists; Untagged shows "1 of 2 Clips";
  the filter survived a relaunch; Select mode → Tag Player tagged a clip and left selection mode; Settings renamed a
  player and changed its color, set My Player (the chip row then reads All / My Player / Untagged / Ava); an empty filter
  shows "No clips in this game are tagged with Ava." and Show All Clips.
- Deleting both players: clips kept and untagged, the 12 files in Documents/Clips and Games unchanged (names and sizes), the
  remembered My Player filter fell back to All.
- Largest text (SE): the tag moves to its own row on the Clip screen; a row's tag narrows to "#23", then the color dot.

## Find Moments — 2026-11-12, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE" (iPhone SE 3rd gen), iOS 27

Unit tests (`FindMomentsTests`, 15). Peak picking on synthetic per-second signals:
- A steady crowd, digital silence and an empty signal suggest nothing.
- Each cheer is found at its peak.
- Two cheers 12 s apart give one suggestion (the stronger); 25 s apart give two.
- A mark within 13 s hides a cheer, exactly at the 13 s edge.
- Each video is judged against its own floor: a gym with ten times the crowd level still finds a same-sized cheer; a
  crowd that gets louder halfway gives at most one suggestion at the step and still finds a cheer on top; a tiny wobble
  in a quiet video is not a moment.
- Loudness alone finds moments when the classifier hears nothing, and breaks ties between equal cheers.
- The list is capped at 20 per hour, strongest kept, in time order; 2 for a 5-minute video, 1 for a 1-minute one.
- Each suggestion is labelled with what was loudest.

Storage and behavior:
- A store from before this change opens with the game, part, mark and clip unchanged and no suggestions. Suggestions
  survive a reopen, and deleting the game deletes them.
- Accept makes an ordinary pending mark in that part (the clip pipeline picks it up; no clip is made). Accepting twice,
  or accepting a dismissed or video-less moment, does nothing. Undo removes the accepted mark, but not once its clip
  exists. Saving a second time keeps accepted and dismissed moments and adds nothing near them.
- Deleting a part's video removes its suggestions and saved scan.

Real scans of a generated 400 s soundtrack (quiet murmur, loud bursts at 40 s and 95 s):
- The listener reads it whole; stopped part way it returns only whole seconds; resumed from 70 s it matches the whole
  read.
- `MomentFinder` finds the two bursts, saves them, and removes its saved scan. A second scan can't start while one runs.
- Background time running out pauses the scan, hands the time back at once and saves what was heard; starting again
  finishes it.
- A video with no sound says so.

Real footage (`FindMomentsCorpusTests`, the classifier's 303 labels, all 8 used ones present):

| Video | Length | Time | Per min | Suggested (time, sound, score) |
|---|---|---|---|---|
| Nov 1 `20261031_132814` | 16.2 min | 5.2 s | 0.32 s | 0:21 applause, 3:28 crowd, 4:10 shouting, 5:22 shouting, 7:04 crowd, 14:46 crowd |
| Nov 1 `20261031_144105` | 6.2 min | 1.7 s | 0.28 s | 1:57 crowd, 3:25 crowd, 4:58 crowd |
| Nov 1 `20261031_144828` | 11.2 min | 3.1 s | 0.27 s | 0:55 shouting, 4:55 crowd, 7:19 applause, 9:16 applause |
| Nov 1 `20261031_150358` | 13.5 min | 3.8 s | 0.28 s | 8:06 crowd, 9:18 crowd, 11:04 crowd, 11:27 shouting, 12:13 crowd |
| Nov 1 `20261031_151837` | 4.4 min | 1.2 s | 0.29 s | 1:14 crowd, 2:10 crowd |
| **Nov 1 total** | 51.5 min | 15.1 s | 0.29 s | 20 |
| Oct 4, 18 short clips | 27.0 min | 8.5 s | 0.31 s | 16 (e.g. DJI 103320: 2:15; DJI 103627: 1:40; phone 104520: 0:22) |
| Sep 10 screen recording | — | — | — | no audio track: "This video has no sound" |

Reference taps (Oct 4 test clips, located in their sources by sound): DJI 103320 0:23 and 1:14, DJI 103627 0:14 and
1:28, phone 104520 0:14. One suggestion lands near one (0:22 vs 0:14, 8 s late). See
[0029](../decisions/0029-find-moments.md#results-on-the-corpus).

In the app ("Courtside Tests SE"): imported `20261031_144105` (6:11, the portrait-tagged recording, so it plays sideways
as everywhere else).
- Find Moments showed "Listening for the crowd" with a progress bar ("4:47 of 6:11"), then 3 suggestions (1:57, 3:25,
  4:58, "Crowd noise"), the first selected and looping its 10 s before / 3 s after window.
- Accept on 1:57: "Added" with Undo, "2 to review · 1 added", and the next one selected and playing. Dismiss on 3:25,
  then Undo: back to pending.
- Done opened "Making clip 1 of 1" and the clip was made from the accepted mark: 1:47–2:00 (107–120 s), tap at 117 s, the default window; the other two stayed pending and no saved scan was left.
- Fixed in the process: the preview's black background ran up under the navigation bar and hid the title.

## Aim points — 2026-11-11, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE" (iPhone SE 3rd gen), iOS 27

Unit and export tests (`AimKeyframesTests`, 16): one point gives exactly the static framing and the same `ExportPlan` as a
single aim (points that never move too; Original and portrait clips ignore points); smoothstep easing hits each point on
time, halfway at half time, slow at both ends, no overshoot; holds before the first and after the last point; sampled pan
speed never exceeds 1 window width per second, close points fall short by exactly the cap, distant ones arrive exactly;
aims clamped inside the video at the export zoom, the 1.5× zoom cap unchanged; cache key includes the points; game time ↔
file time through a slow-mo segment, both ways; trim re-mapping (inside points keep their moments, nearest outside point
moves to each edge, no duplicates) and through `ClipExtractor.trim` on a stored clip; a store from before this change
opens with no points and the clip unchanged, points survive a relaunch, and deleting the clip removes them; unreadable
data means no points; the editor's session (one centered point to start, dragging it aims the whole clip, Add Point,
drafts dropped on scrub, the window between points equals the export math, 5-point limit, jump to and delete a point,
moving a mark stays between neighbors, saved in game seconds, one centered point stores nothing, slow-mo timeline);
a real 3-point export of a banded 1920×1080 video: 6 s, 1080×1920, glides left → right → middle, and each sampled frame
shows the bands the shared math predicts; a labelled export of a slow-mo render with moving aim keeps its length.
`VerticalZoomTests` (17) still pass.

Export cost (`AimKeyframesTimingTests`, real footage, 13 s clip at the 1080p default, Vertical 60 %): static and 3 points
take the same time, within ±1.6 s (4K source 81.2 / 80.9 s labelled, 75.4 / 76.2 s unlabelled; DJI 1080p 70.0 / 68.4 s
and 69.4 / 68.7 s). See [0028](../decisions/0028-aim-keyframes.md#export-cost).

In the app ("Courtside Tests SE", the 1280×720 synthetic 60 fps clip): Save to Photos → Vertical shows the clip playing
under the window with a scrub bar, one diamond at the start, "Zoom limited by video quality" at 36 %, everything on
screen at default text. Add Point at 0:06, dragged the window right (yellow while on the point); scrubbed to 0:01 and
pressed Play: the window glided right across the clip. Relaunched the app: both points were still there and the sheet
opened on the first. Largest accessibility text: video held at its minimum, play/time/point controls stacked, page
scrolls to Save Vertical; text size set back to default. Tapped the second diamond (jumped to 0:06), Delete Point: back
to one centered point, and the store shows no aim data for either clip. Not saved to Photos in the app here (the export
path is covered by the real export tests above).

## Bigger video — 2026-11-05, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE" (iPhone SE 3rd gen), iOS 27

"Courtside Tests SE" is a second test-only Simulator made for this check (small screen). Clips used: a landscape 4K clip
("vs Lakers", Part 1) and clips cut from the synthetic `game-30fps-portrait.mov` and `game-60fps-landscape.mov`
(imported from that Simulator's Photos). Video box measured from screenshots, as a share of the height between the
navigation bar and the bottom safe area, default text size:

| Screen | iPhone 17 Pro | iPhone SE |
|---|---|---|
| Clip | 562 / 724 pt = 78 % (portrait and landscape) | 430 / 593 pt = 72 % |
| Trim | 553 / 708 pt = 78 % | 422 / 577 pt = 73 % |

No scrolling at default text on either phone; every control on screen. Clip: info line directly under the video; Trim and
Slow Mo side by side; Save to Photos with Share and Delete tiles in one row (on both phones). Trim: filmstrip and handles
unchanged, start handle dragged (13.0 → 17.0 s, Save and Reset enabled), Reset put back 10.0 s / 3.0 s, Cancel saved
nothing; Reset on the time row on both phones. Largest accessibility text size (SE): video held at its minimum, buttons
stacked one per row with full labels, page scrolls; Trim's time row and Reset stack below the filmstrip and scroll. The
SE was set back to the default text size afterwards.

Not seen: a clip with a slow-mo version (picker shown) and the "Save Slow Mo to Photos" label in the new row; the
landscape phone orientation.

Orientation check (metadata only, no change): the sideways court in the founder's clips comes from the recording, not the
app. Three Samsung files (20261007_165457, 20261007_165634, 20261031_144105) are 3840×2160 with a 90° rotation flag, so
every player shows them as 2160×3840 portrait; 20261031_144105 is a landscape shot of the court flagged as portrait, so it
plays sideways in Photos and QuickTime too. The app applies each video's rotation flag as recorded and its clips keep the
source's flag. The DJI files (1080×1920 with a −90° flag) correctly show as 1920×1080 landscape.


## Find Moments: Scan Again — 2026-11-24, "Courtside Tests" (iPhone 17 Pro), iOS 27
The founder's Northwood vs Edison game (68.9 min, imported; shown as "vs Finale"). Its data came from the 'iPhone 17'
Simulator, read only: a copy of the database and an APFS clone of the one video, put into 'Courtside Tests' for the
run, then removed, and 'Courtside Tests'' own data put back. Nothing on 'iPhone 17' was changed; no media in the repo.
- **Before:** 23 suggestions from the first scan, all reviewed: 16 accepted (16 marks, 16 clips), 7 dismissed
  (10:23, 11:32, 24:10, 25:04, 25:59, 29:47, 35:01), none waiting. The screen showed "All reviewed".
- **"⋯" → Scan Again** shows the confirmation. **Cancel** left the screen and list as they were.
- **Scan Again** listened from 0:00 ("3:06 of 1:08:51" a few seconds in); the "⋯" menu was hidden while listening.
  It had finished when checked 5 minutes later (the exact time isn't logged; listening to this video took 51 s in
  the test harness); the first new suggestion was selected and playing, header "23 to review · 16 added".
- **After:** 23 waiting (the per-hour limit), **3 in the last 6 minutes** (63:25, 64:18, 66:51; the first scan had 0).
  All 16 accepted and their 16 marks unchanged; **all 7 dismissed still dismissed, none suggested again** (no waiting
  suggestion within 20 s of one); none within 13 s of a mark; no two suggestions under 20 s apart; no saved scan left.


## Display name SnagPlay — 2026-12-08, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE", iOS 27
Decision 0036. The SnagPlay build was installed over the existing pre-rename ("Courtside") install on each Simulator,
without deleting it.
- **Data survives:** games, parts, marks and clips counted from a read-only copy of the store before and after, plus
  the files in the app's folders. Pro: 5 games, 6 parts, 3 marks, 3 clips (7 game files, 6 clip files) before and
  after. SE: 2 games, 2 parts, 2 marks, 2 clips (2 / 2 files) before and after. The games list showed every game.
- **Home-screen name:** "SnagPlay" under the icon (SE home screen) and as Spotlight's Top Hit (Pro).
- **Permission prompt** (permissions reset first): Save to Photos → "Allow "SnagPlay" to add photos and videos to your
  photo library?" with "SnagPlay saves the clips you choose…", on both phones. The camera and microphone prompts
  can't appear in the Simulator (no camera; the app shows "This device has no camera"); their text is checked by
  `AppInfoTests`.
- **Error notice:** Don't Allow → "SnagPlay can't save to Photos" / "Photos access is turned off for SnagPlay…" +
  Open Settings, on both phones. Open Settings showed the system "◀ SnagPlay" back link; the Simulator's Settings app
  has no per-app page, so "Settings → SnagPlay" is a device check.
- **In-app Settings** never named the app and still doesn't. No "Courtside" seen on any screen visited.

## Organizer branding — 2026-12-08, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE" (iPhone SE 3rd gen), iOS 27
Decision 0037. Installed over the existing data on each Simulator. Exported videos were read back from the Simulator's
Photos library with AVFoundation; frames were inspected locally and not kept.
- **Settings → Exports:** "SnagPlay mark on exports" (on), "Export quality", Organizers, and the footer, on both phones.
- **Organizer (Pro):** added "Hoops League" with a tagline, website, orange card color and a logo from Photos. The editor
  preview showed the logo on the color. The store row had the relative logo filename and color `F06B21`; the file was
  in Documents/Organizers.
- **Organizer at the largest text size (SE, AX5):** a long name ("Northwest Regional Invitational Tournament"), no logo.
  The list, the editor and the Save to Photos "End card" row (stacked) wrap; the menu shows the full name.
- **End card remembered:** reopening Save to Photos kept the last choice on both phones.
- **Vertical + organizer card (Pro, 4K 5 s source):** 6.60 s video (5.0 + 1.5 s card, plus frame rounding), audio 5.01 s
  (card silent), 1080×1920. The card showed logo, name, tagline, website and "Made with SnagPlay"; the mark sat lower
  left above the label. Render about 2–2.5 min in the Simulator.
- **Original + organizer card (Pro):** 6.60 s, audio 5.01 s, 1920×1080 (Export quality 1080p). Wide card centered;
  the mark lower right during the play, not on the card.
- **Original + SnagPlay card (SE, portrait 13 s source):** 14.52 s, audio 12.97 s, 720×1280. Dark SnagPlay card; mark in
  the tall position.
- **Progress title at AX5 (SE):** "Making video with mark…" wraps instead of truncating (fixed during this check).
- **Delete:** swipe-delete (Pro) and the editor's Delete Organizer (SE) both asked first ("Its logo is removed from the
  app…"); afterwards no organizer rows and an empty Organizers folder on both. A remembered choice pointing to a deleted
  organizer falls back to None.
- **Data untouched:** Pro 5 games, 6 parts, 3 marks, 3 clips; SE 2 / 2 / 2 / 2, before and after.
- **Not checked here:** posting to Instagram/TikTok, a logo from Files, phone export times; see device-acceptance.md.
- Known limit seen: at AX5 the "Export quality" value truncates ("108…aster)"), the same Picker style as Clip quality.

## Highlight reel — 2026-12-08, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE" (iPhone SE 3rd gen), iOS 27
Decision 0038. Installed over the existing data on each Simulator; 7 more plays were marked in one game on each to have
8+ clips. Saved reels were read back from the Simulator's Photos library with AVFoundation; frames were inspected in a
temporary folder and not kept.
- **8-clip reel, one game (SE, landscape 1280×720 60 fps test video):** Make Reel → Select All → editor. Opening title
  defaulted to the game title; label switch off; length 1:45 (8 × 13 s + 1.5 s title) with the "Longer than 60 seconds"
  warning. 9:16, Save to Photos: "Finding the action… clip 1 of 8" (no saved scans; about 22 s for all 8), then the
  render. Result 105.5 s, 1080×1920, with audio. Title card first; each clip at Medium framing over its blurred copy,
  following the moving dot; mark on clips, not on the card; clips in game order.
  **Render time** about 4 min 18 s for 1:45 of 9:16. **Peak memory** (app RSS sampled each second) 588 MB, settling
  around 270–380 MB.
- **2-game recap (Pro):** Make Recap → 3 clips from "vs Portr" (portrait, imported) and both clips of "vs Lakers"
  (imported, 4K, two parts) added later through "Add or Remove Clips": kept clips stayed in place, new ones followed in
  game order. Rows show the game, and "Part 1 · 0:00" for a multi-part game. Touch-and-hold dragged Lakers Part 1 to the
  top. Title "Highlights"; label switch on; End card SnagPlay; 16:9. Result 52.2 s (1.5 + 3 × 13 + 2 × 5.09 + 1.5),
  1920×1080 (Export quality 1080p caps the 4K source), with audio. Portrait clips fitted over a blurred fill; "vs Lakers"
  and "vs Portr" labels on their clips; SnagPlay card last. **Render time** about 2 min 5 s; **peak memory** 727 MB at
  the start of the render, then 450–640 MB.
- **Temporary files:** tmp/Exports and tmp/ReelMusic empty on both after saving.
- **Layout fixes made during this check:** "Make Recap" shows as text (the toolbar was showing only its icon); the Save
  and Share buttons no longer squeeze Share to an icon on the SE and stack and wrap at large text, capped at AX2; the
  remove buttons line up; multi-part clips show their part.
- **Largest text (Pro, AX5):** Make Recap fits; picker and editor rows put the details under the thumbnail at full
  width; Save / Share stacked. The Sound and End card pickers put their label above the value (the system's menu-picker
  layout, as elsewhere in the app).
- **Not checked here:** adding music through the Files picker (covered by `ReelTests`, which copies a track in, checks
  the trim and fade and that it's removed); phone render times; posting to Instagram/TikTok/YouTube; the Mac. See
  device-acceptance.md.
- Pre-existing, not changed: at AX5 the games list rows truncate the title and wrap the "Recorded" badge.

## Find Moments per 10-minute slice — 2026-12-09, "Courtside Tests" (iPhone 17 Pro) and "Courtside Tests SE", iOS 27
Decision 0039. A generated 70-minute video (640×360 solid color, no people): pink-noise crowd with a loud 4 s burst
every 45 s for the first hour and quieter bursts every 70 s in the last 10 minutes. It was made with ffmpeg in a scratch
folder, added to each Simulator's Photos and imported through Add Game → Import from Photos. Not in the repo.
- **Before vs after on the same numbers** (`FindMomentsTailDiagnostics` on the file; its selection equals
  `MomentPicker.pick`): the old whole-video limit chose 24, **0 of them in the last 6 minutes**. Slices:
  28 (4 per slice), **4 after 60:00**: 60:42, 64:12, 66:32, 67:42. Listening took 23 s.
- **Pro, Find Moments:** "28 to review"; the end of the list shows 1:04:12, 1:06:32, 1:07:42. The saved suggestions
  (read from a copy of the store) were exactly the harness's 28.
- **SE, Find Moments:** the same 28, the same times. "Review 28 Moments" on the game page.
- **Pro, Scan Again with decisions in the last slice:** accepted 1:07:42 (a mark), dismissed 1:00:42, then "⋯" →
  Scan Again → confirm. After: the accepted one and its mark unchanged, the dismissed one still dismissed and nothing
  within 20 s of it, and the last slice again has 4 waiting (1:04:12, 1:05:22, 1:06:32, 1:08:52): decided moments
  didn't use up its places. 28 waiting in all, header "28 to review · 1 added". Done → "1 clip ready", clip
  1:07:32–1:07:45.
- **Cleanup:** the test game deleted in the app on both (Keep at the full-video prompt, then delete the game). Back to
  5 games on the Pro and 2 on the SE, no suggestions, no saved scans, no new files in the app container. The generated
  video is still in each Simulator's Photos library.
- **Not checked here:** the Edison game (a Scan Again on the phone; device-acceptance.md), real crowd sound, phone
  listening time.

## Mac Catalyst foundation — 2026-12-09, "Courtside Tests" (iPhone 17 Pro, iOS 27) and this Mac (macOS 26.6, Apple silicon)
- **Full suite, both destinations, clean builds, zero warnings:** iOS 387 tests (9 skipped), Mac Catalyst 387 tests
  (9 skipped), plus the Mac-only window test. Two rotation tests first failed on the Mac: the Mac's HEVC encoder writes
  a portrait clip's rotation into the pixels. A standalone check rendered a frame of source and clip: both 180×320 with
  the marker on top, so upright. The tests now accept either form.
- **iPhone unchanged:** the built app's Info.plist is identical to main's; device family 1, Automatic signing,
  `com.awave.courtside`, no sandbox entitlement. In the Simulator, Add Game still offers Record Game, Import from
  Files and Import from Photos.
- **Mac launch** (the app built by the test command, run with `open`):
  - A generated 150 s test pattern with a tone, placed in the Mac library's Games folder, came up as a recovered game
    (orphan recovery works on the Mac).
  - The window opened at 1226×786 on screen on two launches in a row.
  - The window test asks the real window for 300×300: it stops at the minimum, 693×501 on screen (900×650 UIKit
    points ×0.77), then grows again when asked. A first version waited a fixed second and assumed UIKit units; it
    failed once in the full run, and the rewrite (waits until the window stops changing, accepts either unit)
    passed 3 runs in a row and the final full run.
- **Not seen:** no screenshots, and nothing seen on screen. Screen capture and computer use were refused (the Claude app
  has no Screen Recording or Accessibility permission here). Upright screens, hidden Record buttons on the Mac, a game
  page and the clip player are for the founder's Mac checklist (device-acceptance.md).
- **Founder's library:** the first Mac test runs (before the Mac bundle ID) ran in the container of the founder's
  "Designed for iPhone" runs. Checked from a copy of its store: 1 game, 11 parts, every video present with the size the
  store records, no clips or marks, store not written since 11:04. After the Mac ID change, the time and size of all 14
  of its files were the same before and after the Mac test run and launches.
- **Cleanup:** the Mac build's own container (made by these runs: test leftovers and the test pattern game) emptied.
  The generated video and the scratch copy of the founder's store were deleted. "Courtside Tests" has the branch
  build installed, with its 5 games unchanged.


## Mac window, step 2 — 2026-12-14, "Courtside Tests" (iPhone 17 Pro, iOS 27) and this Mac (Xcode 27, Apple silicon)
- **Full suite, both destinations, clean builds, zero warnings:** iOS 398 tests (9 skipped), Mac Catalyst 399 tests
  (9 skipped; the extra one is the Mac-only window test). New: `MacWindowModelTests` (11), which covers:
  - the split window is Mac-only;
  - Mac tests never see the real library (every folder under the test root, the app's store in memory with no games);
  - dropped videos become new games through the import copy, with the originals left in place;
  - a drop on a game adds its next parts in order;
  - Cancel stops a batch and leaves no partial file;
  - sidebar search;
  - M and the Mark button make the phone's Mark (same guard, same Undo);
  - the step shortcuts move the playhead;
  - the shortcut keys match the spec;
  - shortcuts are off while a text field or text view is edited;
  - the shared monitor sees a real text field.
- **Build setting:** Xcode 27 warns that `DERIVE_MACCATALYST_PRODUCT_BUNDLE_IDENTIFIER` is unsupported. It was replaced
  by a Mac-SDK `PRODUCT_BUNDLE_IDENTIFIER` with the same IDs: the built Mac app is still `maccatalyst.com.awave.courtside`
  and sandboxed, and the iPhone app is still `com.awave.courtside` with device family 1.
- **Founder's Mac library:**
  - the founder's Mac app was running throughout;
  - all 10 game videos had the same names, sizes and times before and after the Mac test run (checked against a
    snapshot), and the founder's app was still running afterwards;
  - the test library (`tmp/UnitTestLibrary`) held no files after the run and was removed.
- **iPhone unchanged:** in "Courtside Tests" the games list opens as before (Make Recap, Settings, rows, Add Game).
- **Not seen:** the Mac window itself. No screenshots were possible (the Claude app has no Screen Recording or
  Accessibility permission). The branch build was also not launched by hand: it would have opened the founder's real
  library next to his running app. Layout, drag and drop from Finder, menus, key focus and the shortcuts are all on the
  founder's checklist in device-acceptance.md ("The Mac window, step 2").

## Mac step 3: export to a folder — 2026-12-14, "Courtside Tests" (iPhone 17 Pro, iOS 27) and this Mac (Xcode 27, Apple silicon)
- **Full suite, both destinations, clean builds, zero warnings:** iOS 409 tests (9 skipped), Mac Catalyst 410 tests
  (9 skipped). The first Mac run, made while the iOS suite ran at the same time, had one failure in `ClipResumeTests`
  (a `.partial` clip file still there after the background-expiry test). That class passed alone, and a second clean
  full Mac run with nothing else running passed. New: `ExportFolderTests` (11). Each uses a temporary folder and
  settings of its own, never ~/Movies or the real library. They cover:
  - names cleaned for Finder, and readable clip, game-folder and reel names;
  - an existing file is never replaced ("Clip 2.mov") and no hidden partial file is left;
  - the bookmark round trip; unreadable, moved and deleted folders (asks again, never ready at the old place);
  - an export (a real render with the mark) lands in the game's folder and its tmp/Exports file is removed;
  - Cancel removes everything the export copied in, including the new game folder;
  - not enough space refuses before anything is made;
  - no folder means no export until one is chosen;
  - a reel exports into its game's folder (not Photos or Share);
  - reels open on 16:9 and remember the last format;
  - the iPhone's Save to Photos and Share still go to Photos and the share sheet.
- **Seen on the Mac** (the founder agreed to quit his app; the branch build was run on his library, looked at, and
  stopped; nothing exported, imported or deleted):
  - the game header stays at the top while the page scrolls, with its stats line and Edit beside Find Moments, Make
    Reel and Add Video…;
  - the faint "Games" window title is gone;
  - the Moments panel is a white card with an edge and full-strength text;
  - Export All… opens the export sheet, which asks for a folder first and keeps Export disabled until then;
  - the folder picker opens in Movies > SnagPlay. This made the empty ~/Movies/SnagPlay folder; no folder was chosen.
  - Not seen: the Settings row (the sheet couldn't be scrolled from the background), an actual export, Show in Finder,
    and the reel screen. These are on the "Mac step 3" checklist.
- **Founder's Mac library:** all 10 game videos had the same names, sizes and times after every run. The tests' own
  settings files were removed from the container, and no export folder or reel format was saved in the app's settings.

## Mac step 4: Vertical in folder exports — 2026-12-15, "Courtside Tests" (iPhone 17 Pro, iOS 27) and this Mac (Xcode 27, Apple M5)
- **Full suite, both destinations, clean builds, zero warnings:**
  - iOS: 423 tests (10 skipped), run on its own;
  - Mac Catalyst: 424 tests (10 skipped), run on its own.
  - The new `VerticalFolderTimingTests` is skipped unless asked for.
- **New: `ExportFolderVerticalTests` (13).** Each uses a temporary folder and settings of its own, never ~/Movies or the
  real library. They cover:
  - the format starts on Original and is remembered;
  - a Vertical file (a real render) lands as "… - Vertical.mov" at 1080×1920, and its tmp/Exports file is removed;
  - Both writes two files, and its space check counts both: it refuses where Original fits;
  - a stored aim is used at Medium, and the plan carries those points; stored points are read onto the file's timeline;
  - a clip without aim follows the action, says "Finding the action" (clip 1 of 1) and saves its scan, which is used
    next time without a new scan;
  - a failed scan centers that clip and reports it; a portrait clip is fitted;
  - Cancel during a Vertical removes the Original already copied in; Cancel during the scan makes nothing;
  - the cache key separates Original and Vertical, and a cached Original is never used for a Vertical;
  - long names keep " - Vertical";
  - the phone's Vertical plan for a clip with stored points equals the plan built by the old code, and the Mac makes the
    same plan;
  - a 9:16 reel's framing equals the old code's.
  - The existing reel, auto-follow and phone export tests also pass unchanged.
- **4K timing** (`VerticalFolderTimingTests`, `TEST_RUNNER_COURTSIDE_VERTICAL_TIMING=1`, Mac, Export quality Full,
  mark on):
  - Setup: three synthetic 13 s 3840×2160 30 fps HEVC clips (a banded court with one bright block crossing it), exported
    as Vertical.
  - First export: 14.8 s in all, of which the three motion scans took about 9.9 s and the renders 1.7 s, 1.6 s and 1.6 s.
  - Again, with the scans saved: 5.0 s, renders only.
  - Every file was 1080×1920.
  - Synthetic frames encode faster than real court footage, so expect the renders to take longer on real 4K clips; the
    scan time is closer to real.
  - The founder's real Mac clips are 1080p, so no real 4K clip was timed.
- **Not seen on screen:** the founder's Mac app was running (his own build), so it wasn't quit to look at the new sheet.
  The Format picker, the "Finding the action…" progress, the file-count text and the centered notice are on the
  "Mac step 4" checklist in device-acceptance.md.
- **Founder's Mac library:** all 10 game videos had the same names, sizes and times before and after the Mac run.
  ~/Movies/SnagPlay is still empty. The tests' settings files were removed from the container.

## Mac step 5: Vertical zoom on wide-court footage — 2026-12-15, "Courtside Tests" (iPhone 17 Pro, iOS 27) and this Mac (Xcode 27, Apple M5)
- **Full suite, both destinations, clean builds, zero warnings, each run on its own:**
  - iOS: 428 tests (10 skipped), 0 failures. xcodebuild then hung while collecting Simulator diagnostics and never
    printed its final line; it was stopped after 10 minutes. The test log shows every suite passed and no crash.
  - Mac Catalyst: 429 tests (10 skipped), 0 failures, on the second clean run. The first clean run had one failure,
    the known `ClipResumeTests` timing flake: a `.partial.mov` was still there at the check, in code this change
    doesn't touch.
- **New in `ExportFolderVerticalTests` (5):**
  - the zoom starts Wide and is remembered;
  - the zoom matters only when a Vertical is made;
  - the chosen zoom reaches a stored-aim plan at Wide, Medium and Tight, with the points kept;
  - a following plan is made at Wide with AutoAim's keys at that zoom;
  - a 720p clip asked for Tight uses the closest wider zoom.
  - Step 4's tests pass unchanged, with the session helper now passing Medium explicitly. The phone's Vertical and the
    9:16 reel checks pass unchanged.
- **Evaluation:** the numbers are in decision 0043 and the spike. The harness ran on 'Courtside Tests' against
  read-only scratch copies, and every copy, frame and output was deleted afterwards.
- **Seen on the Mac** (my build, launched from the scratch build folder; the founder's own app wasn't running):
  - File > Export Clips… on "vs Huntington Beach High" shows Zoom (Wide / Medium / Tight, Wide picked) under Format
    when Format is Both;
  - picking Original hides the Zoom row;
  - Format was set back to Both, the founder's saved choice, the sheet was closed without exporting, and the build
    was quit.
- **Founder's Mac library:** all 10 game videos unchanged before and after; ~/Movies/SnagPlay still empty; the tests'
  settings files and tmp/UnitTestLibrary removed from the container.

## Mac Slow Mo window — 2026-12-16, "Courtside Tests" (iPhone 17 Pro, iOS 27) and this Mac (Xcode 27, Apple M5)
- **Full suite, both destinations, clean builds, zero warnings, each run on its own:** iOS 432 tests (10 skipped),
  Mac Catalyst 433 tests (10 skipped), 0 failures.
- **New: `SlowMoLayoutTests` (4):**
  - the phone sizes the sheet itself;
  - the Mac opens at 780 × 900 in a big window;
  - the Mac sheet never outgrows a short or narrow window;
  - the poster cap is 420 on the Mac and 340 on the phone, and a 16:9 poster reaches 420 at the Mac width.
- **Measured in the running Mac app** (my build; the founder's app was quit first), on a 13 s Northwood clip in a
  1361 × 874 pt window:
  - The old size cut off the summary line and hid Preview, Save and the footnote.
  - At 640 × 760 the footnote was still below the fold; at 640 × 820 everything showed, but a 16:9 poster only
    reached 342 pt.
  - At 780 × 900 the poster is 747 × 420, and everything down to the footnote shows with about 30 pt to spare. A
    background scroll didn't move it.
- **Short window:**
  - With the window at about 1000 × 600, a fixed minimum made the sheet taller than the window (Cancel and Save cut
    off), so the minimum is now held 80 pt inside the window.
  - Re-checked: the sheet stays inside the window.
  - Scrolling inside it couldn't be tested from the background; it's on the founder's checklist.
- **No portrait clip** in the Mac library (79 clips at 1920×1080, one at 1024×576), so none was opened. At 780 wide
  a landscape poster already reaches the 420 cap, so a portrait poster is no taller.
- **Other sheets from the clip screen, at their Mac size, not changed:** Trim fits with no scrolling but is cramped;
  Export to Folder fits with room. Tag player is a menu, which couldn't be opened from the background.
- **Founder's Mac library:** the 30 game videos unchanged; the tests' settings files and tmp/UnitTestLibrary removed.


## Game results and part source deletion — 2026-12-17

Implemented on `codex/game-scores-part-footage`, based on `eb58338`. Founder subsequently authorized
a local commit on the current `codex/simulator-workflow-setup` branch with the following limitations retained.
Decision [0044](../decisions/0044-game-results-and-part-deletion.md). All builds used separate derived-data
folders and an empty command-line development-team override; the local project signing additions were not edited.
Tests ran sequentially. The founder's Mac app was confirmed closed before Mac tests.

| Automated run | Passed | Failed | Skipped | Result |
|---|---:|---:|---:|---|
| Full iOS suite, Courtside Tests | 431 | 0 | 10 | All 441 tests completed; Xcode hung collecting results afterward and was interrupted/terminated |
| Final iOS GameScoreAndPartDeletionTests, Courtside Tests | 10 | 0 | 0 | TEST SUCCEEDED, exit 0 |
| Full Mac Catalyst suite | 433 | 0 | 10 | All 443 tests completed; TEST SUCCEEDED, exit 0 |

The final iOS regression run follows the addition of a guard against deletion while a scan on a previously
selected Mac part winds down. The Mac full suite includes the final implementation. Earlier, the initial nine
regressions passed; the tenth test's first build failed because it referred to a helper private to another file.
That test-only reference was corrected before the successful final runs. Counts above are per-run, not additive.

Warnings and diagnostics:
- Two Xcode build-tool warnings per build: App Intents metadata extraction skipped because there is no
  AppIntents.framework dependency. No Swift compiler warnings were emitted.
- Full iOS run: eight runtime Thread Performance Checker priority-inversion warnings in AutoFollowTests,
  BrandingExportTests, ClipExportSessionTests, ClipResumeTests, ClipShareSessionTests, MultiPartGameTests,
  ReelTests and VerticalExportTests. The focused final iOS and full Mac runs had no such warning lines.
- Mac emitted system service/accessibility diagnostics for autoShortcut and ScreenTimeUI, without test failures.
- The repository's zero-warning shipping criterion is not met. The founder authorized a local commit
  after these warnings and pending acceptance checks were reported. No push, release or PR is authorized.

New tests cover complete/partial/zero scores, win/loss/tie, invalid score input, draft isolation for Skip,
saving both scores, preservation of marks/clip files/slow-mo/thumbnails/other sources/Keep settings,
first/last/missing/repeated source deletion, file-removal failure, scan-cache/suggestion removal, stable part
numbering, and Mac player selection and scan-in-progress protection. Only generated fixture files are deleted.

Evidence retained locally (temporary artifacts, not committed):
- `/tmp/snagplay-ios.log` — completed full iOS test output and the post-test runner interruption.
- `/tmp/snagplay-focused.log`, `/tmp/snagplay-focused-1797518674.xcresult` — final 10-test run.
- `/tmp/snagplay-mac.log`, `/tmp/snagplay-mac-1797518704.xcresult` — final Mac full run.

Manual verification: **not completed**. Simulator was unavailable through the computer-control app interface;
a subsequent attempt through Finder stalled and failed. No manual Mac or physical-phone check is claimed.

Pending acceptance:
- [ ] On iPhone, stop and Record Part N without a score prompt; Done asks Save / Skip, including after Make Clips.
- [ ] Confirm automatic interruption saves footage without automatically opening the score prompt.
- [ ] Save scores, reopen the game, check W/L/T; Skip preserves earlier scores. Check zero, partial and invalid input.
- [ ] On both platforms, Cancel part deletion leaves footage unchanged. Confirm deletion keeps marks/clips and
      other parts; retained clips play/export, and source-dependent operations are unavailable.
- [ ] Delete first, middle and last available sources from a disposable multipart test game; numbering remains stable.
- [ ] On Mac, deleting the selected source switches to available footage or No video; running scans block deletion.
- [ ] Check small iPhone landscape score-entry layout, keyboard, large text and VoiceOver labels.


## Player lower-thirds — 2026-12-17

Implemented on `codex/player-lower-thirds` from merged main `244e3e0`, per
[0045](../decisions/0045-player-lower-thirds.md). No commit or push authorized.
Separate scratch DerivedData directories and command-line signing overrides preserved the local
project signing additions. Mac app confirmed closed before the Mac suite; generated media and
in-memory model/test-library isolation used. No founder videos were deleted or altered.

| Automated run | Passed | Failed | Skipped | Command result |
|---|---:|---:|---:|---|
| Initial iOS focused, Courtside Tests | 10 | 1 | 0 | Tests finished; runner stalled afterward and was terminated |
| Second iOS focused, Courtside Tests | 11 | 1 | 0 | Exit 65 |
| Clean full iOS suite, Courtside Tests | 444 | 0 | 10 | TEST SUCCEEDED, exit 0 |
| Clean full Mac Catalyst suite | 444 | 1 | 10 | TEST FAILED, exit 65 |
| Mac regression: ClipResumeTests + PlayerLowerThirdTests | 20 | 0 | 0 | TEST SUCCEEDED, exit 0 |

Counts are per-run and overlap; do not add them together. The first two focused failures exposed
fractional canvas-position rounding in the long-name image bounds. Final banner geometry rounds
both origin and dimensions to whole pixels. All 12 lower-third tests passed in both full suites
and in the final Mac regression. iOS full-suite code precedes only test-image attachments and a
comment clarification; the application behavior is identical to the final Mac build.

The Mac full-suite failure was
`ClipResumeTests.testBackgroundExpiryStopsCleanlyThenResumeMakesOnlyMissingClips`, line 114:
a generated `.partial.mov` was still present when the interruption assertion ran. This test and
its ClipExtractor cleanup implementation were not changed. The subsequent run of all eight
ClipResumeTests and all 12 lower-third tests passed. This is a non-reproduced full-suite failure,
not a claim that its cause has been fixed; the full Mac suite remains recorded as failed.

New checks cover default-off settings, omitted/blank tags, immutable tag snapshots, leading-zero
jersey numbers, Unicode/long names, safe-area/label/watermark clearance, short-clip fades,
render/quality selection, cache keys after edits/removal, Save/Share/folder plan integration,
actual Original and Vertical files, sound/duration preservation, slow-mo output-time timing,
and repeated/untagged reel segments with opening/end cards.

Warnings and diagnostics:
- Initial focused and clean full builds: two App Intents metadata warnings per build. No Swift
  compiler warnings. The final incremental Mac regression emitted no warning lines.
- Full iOS run: eight existing Thread Performance Checker priority-inversion warnings in
  AutoFollowTests, BrandingExportTests, ClipExportSessionTests, ClipResumeTests,
  ClipShareSessionTests, MultiPartGameTests, ReelTests and VerticalExportTests.
- Mac system service/accessibility diagnostics (autoShortcut and ScreenTimeUI) occurred.
  Media encoder diagnostics also appear in the existing export/cancellation coverage.
- The zero-warning criterion is not met. No clean-full-Mac success is claimed.

Agent visual/tool verification:
- Installed the tested build on Courtside Tests, launched it and captured the Games screen via
  XcodeBuildMCP 2.7.0. No library records or settings were changed by these UI checks.
- Two reported-success Settings taps left the Games screen unchanged; an explicit wait timed out.
  The computer-control fallback returned Invalid app for Simulator. The new toggle has therefore
  **not** been interactively verified; small-screen, large-text and VoiceOver checks remain pending.
- Inspected retained real-export frames for Original and Vertical: readable white player text,
  colored accent, no overlap with game label or watermark. Inspected a long Unicode-name rendering:
  jersey number retained, name ellipsized within the banner. Fixtures use gray video, not real plays.
- No founder visual acceptance, manual Mac feature acceptance or physical-phone check is claimed.
  Use the [device checklist](device-acceptance.md#player-lower-thirds-0045) for pending review.

Local evidence (not committed): `/tmp/snagplay-lower-thirds-*.log`, matching `.xcresult` bundles,
`/tmp/snagplay-lower-third-review/` image attachments, and `/tmp/lower-third-ui-*.log`.


### Founder follow-up export check — 2026-12-17

Founder enabled the setting and exported a Mac clip. Read-only inspection confirmed that the
first export's source clip was untagged, explaining the absent banner. After the founder tagged
and re-exported it, the new file visibly contained the correct player name/jersey at 0.5 and 1.5
seconds, above the game label. The founder confirmed seeing the banner and approved a local
commit. No library data was changed by the agent. This is evidence for one real Mac export,
not completion of the full manual checklist or any iPhone acceptance. Existing warnings and the
non-reproduced Mac full-suite failure remain recorded above. No application tests were rerun for
this documentation update and commit preparation.

## Direct vertical sharing on iPhone — 2026-12-21

Local implementation on `codex/iphone-vertical-sharing`, based on `161211e`;
not committed or shipped. Decision [0047](../decisions/0047-iphone-vertical-sharing.md).

### Automated iOS evidence

- Focused export/share run: **19 passed, 0 failed, 0 skipped**. This preceded
  two additional regressions for saved-aim preservation and existing slow motion.
- Final full suite from fresh DerivedData, Courtside Tests / iOS 27:
  **456 passed, 0 failed, 10 skipped**, including all **12 VerticalShareTests**.
  Xcode logged `TEST EXECUTE SUCCEEDED`; result bundle reports Passed.
- Skips are opt-in timing/corpus/evaluation tests: aim timing, auto-follow
  evaluation, clip timing, two corpus stress cases, Find Moments corpus/tail
  diagnostics, labelled timing, vertical-folder timing and vertical-zoom timing.
- A preliminary full-suite launch rejected the clean action before running any
  tests (**0 passed, 0 failed, 0 skipped; command failed**). The replacement used
  a fresh build directory. Its MCP wait timed out at 600 seconds; the same Xcode
  process continued and completed successfully. It was not restarted or counted
  as passing before the final result bundle was available.
- Clean iOS build: **2 AppIntents metadata warnings** (app/test targets).
  Final result bundle: **8 runtime QoS priority-inversion warnings**. Raw logs
  additionally contain AVFoundation/codec diagnostics, long-background-task and
  simulator audio-overload messages. This is not a zero-warning run.
- Focused result: `/tmp/snagplay-vertical-share-focused.xcresult`.
  Final iOS result: `/tmp/snagplay-vertical-share-clean-full.xcresult`.

The new tests cover Original and Vertical, portrait bypass, stored aim points,
session-local framing, existing slow-motion duration and audio, labels/banner/
branding/end-card pipeline, denied Photos permission, duplicate taps, cancellation,
failure, repeated sharing, cache ownership and temporary-file lifetime. Generated
fixtures are used; source bytes and saved aim metadata are checked unchanged.

### Agent-operated simulator UI evidence

On Courtside Tests SE, a synthetic 13-second landscape clip opened Share →
Original / Vertical → framing. Screenshot inspection confirmed crop preview,
aim controls, Auto-follow, framing presets and the Share Vertical action fit the
small screen. Share Vertical rendered and opened the real iOS share sheet with a
video preview and file size, without a Photos prompt. Tapping outside dismissed
the share sheet, showing “Share sheet closed”; Done returned to the clip. Share
reopened normally. No video was sent to a recipient.

On Courtside Tests, an existing synthetic saved clip whose part source was
already deleted opened the format choice and framing editor; Back returned to
the format choice. Primary controls were visually inspected. No part or clip
was deleted during these checks.

Tooling issues resolved during UI checks: the SE first needed booting before
installation; its first automation attach timed out and retry succeeded. Some
transitions needed a refreshed snapshot. The system share sheet was visually
observable but its actions were not exposed in the runtime snapshot; tapping
outside dismissed it. These are tooling observations, not failed unit tests.

Founder visual acceptance, physical-phone receipt in a receiving app, larger-text
acceptance and manual Mac acceptance remain pending. See the unchecked
[device checklist](device-acceptance.md#direct-vertical-sharing--physical-iphone-review-pending-2026-12-21).

### Mac Catalyst regression evidence

Full suite using a fresh Mac test build: **457 passed, 0 failed, 10 skipped**,
command exit **0**, result **Passed**. The founder closed the Mac app before the
run; tests used the existing temporary-library/in-memory-database isolation.
All 12 VerticalShareTests passed. This is automated regression evidence, not
manual Mac acceptance.

Build: **2 AppIntents metadata warnings**. Result bundle: **2 runtime QoS
priority-inversion warnings**. Raw logs also contain system accessibility/audio
and AVFoundation diagnostics. No zero-warning claim is made, and the repository's
zero-warning shipping requirement remains unmet. No signing overrides were
written into the project file.

Evidence: `/tmp/snagplay-vertical-share-mac-full.xcresult`,
`/tmp/snagplay-vertical-share-mac-build.log` and
`/tmp/snagplay-vertical-share-mac-full.log`. Reading the completed result initially
hit a restricted report-cache permission error; approved access read it successfully.

### Branch push approval — 2026-12-21

After receiving the implementation summary, test counts and warning disclosure,
the founder authorized pushing this code change. That instruction authorizes
this branch commit/push with the reported warnings retained; it does not establish
zero warnings, physical-phone acceptance or authorization to merge. Application
code is unchanged since the recorded full-suite runs; only comments/status
documentation were updated. No application tests were rerun for the push.


## Vertical reel framing — 2026-12-21

Branch `codex/vertical-reel-framing`, based on merged main `252c5f9`.
Decision [0048](../decisions/0048-vertical-reel-framing.md). Local commit authorized on 2026-12-22.

Focused iOS run: **39 passed / 0 failed / 0 skipped**, exit 0. All five new
ReelTests passed, including decoded frames from Wide/Medium/Tight exports,
720p slow-motion fallback with audio and overlay metadata, portrait/16:9 bypass,
persistence with isolated settings, and scan reuse for reels and recaps.
Two AppIntents metadata build warnings and one runtime QoS warning were reported.
Evidence: `/tmp/snagplay-reel-framing-focused.xcresult` and matching `.log`.

Agent UI checks on Courtside Tests SE used an existing synthetic clip. Make Recap
opened the editor; 9:16 showed Zoom = Wide, 16:9 hid it, returning to 9:16 restored
it. Screenshots confirmed the control and export actions are accessible after
scrolling. Chose Medium in Recap, closed it, then opened Make Reel: Medium was
remembered. Selected Tight, then Wide, and verified the visible value and updated
help text. Left the small-screen editor at Wide for founder review.

The automation's center taps initially missed the menu's value; targeting the
visible value with a long press opened it and all three selections worked. One
post-action snapshot timed out; a fresh snapshot recovered. Native Simulator
fallback was unavailable through computer control. No real library data was edited.

Clean full iOS run completed all cases: **461 passed / 0 failed / 10 skipped**.
The skips are opt-in corpus/timing checks. The runner then remained idle for about
five minutes without finalizing the result bundle. SIGINT encountered an Xcode
shutdown assertion; SIGTERM ended the task-owned process with exit **143**. This
is an interrupted command, not a successful full-run exit. The raw log retains
all test totals; the unfinished xcresult cannot be read as a complete result.
Two AppIntents metadata build warnings and eight runtime QoS warnings were
reported, plus media/system diagnostics. Evidence:
`/tmp/snagplay-reel-framing-ios-full.log` and unfinished
`/tmp/snagplay-reel-framing-ios-full.xcresult`.

Clean Mac build-for-testing succeeded with exit 0 and two AppIntents warnings.
Full Mac Catalyst suite: **462 passed / 0 failed / 10 skipped**, exit **0**.
All five new ReelTests passed. The completed xcresult reports Passed. No runtime
QoS warning lines were reported in the Mac test log; media/system diagnostics
remain in the raw logs. This is not a zero-warning build claim. Evidence:
`/tmp/snagplay-reel-framing-mac-full.xcresult`,
`/tmp/snagplay-reel-framing-mac-full.log`, and
`/tmp/snagplay-reel-framing-mac-build.log`.

Founder visual review, physical-phone receipt, manual Mac checks and
larger-text/VoiceOver remain pending. No commit, push or PR was made.


**Local commit approval — 2026-12-22:** The founder authorized committing the
reviewed reel-framing change after receiving the counts, warnings and iOS runner
limitation above. Application code and tests are unchanged since those runs;
only approval/status documentation was updated. No tests were rerun for this
commit. This approval does not establish zero warnings or manual acceptance,
and does not authorize a push, PR or merge.


## Audio-first video ranking — 2026-12-22

Uncommitted `codex/video-assisted-moments`, baseline `ff0c3cb`. Frozen S3D verifier,
retained D-FINE rim detector, automatic crop/track preparation, native Core ML runtime,
and positive-only review-order hints. See [0049](../decisions/0049-audio-first-video-ranking.md).
All app changes are in the isolated worktree; 36 protected original research/signing files
remain byte-for-byte unchanged. No founder-library or original-video mutations.

### Automated verification

| Run | Passed | Failed | Skipped | Result |
|---|---:|---:|---:|---|
| Focused iOS, Courtside Tests | 44 | 0 | 0 | Passed; final tracker lifecycle adjustment subsequently covered by full runs/native smoke |
| Final clean full iOS, Courtside Tests SE | 472 | 1 | 10 | Exit 65 |
| Isolated iOS SE retry of failed cleanup test | 1 | 0 | 0 | Exit 0; does not erase full-suite failure |
| Final clean full Mac Catalyst | 474 | 0 | 10 | Exit 0 |

All 12 new video-ranking tests pass in the final full suites: geometry/scale/portrait bounds,
visibility gates, invalid evidence, ambiguous tracks, blank-frame rejection, RGB layout/orientation,
packaged S3D parity, missing inputs/model, cancellation, old-suggestion migration and review order.
The existing audio/review tests remain covered. The 10 full-suite skips are opt-in footage/timing
checks, not unreported failures. Mac tests ran with the founder app closed, in the established
isolated test library/in-memory model setup.

The iOS full-suite failure was
`ClipResumeTests.testBackgroundExpiryStopsCleanlyThenResumeMakesOnlyMissingClips`, line 114:
a partial export still existed when phase became interrupted. This test and its export code were
not changed. It passed in the isolated retry and final full Mac run. Its intermittent failure
still needs investigation before claiming a clean full iOS suite; no baseline cause is asserted.

Local evidence bundles: `/tmp/snagplay-video-ranking-ios-focused-final.xcresult`,
`/tmp/snagplay-video-ranking-ios-se-final.xcresult`,
`/tmp/snagplay-video-ranking-ios-resume-retry.xcresult`, and
`/tmp/snagplay-video-ranking-mac-final3.xcresult`.

Earlier attempts: the initial focused run was 41/1/0 and exposed a vertical pixel flip, fixed
and covered by the orientation test. A later Mac focused run was 51/1/0 and exposed a false rim
on a uniform frame, fixed with the blank-frame gate. An earlier full Mac run was 473/1/10 with
the same cleanup failure; later full Mac runs passed. The original regular-iPhone full run hit
the MCP tool's 600-second timeout and was stopped after source changes: its bundle records
321 passed, 1 cancelled-as-failed, 8 skipped; it was incomplete, not a clean full run.
A `clean` argument on the tool's prepared-test workflow was rejected before tests (0/0/0);
final clean runs instead used fresh DerivedData directories.

### Warnings and observed UI

Two AppIntents metadata-extraction warnings occur per clean platform build (app and test target).
Final iOS/Mac result bundles record 8/1 runtime QoS warnings respectively, in existing export/
cancellation tests. Raw logs also contain AVFoundation, audio and accessibility diagnostics.
No zero-warning claim: that shipping gate remains unmet. Conversion tools additionally warn
about the torch version and integer-width conversion; numerical model parity was checked,
not treated as a substitute for runtime/device evaluation.

Agent-operated Courtside Tests UI: opened the existing MCP Disposable QA fixture, selected its
available second part's Find Moments, observed the empty result, opened More, and selected
Time order. Both choices and the selected checkmark were visually inspected. No positive-video
row, scan-stage cancellation, founder Mac acceptance or physical-phone acceptance was observed.
The current simulator build is available in `/tmp/snagplay-video-ranking-ios-final`.

Three training-sequence native smoke checks used retained manifest timestamps: two produced
16/16 crops and S3D scores below threshold; one produced 11/16 and fell back to audio. **None
produced a ranking boost.** This establishes execution/fallback only, not active-hoop accuracy,
audio-relative timing quality, improved ranking, 50% coverage or 80% precision.
See [model evidence](../models/README.md) and [the founder review guide](video-ranking-review.md).
Physical-phone performance, heat, battery, memory, positive-row visual review, manual Mac and
founder approval are pending. No commit, push, merge or PR.


## Hoop anchoring / mandatory renewal — 2026-12-22 follow-up

Final source remains uncommitted on `codex/video-assisted-moments` at `ff0c3cb`. Both model
packages and the classifier threshold are unchanged. Four additional tests cover anchor
confirmation/reset, view coverage/tracking geometry, deadline enforcement, rim appearance and
mixed-anchor rejection. Existing migration, cancellation, audio/order and model-parity tests
remain in the 16-test ranking suite.

| Check | Passed | Failed | Skipped | Runner result |
| --- | ---: | ---: | ---: | --- |
| Full iOS SE, fresh DerivedData | 477 | 0 | 10 | Test-case log completed; post-test diagnostic collection stalled; terminated, exit 143 |
| Final focused iOS ranking suite | 16 | 0 | 0 | Succeeded with verbose diagnostic collection disabled |
| Full Mac Catalyst, fresh DerivedData | 478 | 0 | 10 | Exit 0; finalized result bundle |

An earlier intermediate focused run passed 15/0/0 before the fourth regression test was added;
it is superseded by the final focused and full-suite test-case evidence above. Counts are
per run and must not be summed as unique tests. The existing background-expiry export test
passed in this full iOS run; no changes to its implementation or tests were made.

The iOS full-suite log completed all 487 cases in 728.813 seconds. Xcode then waited more than
five minutes in `XCTHRunDestinationAllocator.collectSimulatorDiagnostics`, observed through
a one-second process sample. SIGINT did not complete finalization; SIGTERM stopped that
specific Xcode process. The partial `.xcresult` has no finalized Info.plist, so iOS full counts
come from its XCTest log, not a readable result bundle. This is an outstanding runner/finalization
limit; the whole command is not claimed green. The focused rerun with
`-collect-test-diagnostics never` completed 16/0/0 normally. No cause beyond the observed wait
is established, and no system configuration was changed.

Warnings: **2 AppIntents metadata build warnings per clean platform**. iOS logged **9 QoS
warnings** and **3 long-background-task advisories**; Mac logged **0 QoS / 0 background-task
advisories**. Export tests also emit AVFoundation/codec diagnostics. No zero-warning claim.
The focused tool reported no warnings. No unrelated warning cleanup was attempted.

Evidence: `/tmp/snagplay-anchor-v2-ios.log`, partial `/tmp/snagplay-anchor-v2-ios.xcresult`,
`/tmp/snagplay-anchor-v2-ios-runner-sample.txt`, `/tmp/snagplay-anchor-v2-mac.log` and
`/tmp/snagplay-anchor-v2-mac.xcresult`. Final focused bundle:
`~/Library/Developer/XcodeBuildMCP/workspaces/g-p-6b233f335a348191bed23d725aaff9a7-cbf8d3a7dd1d/result-bundles/test_sim_2026-12-22T18-45-06-636Z_pid17704_d0faeb7e.xcresult`.

Agent-operated UI: rebuilt/launched Courtside Tests, opened the existing MCP Disposable QA
fixture's Part 2 Find Moments, observed “Nothing stood out,” opened More and selected Time
order, then closed the sheet. Both order choices were present. No scan, mark/clip creation or
source-media mutation was performed. This is a menu/empty-state check, not verification of
a positive row, manual Mac acceptance or physical-iPhone performance.

Separate same-sequence native regression: E01/E02/E03 each 15/16 localized frames, scores
0.7831873298 / 0.0008679586 / 0.0006258269, one narrow positive and two negatives. All final
crops visually retain the actual hoop. Previously exposed training clips only; see
[the review evidence](video-ranking-review.md#hoop-anchoring-regression--2026-12-22).


## Saved reel drafts — 2026-12-22

Implemented on `codex/saved-reel-drafts` from merged main `486690a` (PR #59), in
`~/.codex/worktrees/iphone-vertical-sharing/Courtside`. See
[decision 0050](../decisions/0050-saved-reel-drafts.md). Verification preceded shipping;
the founder subsequently authorized commit, push and merge after the results below
were reported, including the known warnings and earlier intermittent failure.
The separate merged-main checkout is clean and unchanged. All 36 protected original
research/signing files match the retained SHA-256 snapshot; the project file and
`spike/tap-to-follow` are untouched.

### Automated verification

| Check | Passed | Failed | Skipped | Runner |
| --- | ---: | ---: | ---: | --- |
| Full clean iOS, Courtside Tests | 487 | 0 | 10 | Exit 0; finalized bundle |
| Final focused iOS, reel + draft tests | 31 | 0 | 0 | Exit 0; finalized bundle |
| First full Mac Catalyst | 487 | 1 | 10 | Exit 65; finalized bundle |
| Separate full clean Mac Catalyst rerun | 488 | 0 | 10 | Exit 0; finalized bundle |

Counts are per run, not additive. Ten new draft tests cover ordered editing choices,
updating/discarding, persistent music ownership, failed-save preservation, missing
clips/slow motion/music/organizer, unknown versions, draft-only deletion and an actual
export after resolving the saved draft against an in-memory database. The ten full-suite
skips are existing opt-in footage/timing checks. Mac tests used the existing isolated
unit-test library and in-memory model setup; the founder app was confirmed closed.

The first Mac failure was the previously documented
`ClipResumeTests.testBackgroundExpiryStopsCleanlyThenResumeMakesOnlyMissingClips`,
line 114: a partial export file still existed at the interrupted phase. This test and
its export implementation were not changed. It passed in full iOS and in the separate
full Mac rerun. The first Mac run overlapped iOS; the rerun did not. This observation
does not establish a cause or fix for the intermittent failure.

An earlier focused run passed 30/0/0 before adding the database-to-export integration
test. Its first full-build attempt then failed because that new test omitted a required
`withTone` fixture argument (exit 65; 0 tests run). The argument was corrected before the
reported full runs. No production fix resulted from that compilation error.

The full iOS run preceded the singular “1 clip” label correction and comments; the final
focused run includes those. The last UI-only row adjustments (plain styling for readable
text and a full-width rectangular tap area) followed the suites. Final iOS and Mac builds
include those adjustments; the final SE list and row-opening interaction were observed.
The full suites were not repeated solely for those UI-only adjustments.

### Warnings and evidence

Each clean platform build emitted **2 AppIntents metadata warnings**. The full iOS
bundle records **8 runtime QoS warnings**, plus **3 long-background-task advisories**
in its raw log. Focused iOS records **1 runtime QoS warning**. First/full-rerun Mac
bundles record **1/2 runtime QoS warnings**, with **0 long-background-task advisories**.
Final UI-only incremental app builds each emit **1 AppIntents metadata warning**.
AVFoundation/codec, audio and accessibility diagnostics also remain in raw logs.
No zero-warning claim; the repository's zero-warning gate remains unmet.

Retained local bundles: `/tmp/snagplay-drafts-ios-final.xcresult`,
`/tmp/snagplay-drafts-focused-final.xcresult`, `/tmp/snagplay-drafts-mac-final.xcresult`
and `/tmp/snagplay-drafts-mac-rerun.xcresult`, with corresponding `.log` files. Final
UI build logs: `/tmp/snagplay-drafts-ios-ui-final.log` and
`/tmp/snagplay-drafts-mac-ui-final.log`. Diagnostic collection was disabled for test
runs; all reported bundles finalized without the earlier main-handoff runner stall.

### Agent-operated simulator checks and limits

On Courtside Tests SE, using only its existing synthetic clip fixtures:
- Opened Saved Reels and observed the empty state.
- Made a one-clip recap, saved it, closed it, stopped/relaunched the app and reopened it.
- Changed Opening title, discarded changes and reopened the earlier saved setting.
- Changed the setting again, used Close → Save Draft and observed the updated setting.
- Deleted that disposable draft through the confirmation and observed the empty list;
  both synthetic games remained visible. Automated tests separately verified file retention.
- Installed the final UI build, saved a new sample recap, inspected readable list text
  and “Recap · 1 clip,” opened it by tapping the row and returned to the list.

A saved sample remains on Courtside Tests SE for founder review. Original footage,
the founder's real library and the main testing checkout were not modified. Explicit
Save Draft is required; unsaved edits are not crash recovery. No cloud sync is included.
Founder visual approval, manual Mac use and physical-iPhone checks remain pending;
see [device acceptance](device-acceptance.md#saved-reel-drafts--review-pending-2026-12-22).
No manual checkboxes were completed from automated or agent-operated evidence.

## Manual player freeze — 2026-12-22

Implemented on `codex/player-freeze-highlight` from merged main `0d520c4`.
See [decision 0051](../decisions/0051-manual-player-freeze.md) for interaction,
audio, crop and persistence semantics. No commits or push are authorized.

### Automated verification

| Run | Passed | Failed | Skipped | Completion |
| --- | ---: | ---: | ---: | --- |
| Initial focused iOS | 21 | 0 | 0 | Finalized bundle, exit 0 |
| Initial full clean iOS, Courtside Tests | 499 | 0 | 10 | Finalized bundle, successful runner |
| Focused iOS before Mac fixes | 23 | 0 | 0 | Finalized bundle, successful runner |

Counts are per run, not additive. The focused iOS group includes twelve highlight
tests, ten saved-draft tests and the old-store migration test. Actual synthetic-video
exports check the one-second still, ring placement, silent clip audio and synchronized
resume, continuous reel music, cards/segment timing, rotation, moving vertical aim,
slow-motion mapping, source-byte preservation and cancellation cleanup. Metadata tests
cover trim omission, invalid choices, save/remove, draft snapshots, old drafts and
cache invalidation. The migration fixture verifies an old clip opens with no highlight
and saves/reopens the new optional metadata. Ten full-suite skips are existing opt-in
footage/timing checks.

The full iOS suite preceded the final UI action-row arrangement and stronger test
fixtures for moving aim and rotated reels. That focused run includes those
changes; the final iOS app build was installed and inspected on Courtside Tests SE.
Mac regression testing subsequently found two production timeline issues described
below; the first iOS runs predate those fixes.

### Agent-operated simulator checks

Using only the SE simulator's existing synthetic clips, the agent opened Highlight
Player, selected a ring position, inspected the ring, previewed, saved and reopened.
After stopping/relaunching and installing the final build, the saved choice remained.
Remove Highlight restored the unhighlighted clip state; placing a new ring and then
Cancel left that state unchanged. The final small-screen layout shows Preview and
Remove Highlight above the explanatory text. After installing the corrected clean iOS build, the agent opened the editor,
previewed and saved again. The simulator remains available for founder review
with a saved sample highlight on the synthetic clip.

The ordinary player shows source footage; highlight preview and exports show the
freeze. A Vertical crop can exclude a manually selected player, so real-footage crop
review is necessary. No tracking or automatic reframing was added. Founder visual
approval, manual Mac use, physical-iPhone behavior, large-text layout and real-footage
performance remain pending in [device acceptance](device-acceptance.md#manual-player-freeze--pending-2026-12-22).
No manual acceptance boxes were marked complete from automated/simulator evidence.

### Warnings and retained evidence

Full clean iOS and final focused iOS builds each emitted two AppIntents metadata
warnings. Their finalized bundles record eight and zero runtime QoS warnings,
respectively; the full iOS log also has three long-background-task advisories.
The final UI-only iOS build emitted one AppIntents metadata warning. AVFoundation,
codec/audio and simulator diagnostics remain in raw logs. No zero-warning claim;
the repository's zero-warning gate remains unmet.

Local evidence: `/tmp/snagplay-freeze-focused.xcresult`,
`/tmp/snagplay-freeze-ios-full.xcresult`, `/tmp/snagplay-freeze-focused-final.xcresult`
and corresponding `.log` files; final UI build `/tmp/snagplay-freeze-ui-final.log`.
Diagnostic collection was disabled. Research/signing files, original media, the
founder's library and the separate main testing checkout remain untouched.

### Mac failures investigated during implementation

The first clean Mac suite was **498 passed / 2 failed / 10 skipped**, exit 65.
`testRotatedPortraitAndVerticalExportKeepRingAndEndCardTiming` and
`testReelMusicContinuesWhileClipAudioPausesAndCardsShift` found closing cards about
0.47 seconds short. Card filler now comes from the original source instead of a
partial scaled segment in the freeze composition; the same assertions passed afterward.

Two focused Mac runs were each **23 passed / 1 failed / 0 skipped**, exit 65.
Both card tests passed, but `testBoundaryFreezeAtStartAndNearEndAndNoAudio` found
a near-end hold dropped entirely. The first hypothesis was a nominal fixture endpoint;
using the actual track endpoint did not fix it (the source range was exactly three
seconds). The production hold now inserts a longer covered source segment instead
of stretching a terminal sample. The next focused Mac run passed **24/0/0**, exit 0,
including all twelve highlight and twelve branding tests. Assertions were not relaxed.
The final boundary fixture additionally exercises a sub-second source.

These failed runs remain part of the evidence; they are not erased by later passes.
Retained bundles: `/tmp/snagplay-freeze-mac-full.xcresult`,
`/tmp/snagplay-freeze-mac-card-fix.xcresult`,
`/tmp/snagplay-freeze-mac-card-final.xcresult`,
`/tmp/snagplay-freeze-mac-hold-fix.xcresult`, with matching `.log` files.
Mac tests use temporary files/in-memory models; the founder app was confirmed closed.

The final **clean Mac Catalyst suite passed 500/0/10**, exit 0, with a finalized
`/tmp/snagplay-freeze-mac-final.xcresult` and matching log. This includes both timeline
fixes and the expanded short-source boundary cases. Its build emitted two AppIntents
metadata warnings; its bundle records one runtime QoS warning. The first full Mac
bundle recorded zero runtime QoS warnings. Both full Mac logs contain zero
long-background-task advisories. No zero-warning or manual Mac acceptance claim.

### Final-code iOS verification

A separate clean iOS `build-for-testing` succeeded, followed by full
`test-without-building`: **498 passed / 1 failed / 10 skipped**, exit 65,
finalized bundle. All **12 PlayerHighlightTests passed**, including both Mac fixes
and sub-second/end-frame cases. The sole failure was the previously documented
`ClipResumeTests.testBackgroundExpiryStopsCleanlyThenResumeMakesOnlyMissingClips`,
line 114: a temporary partial file remained at the interrupted phase. That test and
its export-cleanup implementation were unchanged. It passed in the earlier iOS run
and the final clean Mac run. No causal claim or unrelated cleanup fix is made.

A separate rerun of all **8 ClipResumeTests passed / 0 failed / 0 skipped**, exit 0,
with the identical build. The earlier full-suite failure remains recorded; this
rerun does not make the final full iOS suite an all-pass run.

The final clean iOS build emitted **2 AppIntents metadata warnings**. Final full iOS
records **8 runtime QoS warnings** and **3 long-background-task advisories**; the
8-test rerun records **1 runtime QoS warning** and **0 background-task advisories**.
No Swift compiler warnings were reported. Other codec/audio/simulator diagnostics
remain in the logs; the zero-warning gate is unmet.

Final evidence: `/tmp/snagplay-freeze-ios-final-build.log`,
`/tmp/snagplay-freeze-ios-final.xcresult`, `/tmp/snagplay-freeze-ios-resume.xcresult`
and matching test logs. Both result bundles finalized without a runner stall.
The corrected clean build is installed on Courtside Tests SE, with a saved synthetic
highlight available for founder review. No manual Mac/phone acceptance is claimed.

Final preservation check: all **36 protected research/signing files unchanged**;
main remains clean at `0d520c4`, matching the local origin/main reference. Task branch
`codex/player-freeze-highlight` has only unstaged feature/docs changes; no project
file edits, staged files, stashes, commits, push or PR. `spike/tap-to-follow` retained.
