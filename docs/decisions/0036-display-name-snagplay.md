# 0036 — Display name "SnagPlay"

**Status:** Accepted · 2026-12-08 (founder-approved). **Provisional:** the name is pending a trademark attorney's
review, so it is set up to be cheap to change again. Changes the display name kept in [0010](0010-bundle-id.md).
No schema change, no data migration.

## What changes
- **Only the name people see.** The home-screen name (`INFOPLIST_KEY_CFBundleDisplayName`, both build configurations),
  which is also the name iOS shows in Settings → SnagPlay, and the three permission prompts (camera, microphone, adding
  to Photos) say SnagPlay.
- **In the app**, every user-visible mention of the app (errors, notices, the Find Moments and clip-making screens,
  the delete confirmation) reads `AppInfo.name` (`App/AppInfo.swift`), not a literal.
- **To rename again:** change `AppInfo.name`, and in `project.pbxproj` the display name and the three permission strings
  (each appears twice, Debug and Release). `AppInfoTests` fails if the two disagree or a prompt still says Courtside.

## What doesn't change, and why
- **Bundle ID `com.awave.courtside`.** iOS treats a new bundle ID as a different app: installs and their games, clips
  and videos wouldn't carry over. An App ID can't be renamed or reused once registered, and the name may still change
  after the attorney's review, so a new ID now could need replacing again.
- **The code and project keep the working name "Courtside":** the Xcode project, targets (`Courtside`,
  `CourtsideTests`), scheme, product name, repository, folder and file names, type names (`CourtsideApp`), `Logger`
  subsystems and dispatch queue labels, and everything in storage and the data model. None of it is visible in the app.
- **Historical records** (earlier decisions, test and verification notes) keep "Courtside" as written at the time.
