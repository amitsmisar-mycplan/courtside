# 0051 — Manual freeze-frame player highlight

**Status:** Implementation approved, 2026-12-22; founder review pending. Starts from
merged main `0d520c4`. Extends 0045, 0048 and 0050; no research or tracking changes.

## Interaction and timing

Highlight Player in the clip screen opens a frame picker for the displayed version
(original or slow motion). Scrub to a frame, tap/drag a ring onto the player, adjust
its size, Preview Highlight, then Save. Changing the frame clears the ring and
requires choosing the player again. Cancel writes nothing. Remove Highlight clears
only metadata. The ordinary clip player remains the original/slow-mo source; the
screen says the highlight is included on export and points to its preview.

One fixed one-second hold is inserted immediately before the chosen frame. A green
ring with a dark outline appears only during that hold. The clip audio is silent
for that second, then resumes with the action, without repeated or stretched audio.
Reel music continues through the hold. Source frames/audio are otherwise retained;
labels, player banners, later reel segments and cards use the extended duration.
Vertical aim stops during the hold and resumes on the source timeline. Ring positions
use upright source coordinates, so a crop can hide a player: the editor tells the
parent to check their Vertical crop. No automatic reframing or identity tracking.

## Persistence and exports

A new optional JSON `Clip.playerHighlightData` stores part-video time, normalized
upright x/y and radius relative to video height. SwiftData performs an additive
lightweight migration; old clips have no effect. The existing old-store migration
fixture also verifies nil defaults and persistence of a new highlight across reopen.
Trims keep the original moment; a moment outside the clip is omitted, never clamped
to a different play. The clip screen reports this, and widening the trim restores it.
Slow-motion time mapping reuses AimTimeline; the hold remains one output second.

New saved-draft entries snapshot the highlight, including an explicit absent choice.
Older entries without the optional snapshot marker resolve the current clip choice.
Drafts still resolve current files/trims and therefore omit out-of-trim highlights.
No stored media is rewritten; no rendered freeze copies are retained in the library.

`FreezeTimeline` prepares an upright still and ring and inserts a silent second in
an AVComposition. ExportComposer and ReelComposer share it; ClipExtractor remains
the sole export owner. Preview uses ExportComposer without creating an export file.
Phone Photos/Share, Mac folder Original/Vertical/Both, reels and recaps carry the
metadata. Cache keys include the highlight so edits/removal cannot reuse old output.
Export quality applies to the rendered effect as it does to other overlays.
The hold uses a source segment behind its prepared still, rather than stretching
a terminal sample which Mac can drop. Card filler comes from the unmodified source
track, avoiding partial scaled-segment copies that shortened Mac closing cards.

No multiple highlights per clip, animated spotlight, automatic player detection,
variable freeze length, sound effects, uploads or paid APIs. Device memory/performance,
subject placement on representative basketball footage and founder acceptance remain
manual review items. Research, signing settings and tap-to-follow are untouched.
