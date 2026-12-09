# 0037 — Organizer branding: the SnagPlay mark and an end card on exported videos

**Status:** Accepted · 2026-12-08 (founder's "organizer branding" spec). Adds a model (`Organizer`, lightweight
migration). Extends the export pipeline of [0016](0016-export-to-photos.md) and [0019](0019-game-labels.md) with the
watermark and the end card 0019 reserved. **Deviates** from the CLAUDE.md preset rule as [0021](0021-faster-label-export.md)
did (see "Quality"), and changes 0020/0021's fast path for unlabelled clips (see "Share and the fast path").
Uses the name from [0036](0036-display-name-snagplay.md).

## Why
The founder makes co-branded videos for tournament organizers: every exported video carries a small SnagPlay mark, and
an end card can credit the organizer. Recorded and imported games are treated the same (nothing here reads
`Game.source`).

## Organizers
- **Model.** `Organizer`: name, optional one-line tagline, optional website text (shown, never opened), accent color
  (stored as "RRGGBB"), optional logo, created date. A new entity: SwiftData's lightweight migration adds it with
  nothing rewritten. Tested against a store made with the schema before it (`OrganizerTests`).
- **Only a branding profile.** Not linked to games, clips, teams or players; no rosters, seasons or accounts. CLAUDE.md
  lists rosters and teams as out of scope; an organizer is neither, and the founder asked for it by name.
- **Logo.** Picked from Photos or Files, then copied by `StorageManager` into `Documents/Organizers` as a PNG
  (transparency kept, metadata dropped, scaled to at most 1024 px on the long side). The model stores the file name
  only. Files are opened with security-scoped access just long enough to copy them.
- **No orphans.** Deleting an organizer removes its logo (`StorageManager.deleteOrganizer`). In the editor, a logo picked
  and then replaced, or picked and then cancelled, is removed at once; on Save, the logo the organizer no longer uses is
  removed. At launch, logo files no organizer uses (an edit cut short by the app closing) are swept.
- **Settings → Exports → Organizers:** add, edit (name, tagline, website, card color, logo from Photos or Files, remove
  logo), delete with confirmation (swipe or the editor's Delete button). Saved videos keep their end card.

## The SnagPlay mark
- **What:** the app's name (`AppInfo.name`, drawn as text, no new asset), semibold, white at 72 % with a soft dark
  shadow, 3 % of the frame's short side (about 32 px on 1080). Over every frame of the content, not over the end card
  (which says "Made with SnagPlay" itself).
- **Where:**
  - **Wide (16:9) frames:** lower right, inside the label's 5 % margin. The label is lower left and ends by 75 % across,
    so the two never meet.
  - **Tall (9:16) frames:** lower left, inside 0019's safe area (6 % from the left, above the bottom 22 % where Instagram
    and TikTok put captions, left of their buttons), stacked just above the tallest the label box can be, so they never
    overlap. A lower-right spot in 9:16 would sit under TikTok's and Instagram's button column.
- **One switch:** `BrandingSettings.showsWatermark()` is the only thing that decides; today it reads Settings → Exports →
  "SnagPlay mark on exports" (default On). A paid plan would decide it there.
- **Every export:** Save to Photos (Original, Vertical, and the slow-mo version, which exports through the same sheet),
  labelled exports, and Share.
- **Pipeline:** `WatermarkStep` is an `ExportFrameStep` that prepares a `TimedOverlay` with one window over the whole
  content, the mechanism 0019 set aside for it.

## The end card
- **Choice:** "End card" at the top of the Save to Photos sheet: None (default) / SnagPlay / each organizer, by name.
  The last pick is remembered (`BrandingSettings.lastEndCard`); a remembered organizer that's been deleted falls back to
  None. Share has no choices of its own: it uses the last pick from Save to Photos.
- **Length:** 1.5 s after the content; the exported file is 1.5 s longer. Silent: the audio ends with the content.
- **Organizer card:** the accent color fills the frame; centered, the logo, the name, the tagline and the website text,
  with "Made with SnagPlay" small underneath. Text is white or near-black, whichever contrasts more with the color.
  Long text shrinks to a floor, then ends with "…". In 9:16 everything stays above the caption band.
- **SnagPlay card:** near-black, "SnagPlay" in the app's orange and one placeholder line.
- **Motion:** the background cuts in; the logo and text fade in over 0.3 s.
- **Placeholder copy** (the mark text, "Made with SnagPlay", the SnagPlay card's line) lives in `BrandingCopy`.
- **Pipeline:** a timeline step, as 0019 planned. `ExportComposer` builds an `AVMutableComposition` of the source with
  1.5 s more video (`EndCardTimeline.extended`, reusing the start of the clip as frames to draw over, stretched when the
  clip is shorter than the card), and from the content's end the per-frame handler returns the card (`EndCardStep`)
  instead of the laid-out video. Labels and the mark are timed by the content's own length, so the closing label still
  ends with the play, before the card.

## Built for a reel
A reel can reuse both: `WatermarkStep` on each clip (or once over the whole reel), and
`EndCardTimeline.appendCard(to:filler:contentEnd:)` once after its last clip, drawn by `EndCardStep`. Nothing in them
assumes a single clip.

## Unchanged
- **One export path:** `ExportPlan` → `ExportComposer` → `ClipExtractor.exportForSharing`. Serial, re-encoded (never
  passthrough), cancellable with progress, partial files removed on cancel or failure (tested with an end card).
- **Vertical** zoom, aim points, auto-follow and framing presets: untouched. The card comes after the laid-out frames.
- **None** changes nothing: with the mark off and no label, Original still saves the clip itself and plain Vertical keeps
  HEVC Highest Quality, exactly as before (tested).

## Quality (deviation)
CLAUDE.md allows the HEVC 1080p preset only for labelled exports (0021) and "Clip quality: 1080p" clips. A video with the
mark or an end card is re-made frame by frame just like a labelled one, so it follows the same setting: at "1080p
(faster)" (the default) it's capped at 1920 on the long side with the HEVC 1080p preset; at "Full quality" it keeps
HEVC Highest Quality at the clip's size. The setting moved from Game labels to a new **Exports** section as "Export
quality", since it no longer applies to labels only.

## Share and the fast path (change)
With the mark on (the default), every Save to Photos and Share re-makes the video, as a labelled one does: Original no
longer saves the clip file in about a second, and Share shows its progress sheet the first time. The cache (0021) now
covers any export that draws something, keyed also by the mark and the end card (organizer details and logo file
included), so the same clip again is instant. Turning the mark off brings the fast path back for clips with no label
and no end card.

## Tradeoffs
- Exporting with the mark costs a full re-encode (Simulator timing under "Organizer branding" in
  [simulator-verification.md](../testing/simulator-verification.md); phone timing is a device check).
- The card reuses the clip's opening frames under an opaque card: they're never visible, but they're encoded.
- No preview of the card in the editor; the founder sees it in the saved video.
