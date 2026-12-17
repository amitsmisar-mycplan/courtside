# Highlight effects — feasibility evaluation, 2026-12-17

Evaluation only. No effects implementation, new tracking experiment or dependency is approved here.
This is an architecture review of current main plus the approved score/deletion task, not a new
real-footage performance benchmark.

## Existing evidence and boundaries

- [Tap-to-follow](../decisions/0027-tap-to-follow-spike.md): the historical Vision experiment kept the
  correct player in 0 of 6 clips. Its code remains unmerged on `spike/tap-to-follow`.
- [Auto-follow](../decisions/0033-auto-follow.md) follows a region of motion, not a player or ball.
  Historical gains in keeping the play inside a crop do not establish player identity tracking.
- [Wide-court evaluation](../decisions/0043-vertical-zoom-wide-court.md) retained the existing analyzer;
  wider framing was more reliable. Tight crops need separate acceptance evidence.
- [Aim points](../decisions/0028-aim-keyframes.md) persist source-time positions. Zoom is currently one
  value per export, so a timed punch-in is not simply an existing toggle.
- Existing slow-motion composition, tagged players and overlay rendering provide reusable pieces.
  All export work must remain under ClipExtractor and its composition builders.

## Feature assessment

| Effect | Feasible first version | Tracking dependency | Work and main risk |
|---|---|---|---|
| Automatic Slow Mo during exciting plays | Suggest a short slow segment near a mark and let the parent preview/correct it | Player tracking is not inherently necessary; automatic timing needs event evidence | Reuse slow-mo rendering, but map source/render/reel times correctly and respect frame-rate limits. A tap or cheer may arrive after the play. Do not assume crowd noise identifies a basket or exact peak. |
| TV-style lower-thirds | Timed player name/jersey banner using the clip's existing tag | None for a fixed screen-position banner | Add a reusable overlay step; handle safe areas, long names, vertical/landscape layouts, existing labels and branding. Untagged clips need an omission/fallback rule. |
| Telestrator spotlight | Manually placed static spotlight or manual position keyframes | A moving automatic spotlight needs reliable player tracking and loss detection | Existing crop aim is not a player bounding box. Need position/size data, coordinate mapping and compositing; occlusion can move the spotlight to the wrong child. |
| Freeze-frame player highlight | Parent chooses a frame and taps the player; draw a ring/spotlight | None for manual selection on a frozen frame | Need hold duration, audio policy, frame selection and timeline mapping. A freeze adds duration, affecting labels, slow-mo, music and reel timing. |
| Punch-in zoom at a marked moment | Parent previews an animated zoom toward a manually chosen aim | None for manual targeting; motion analysis can suggest a region, not guarantee a specific player | Extend fixed zoom to a time-varying transform; enforce source-quality limits and bounded easing. Mark timing can be late, and a tight crop may omit the ball or landing. |

## Suggested validation before approval

1. Lower-thirds and manual freeze highlights: preview short/long names, untagged clips, both aspect ratios,
   slow-mo clips and reels; check text readability and export timing.
2. Manual punch-in: compare against an unchanged clip on representative wide-court footage. Confirm the
   player and important action stay visible through the entire zoom and return; check low-resolution inputs.
3. Automatic Slow Mo: label the actual action interval on held-out clips, compare with tap/audio candidates,
   and record how often the interval needs correction. Measure usefulness separately from rendering success.
4. Moving spotlight: require a separately approved tracking evaluation with occlusion, similar uniforms,
   crossings, cuts and camera movement. Record identity swaps, lost tracks and required correction taps.
   On uncertainty, hide the spotlight or ask for correction rather than highlight another player.

Lower-thirds and manual freeze highlights are the lowest tracking-risk proposals. Manual punch-in is a
reasonable next evaluation. Automatic Slow Mo needs timing validation; automatic moving spotlights remain
blocked on tracking quality. These priorities do not authorize implementation.
