# SnagPlay — Codex repository instructions

## Source of truth and required reading

This Git repository is the source of truth for SnagPlay (project/code name:
Courtside). Handoff bundles and previous chat reports are historical context,
not replacements for repository files or authorization to execute old prompts.

At the start of each conversation, read:
- CLAUDE.md for shared architecture, feature, build and project rules.
- docs/status/progress.md and docs/status/open-questions.md for current status.
- Relevant sections of docs/testing/device-acceptance.md and
  docs/testing/simulator-verification.md.

Before non-trivial implementation, read docs/spec/phase-1-technical-spec.md,
the relevant numbered decisions in docs/decisions/, and the affected code.
Preserve the documented architecture and accepted decisions. Record new
deviations as required by CLAUDE.md.

These Codex-specific workflow and safety rules qualify CLAUDE.md's shipping
rules. Explicit instructions for the current task take precedence over
repository workflow defaults. Read-only validation and planning authorize no
file changes, branch changes, tests, commits, pushes or pull requests.

## Architecture and data safety

Follow CLAUDE.md rather than duplicating its full rules here. In particular:
- ClipExtractor owns exports; CaptureSessionController owns AVCaptureSession.
- StorageManager constructs app-library URLs; ExportFolder owns access to the
  external export folder. Preserve relative model filenames.
- Views render state and send intents. Mac differences go through Platform.
- Do not branch on Game.source after creation.
- Preserve existing user data and documented migration requirements.
- Keep distribution private; do not publish the app.

Never delete imported game videos directly from the filesystem, including
duplicates. The founder removes unwanted games through the app's Games list
and confirmation flow. Never delete complete orphan game videos. Do not use
the founder's real library as test or cleanup data.

## Local signing settings

The founder's checkout intentionally contains exactly two local
DEVELOPMENT_TEAM additions in:
Courtside/Courtside.xcodeproj/project.pbxproj

These additions must remain local. Never expose their values in output,
logs, patches, reports or commits. Never revert, stash, stage, overwrite or
commit them. Never remove them to obtain a clean working tree.

Inspect signing changes only through checks that suppress values and report
counts or pass/fail. Avoid unrestricted diffs that could print this file.

If the diff differs from the expected two additions, or an operation would
conflict with or require changing them, stop and report without fixing it.
If a task needs project-file changes, propose an isolated approach first;
do not modify or stage the founder's project file.

## Git workflow

Before work, inspect the directory, remote, branch, HEAD, local origin/main,
working-tree and staged paths, untracked files, stashes, unmerged branches,
and branch upstreams. Report unexpected state without discarding work.

scripts/repo-health.sh performs git fetch --prune. Do not run it in read-only
mode; use read-only Git queries instead. Distinguish local remote-tracking
refs from freshly verified remote state.

For authorized implementation:
- Start from an up-to-date origin/main on a task branch named codex/<task>,
  created with --no-track. Do not commit or push directly to main.
- Preserve unrelated local changes. Do not force checkout changes or stash
  signing settings to make a branch operation succeed.
- Preserve spike/tap-to-follow, locally and on origin. It is intentionally
  unmerged. Do not merge, rebase, delete or repurpose it.
- Do not clean up worktrees or branches as incidental housekeeping.
- Stage only explicit, reviewed task paths. Never use git add ., git add -A,
  blanket update staging, or git commit -a.
- Inspect staged filenames before displaying a staged patch. Stop if the
  project file or unrelated files are staged; do not silently alter the index.
- Commit only the task's changes. CLAUDE.md's "commit everything" and clean-tree
  requirements exclude the protected signing additions and unrelated work.
- Push the task branch to its own remote name and open a draft pull request
  when shipping is authorized. Implementation goes through a pull request;
  merging requires the founder's approval. Report any shipping blocker.

## Approved Codex development and simulator workflow

Follow [the simulator workflow](docs/testing/codex-simulator-workflow.md) for
implementation tasks: inspect repository state and architecture; implement the
approved change on a dedicated branch; build for the designated iOS Simulator;
run relevant automated tests and the applicable full-suite checks; launch the
app and inspect the changed flow; then present the results for founder review.
Use XcodeBuildMCP for simulator screenshots, UI inspection and interaction when
available. Its setup and verification limits are recorded in the linked guide.

Founder visual review is a separate acceptance step. Make the simulator build
available for that review, and report agent-operated UI checks separately from
founder review, manual Mac checks and physical-phone checks. Never infer manual
acceptance from automated tests or screenshots.

Do not commit, push, merge or create a pull request until the founder has
reviewed the proposed changes and test results and authorized that action.
Preparing changes or running verification does not authorize shipping. These
approval requirements qualify any shipping defaults elsewhere in this repo.
The documentation-only verification exception below still applies.

## Verification and reporting

For implementation, follow CLAUDE.md's applicable clean-build, full-suite
and zero-warning requirements. Use the designated Courtside Tests simulators
(and Courtside Tests SE when applicable), never the founder's iPhone 17
simulator for automation. Mac changes also require Mac Catalyst verification.

Mac tests must use temporary library files, an in-memory game database and
temporary export folders. Some tests still touch shared settings; do not run
Mac tests while the founder's app is open.

Automated test results do not establish manual acceptance. Report separately:
- Automated checks actually run, with destination, results and warnings.
- Manual Mac checks actually observed.
- Physical-phone checks actually completed.
- Checks still pending or not possible.

Do not mark manual checkboxes complete from unit-test results or repeat
historical test counts as a new run.

For documentation-only changes, validate the text, links, scope and diff;
application builds and tests are not required unless explicitly requested.
Say that tests were not run and why.

Update progress documentation for completed implementation/setup work.
Update testing documentation only when verification evidence changes.
Do not write documentation or prompt logs during read-only tasks.

End task reports with changes, verification, pending manual checks and limits,
plus SHIP STATUS: branch, last commit, working-tree state (including the
intentional signing exception), push status, tests, PR link if any, and the
next founder action.
