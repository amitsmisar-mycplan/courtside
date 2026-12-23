# Decisions

One file per decision that deviates from or extends the spec. Add new ones with the next number.

| # | Decision | Status |
|---|----------|--------|
| [0001](0001-extra-model-fields.md) | Extra SwiftData fields beyond the spec's model | Accepted |
| [0002](0002-keep-import-extension.md) | Imported videos keep their original extension | Accepted |
| [0003](0003-playback-folder.md) | `Playback/` folder for AVPlayer wrappers | Accepted |
| [0004](0004-video-retention-and-nudge.md) | Deleting the full video disables nudge and re-marking | Accepted — revised: Keep = forever |
| [0005](0005-partial-files-and-orphans.md) | `.partial` files swept on launch; orphans kept for step 7 | Accepted |
| [0006](0006-marking-ux-details.md) | Touch-down marking, wall-clock debounce, auto-processing | Accepted |
| [0007](0007-slow-motion.md) | Slow motion: two extra `Clip` fields, frame-rate cutoffs, lifecycle | Accepted |
| [0008](0008-marking-any-orientation.md) | Playback marking works in either orientation | Accepted |
| [0009](0009-slowmo-h264-fallback.md) | Slow-mo render falls back to H.264 if HEVC fails | Accepted |
| [0010](0010-bundle-id.md) | Bundle ID `com.awave.courtside` | Accepted |
| [0011](0011-recording.md) | Recording (step 6) + footage-safety parts of step 7 | Accepted — device test pending |
| [0012](0012-slowmo-fullscreen-preview.md) | Slow-mo preview full screen, turned to match the video (departs from 0008) | Accepted |
| [0013](0013-game-library.md) | Game library: opponent, score, notes; name and opponent both kept | Accepted |
| [0014](0014-undo-stack-and-clip-delete.md) | Repeatable Undo by mark ID; delete clips by swipe or selection | Accepted |
| [0015](0015-clip-trim.md) | Trim a clip: 30 s before / 15 s after the tap, re-cut through ClipExtractor; replaces nudge | Accepted |
| [0016](0016-export-to-photos.md) | Save to Photos: Original or Vertical 9:16 with blurred background; same preset | Accepted |
| [0017](0017-background-clip-resume.md) | Clip-making stops cleanly when background time runs out and finishes the missing clips later | Accepted — device test pending |
| [0018](0018-frame-rate-from-frame-gaps.md) | Slow-mo frame rate from the median gap between frames (answers open question 4) | Accepted |
| [0019](0019-game-labels.md) | Team and tournament on games; burned-in label at the open and close of exported clips | Accepted |
| [0020](0020-label-on-share.md) | Share carries the game label (labelled Original rendered first); fast path without one | Accepted |
| [0021](0021-faster-label-export.md) | Labelled exports at 1080p by default (HEVC 1080p preset), cached while the app runs | Accepted |
| [0022](0022-multi-part-games.md) | Games with more than one video (parts): model, migration, per-part retention | Accepted |
| [0023](0023-clip-quality.md) | Clips and trims at 1080p by default ("Clip quality"); Full quality keeps the old behavior | Accepted |
| [0024](0024-vertical-zoom.md) | Zoom and aim for Vertical exports of landscape clips, capped at 1.5× upscale | Accepted |
| [0025](0025-bigger-video.md) | Video takes most of the Clip and Trim screens; Save, Share, Delete share a row when they fit | Accepted |
| [0026](0026-ultra-wide-lens.md) | Record with the 0.5× ultra-wide lens by default; 0.5× / 1× choice before recording, remembered | Accepted |
| [0027](0027-tap-to-follow-spike.md) | Tap-to-follow tracking spike: debug-only screen, Apple Vision tracker, local results log | Experiment |
| [0028](0028-aim-keyframes.md) | Aim points for Vertical exports: the window glides between up to 5 moments, eased and speed-capped | Accepted |
| [0029](0029-find-moments.md) | Find Moments: suggest highlights from a part's sound (on-device sound classifier, approved deviation from "no AI") | Accepted |
| [0030](0030-player-tags.md) | Player tags on clips: name, number, color; tag, filter, My Player (approved exception to the roster non-goal; covers tags and reels) | Accepted |
| [0031](0031-moments-review-layout.md) | Find Moments review: taller zoomed preview, full screen (tap or turn sideways), decided moments fade out with Undo | Accepted |
| [0032](0032-framing-presets.md) | Vertical framing: Wide / Medium / Tight on 0024's zoom scale, default Medium, readout and side warning, slider under Advanced | Accepted |
| [0033](0033-auto-follow.md) | Auto-follow for Vertical: on-device motion analysis sets the aim points, on by default after an 18-moment evaluation (approved exception to the computer-vision non-goal: motion analysis only) | Accepted |
| [0034](0034-record-more-parts.md) | Recording more parts: Record Part N on the finished screen and in the game's Add Video menu adds the next part to the same game (changes 0022's "not built") | Accepted |
| [0035](0035-dim-wake-and-stop.md) | Dimmed recording screen: first touch only wakes (a second within 3 s marks the first moment), shows recording state, dim can be switched off; Stop by tap; Record Part N primary | Accepted |
| [0036](0036-display-name-snagplay.md) | Display name SnagPlay (provisional, pending trademark review): home-screen name, permission prompts and in-app text via `AppInfo.name`; bundle ID, project, code and storage stay "Courtside" | Accepted |
| [0037](0037-organizer-branding.md) | Organizer branding: SnagPlay mark on every export (one switch, default on), optional 1.5 s end card (None / SnagPlay / organizer) as a timeline step, `Organizer` model with copied logos; drawn exports follow "Export quality" (extends 0021's 1080p preset rule) | Accepted |
| [0038](0038-highlight-reel.md) | Highlight reels and recaps: Make Reel / Make Recap, pick and order clips (in memory only), opening title and end card, 16:9 or 9:16 with auto-follow from saved scans, optional licensed music under clip audio, one composition run by `ClipExtractor`; follows Export quality | Accepted |
| [0039](0039-find-moments-time-slices.md) | Find Moments per 10-minute slice: the 20-per-hour limit applies to each 10-minute slice (rounded up; a last slice under 2 min joins the one before), strongest first within each, so a long game's last minutes get suggestions; scoring, spacing and mark clearance unchanged | Accepted |
| [0040](0040-mac-admin-app.md) | A Mac version as the founder's admin tool: Mac Catalyst in the single target (iPad family and ad hoc signing on the Mac SDK only), sandboxed library, recording hidden, no orientation/brightness/haptics, game videos kept until deleted, resizable window; step 2: split-view window, drag-and-drop import, menus and shortcuts, Mac tests in their own library; never distributed | Accepted |
| [0041](0041-mac-export-folder.md) | Mac export folder: picked once (starts in ~/Movies/SnagPlay), kept as a security-scoped bookmark in settings; Export to Folder replaces Photos and Share on the Mac for clips, selections, a game's clips, reels and recaps, through `ClipExtractor` with the phone's label, mark, end card and quality; a subfolder per game, readable names, never overwrites, nothing partial left; reels and recaps open on 16:9 and remember the last format (phone too); Mac header and Moments panel polish | Accepted |
| [0042](0042-mac-vertical-folder-export.md) | Vertical in Mac folder exports: Original (16:9), Vertical (9:16) or Both, remembered (Original default); Vertical uses stored aim points at Medium, else follows the action from the saved scan (scanning first, centered if the scan fails), portrait clips fitted, slow-mo used when showing; reel and folder export share `AutoFollowBatch`; " - Vertical" names, Both counts both files for space; phone unchanged | Accepted |
| [0043](0043-vertical-zoom-wide-court.md) | Vertical on wide-court footage: diagnosis and evaluation (26 moments, 349 s: Medium 240, Wide 311 in frame); the analyzer is unchanged (a capped-mover variant failed the rule); the Mac folder export gets a Zoom choice (Wide / Medium / Tight, remembered, Wide default) for every clip, closest wider zoom when a clip can't go that far; reels and the phone unchanged | Accepted |

| [0044](0044-game-results-and-part-deletion.md) | W/L/T game rows, optional final score on recording Done, and confirmed per-part source deletion preserving marks/clips and retention | Accepted |
| [0045](0045-player-lower-thirds.md) | Opt-in player banners on exported clips and reel segments | Local commit approved; remaining acceptance pending |

| [0047](0047-iphone-vertical-sharing.md) | Direct iPhone Original / Vertical sharing through the existing framing and export pipeline, with transient share files | Branch push approved; merge pending |
| [0048](0048-vertical-reel-framing.md) | Vertical reels and recaps: remembered Wide / Medium / Tight zoom, Wide default, existing resolution fallback and export pipeline | Local commit approved; manual acceptance pending |
| [0050](0050-saved-reel-drafts.md) | Explicit saved reel/recap drafts, safe music ownership, reopen and delete without duplicating videos | Implementation approved; review pending |

| [0051](0051-manual-player-freeze.md) | Manual one-second player freeze with ring, synchronized audio gap, export/reel/draft integration | Implementation approved; review pending |
