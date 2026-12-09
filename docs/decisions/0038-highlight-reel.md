# 0038 — Highlight reels and tournament recaps

**Status:** Accepted · 2026-12-08 (founder's "highlight reel and tournament recap" spec). The reel exception approved in
[0030](0030-player-tags.md). No schema change: a reel lives only while its screen is open. Extends the export pipeline
of [0019](0019-game-labels.md), [0021](0021-faster-label-export.md) and [0037](0037-organizer-branding.md) with a
second composition builder that `ClipExtractor` calls. **Deviates** from the CLAUDE.md preset rule as 0021 and 0037 did
(see "Quality").

## Why
The founder makes videos for tournament organizers: a reel of the best plays from one game, or a recap of a tournament
across several games. Both are the same feature, and recorded, imported and mixed games behave the same (nothing reads
`Game.source`). No teams, rosters, stats or automatic selection: the parent picks every clip.

## Making one
- **Entry points.** "Make Reel" in the header of a game's clip list (that game's clips), and "Make Recap" on the games
  list (shown once any game has clips). Both open the same full-screen flow: pick clips, then arrange and export.
- **Picking.** Clips are grouped by game, newest game last, with Select All per game; tap a clip to include it. A recap
  can be narrowed to one tournament using the games' existing Tournament field (0019); no new concept. "Add or Remove
  Clips" reopens the picker with the reel's clips checked.
- **Arranging.** Default order: game date, then part, then time in the game. Drag to reorder (touch and hold, or click
  and drag on a Mac); swipe or the red minus to remove. Clips kept after picking again stay where they were, and new
  ones follow in game order.
- **Per clip.** Each row shows the game (in a recap), the part for a multi-video game ("Part 2 · 0:04"), and the
  length. A clip with a slow-mo version has a "Slow mo" switch: the reel uses that file instead.
- **Game label on each clip.** The game's label (0019) at each clip's open and close, timed by that clip's own length.
  On by default for recaps (it says which game), off for a one-game reel. It follows 0019's content rule (no label
  without a team, opponent or tournament) but not the "Label on exported clips" setting: the reel has its own switch.
- **The mark** follows the setting (0037), on every clip, never on the cards.
- **Length.** Shown live, cards included. Above 60 s for one game or 180 s for a recap a soft warning appears; nothing
  is ever blocked.

## Opening and closing
- **Opening title** (on by default, 1.5 s): an editable title, by default the game's title, or for a recap the
  tournament its games share, else "Highlights". Drawn by the end card's renderer as an organizer card: with an
  organizer picked as the end card, on their color with their logo, the title, and their name under it; otherwise on
  SnagPlay's dark color. No "Made with SnagPlay" on the title (`OrganizerCard.showsMadeWith`); that stays on the end card.
- **End card.** 0037's choice (None / SnagPlay / organizer), once after the last clip, remembered the same way.
- **Reused, not copied.** `EndCardTimeline.appendCard` makes room for both cards (at time zero for the title);
  `EndCardStep` draws them (it gained an optional `end`, for the title); `LabelStep` and `WatermarkStep` are prepared per
  clip.

## Format
- **16:9:** for YouTube and websites. The frame is the largest clip's long side (at least 1280), capped by Export
  quality; each clip is fitted whole, over a blurred copy of itself when it doesn't fill the frame (a portrait clip).
- **9:16:** 1080×1920. Each landscape clip is framed at **Medium** (0032) and follows the action (0033) from its saved
  motion scan. A clip without one is scanned first ("Finding the action… clip 3 of 8", counting only the clips that
  need it) and the scan is saved for next time; a failed scan centers that clip. Portrait clips are fitted, as in a
  single clip's Vertical. Aim points set by hand on a clip are not used in a reel in this version.
- **Hard cuts** between clips. Cross-dissolves would need two clips' frames at once, which the per-frame step (one
  source frame per output frame) doesn't give; they're listed as an extra, not built.

## Sound
- **"Sound": None / Clip audio only (default) / Add music from Files.** None is silent. Music plays under the clips' own
  sound at 30 % level, from its start, cut to the reel's length, fading out over its last 1.5 s. A song shorter than the
  reel simply ends (no loop).
- **No music ships with the app.** The screen says, in one line: "Only add music you have the rights to use."
- **Storage.** The song is copied by `StorageManager` into `tmp/ReelMusic` (relative file name only, security-scoped
  access just long enough to copy). It is removed when the reel screen closes (done or cancelled), when switching back
  to None or Clip audio only, when another song replaces it, and by the launch sweep.

## Export
- **One export path.** `ReelComposer` (new, `Processing/`) lays out one `AVMutableComposition`: a single video track
  with each clip turned upright by its own rotation (so portrait and landscape clips share it), one track for the clips'
  sound, one for music with an `AVAudioMix`. `ClipExtractor.exportReel` builds it and runs the same export as every
  other: serial, HEVC, cancellable with progress, the partial file removed on cancel or failure.
- **Quality.** A reel is always re-encoded. It follows Export quality (0021/0037): "1080p (faster)" (default) caps the
  frame at 1920 and uses the HEVC 1080p preset; "Full quality" uses HEVC Highest Quality at the frame's size.
- **Save to Photos or Share,** exactly like a single clip: Photos permission is asked first; the rendered file lives in
  `tmp/Exports` (`reel-….mov`) only until it's saved or the share sheet closes, and is swept at launch.
- **Missing clips.** A reel holds a copy of each clip's details (`ReelItem`), not the record. If a clip's file is gone at
  export time (the clip was deleted meanwhile), it's left out with a notice naming it, and the rest is exported. All of
  them gone fails with a clear message. Deleting a clip never touches reels: none are stored.

## Tradeoffs
- Nothing is saved: closing the screen loses the arrangement ("saved reels" is an extra).
- The label switch is for the whole reel, not per clip.
- Hand-set aim points are ignored in 9:16 reels; auto-follow can be pulled off the play by motion near the camera (0033).
- A long 4K recap is a long re-encode on the phone (see the Simulator timing in
  [simulator-verification.md](../testing/simulator-verification.md), "Highlight reel").
- Music level is fixed (30 %); no ducking under loud crowd noise.
