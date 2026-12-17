# 0045 — Player lower-thirds on exports

**Status:** Local commit approved, 2026-12-17, after founder review of a real Mac export and reported test limitations. Extends
[0030](0030-player-tags.md), [0019](0019-game-labels.md), [0037](0037-organizer-branding.md)
and [0038](0038-highlight-reel.md). Based on merged main `244e3e0`.

## Scope

- Settings → Exports → **Player banner on exports**, off by default. Enabling it burns the
  existing tagged player's name, optional jersey number (including leading zeroes), and color
  accent into subsequent exported copies. Untagged clips and blank names omit the banner.
- Fixed screen-position banner, dark background, white text, color accent. No player tracking,
  stats, new roster, automatic tagging, freeze frames or new schema.
- Opening only, up to three output seconds, clamped to the content duration, with a 0.3-second
  fade at each edge (short clips shorten the fade). Long names end with an ellipsis; jersey
  number comes first. No second banner at the close.
- Shared across Save to Photos, Share, Mac folder exports (Original/Vertical/Both), and every
  tagged reel/recap segment. Reels restart the banner per segment, after any opening card;
  neither opening nor closing cards receive a player banner. Slow-mo uses its rendered file's
  seconds, without changing its timing, sound or length.
- Layout is based on the final output canvas. It reserves space above the game label and, for
  tall video, the watermark; existing label and watermark positions do not change. Tall video
  retains the existing lower caption/right-button safe areas. The reserved spacing stays stable
  when labels or branding are switched off.

## Architecture and behavior

`PlayerLowerThird` is a value snapshot of the existing tag at export-session/ reel-item creation,
just as current game labels are snapshots. To pick up a player edit or a setting change, reopen
that export or reel flow. No player model is accessed from the rendering thread.
`PlayerLowerThirdStep` prepares one Core Text image and uses `TimedOverlay` in the existing
ClipExtractor composition pipeline. No separate export path or external dependency.

The player text and color participate in the labelled-export cache key. New sessions after a
rename, number/color edit, retag or removal cannot reuse an outdated banner. Banner-only exports
also re-encode and follow Export quality (1080p cap or Full quality), extending the existing
preset exception for labels/branding. Source footage and stored clips are never overwritten.

This explicitly amends 0030's original rule that tags never appear on exported video: they now
appear only when the parent opts in. Existing exports and default-off behavior remain unchanged.
The banner is an export effect; the ordinary clip player is not an export preview.

## Review

Automated evidence and outstanding UI/device checks are recorded in
[simulator verification](../testing/simulator-verification.md). Review the actual exported text,
fade, safe-area placement and clarity on representative basketball footage before acceptance.
The founder authorized a local commit after confirming the banner in a real Mac export.
Push, PR creation and merge remain unauthorized; remaining acceptance checks are recorded separately.
