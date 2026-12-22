# 0050 — Saved reel drafts

**Status:** Implementation and merge approved, 2026-12-22; manual device acceptance
remains pending. Extends
[0038](0038-highlight-reel.md) and [0048](0048-vertical-reel-framing.md).

## Parent flow

Save Draft in the reel/recap editor saves the current arrangement. Further saves
update that draft. Close with unsaved changes offers Save Draft, Discard Changes
and Cancel. Discard never replaces an earlier saved revision. A failed save keeps
the editor open with an error. This is explicit saving, not crash recovery or
autosave: edits since the last save can be lost on force-quit.

Saved Reels is reachable from Games on iPhone and the Mac sidebar, including with
an empty game library. It lists drafts newest first and lets the parent reopen or
delete one. Deletion asks for confirmation and removes only the draft's manifest
and its own music copy. Export does not delete a saved draft.

## Saved content and resolution

Save ordered clip IDs, each clip's slow-motion selection, reel/recap kind, source
game ID, title and title visibility, aspect ratio, framing preset, game-label
choice, end-card choice, sound choice and music display name. A selected song is
copied into persistent draft storage. Watermark, player-banner preference and
export quality use current settings, as do current player tags/game labels and
organizer details. Drafts are editing instructions, not frozen rendered videos.

Reopening resolves current clip records, preserving the saved order. Later trims
are respected. Missing clips are omitted with a notice; missing slow motion uses
the original with a notice. Missing music falls back to clip audio with a notice,
and a missing organizer falls back to None. An all-missing draft opens for repair
with export disabled. Reopening does not overwrite its saved manifest; saving
again explicitly accepts the repaired arrangement.

## Storage and ownership

`StorageManager` owns `Documents/ReelDrafts`, version-1 JSON manifests named by
UUID, and UUID-named music files. No source videos, clips, absolute paths or
SwiftData model records are copied. Existing libraries require no schema change;
a missing drafts directory means no drafts.

Saving copies any music first, atomically replaces the JSON, then removes the old
draft-owned song. A failed write preserves the previous revision and removes the
new song copy. Each reopened editor gets a temporary music copy under ReelMusic,
so closing/discarding and launch cleanup cannot remove the saved song. Unknown
manifest versions and unreadable files produce an error and are left untouched.
Interrupted saves may leave an unused music copy; no aggressive cleanup is added.

No cloud sync, automatic highlight selection, research changes, automatic saving,
per-clip edits or draft duplication are included. ClipExtractor remains the sole
export owner.
