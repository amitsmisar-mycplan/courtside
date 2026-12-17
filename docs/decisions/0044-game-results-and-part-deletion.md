# 0044 — Game results, final scores and individual source-video deletion

**Status:** Accepted · 2026-12-17. Founder approved implementation and selected the semantics below.
Founder subsequently authorized a local commit; manual acceptance remains pending. Extends [0013](0013-game-library.md),
[0022](0022-multi-part-games.md) and [0034](0034-record-more-parts.md). No schema change.

## Scores

- Shared iPhone/Mac game rows show W, L or T from our team's perspective, only when both scores
  are present and nonnegative. VoiceOver announces Win, Loss or Tie; meaning does not rely on color.
- Recording's Done presents Final Score with Save / Skip. Done after Make Clips also leads to this
  prompt. Stopping capture, interruptions, and Record Part N do not automatically ask for a score.
- One score belongs to the whole game, not each part. Existing values are prefilled. Both entries
  must be whole numbers from 0 through 999 to save; zero is valid. Skip keeps existing values intact.
- Saving writes both values together; a persistence error leaves the prompt open with a retry message
  and restores the previous scores. The normal Game Details editor remains available afterward.
- A later recording session may ask again on Done, with the existing score prefilled. There is no
  new final/in-progress state, and no attempt to infer that a game ended from a recording stopping.

## Delete a part's video

- A visible Delete Video action appears beside each available part on both platforms, including a
  one-part game. Confirmation identifies the part and file size and explains the irreversible effects.
- Only that part's source video is removed through StorageManager. Its record, index, marks, clips,
  slow-mo files and thumbnails remain. Parts are not renumbered, and later imports/recordings get the
  next index. The game date and scores do not change, even when Part 1's source is removed.
- Pending marks are retained but cannot produce clips without source footage. Marking, Find Moments
  and source-based trimming are unavailable for the deleted source. Existing clips still play/export.
- Find Moments suggestions and the part's scan cache are removed, as with existing source deletion.
- Other parts, game-wide Keep, and per-part processing dates are unchanged. Explicit deletion is allowed
  even for kept or unprocessed footage. No automatic-retention policy changes.
- File-removal errors are surfaced, leaving availability and suggestions intact. An already-missing
  file is reconciled as unavailable. Repeated deletion of an unavailable source is a no-op.
- On Mac, deleting the selected part releases its player and moment review before deletion and selects
  the next available part afterward; with no remaining source, the player shows No video.
  Deletion controls are disabled while the active Find Moments scan runs; the session also rejects
  deletion while any scan is still running or winding down after a part switch.

## Verification

See the current task entry in [progress](../status/progress.md). New regression tests use generated
fixture files and an in-memory database. Real recording and final-score interaction still require
physical-phone verification. No founder media is used or deleted by this task.
