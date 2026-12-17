# Codex development and simulator workflow

Approved for SnagPlay on 2026-12-17. Read [AGENTS.md](../../AGENTS.md) first;
its repository, signing, architecture and data-safety rules remain in force.

## Development sequence

1. Inspect the working directory, remote, branch, HEAD, local origin/main,
   upstreams, staged/unstaged/untracked paths, stashes and unmerged branches.
   Distinguish cached refs from current remote evidence. Compare the latest
   identified handoff; stop on discrepancies until the founder resolves them.
   Read AGENTS.md, CLAUDE.md, current status, architecture and relevant decisions.
2. Describe planned files and expected behavior, then implement the approved
   change on a dedicated branch from up-to-date origin/main. Preserve unrelated
   work and the two protected local signing additions. Do not stash signing,
   discard work or create a second checkout without authorization.
3. Build SnagPlay for **Courtside Tests**, using the Courtside scheme and
   Courtside/Courtside.xcodeproj. Resolve the simulator by name and verify its
   UDID before use. Never automate the founder's **iPhone 17** simulator.
4. Run relevant automated tests; complete the applicable clean-build/full-suite
   checks required by CLAUDE.md before shipping. Use Courtside Tests SE when
   layout coverage requires it. Run suites sequentially. Mac changes also need
   Mac Catalyst verification, with the founder's app closed and isolated test data.
5. Launch the tested build on the designated simulator. Inspect the changed flow
   through XcodeBuildMCP snapshots, screenshots and interaction. Use disposable
   fixtures for destructive checks; remove imported games only through the app.
   Make the Simulator window available for the founder's own visual review.
6. Report exact passed/failed/skipped counts for each run, destination, build/test
   exit status, warnings, retained evidence and remaining checks. Separate
   automated tests, agent-operated UI checks, founder visual review, manual Mac
   acceptance and physical-phone verification. A hung runner is not a successful
   command merely because its test cases passed.
7. Present the diff and evidence for review. Commit, push, PR creation and merge
   each require founder authorization after review. Stage explicit task files
   only; verify the protected project file is not staged before any commit.

Documentation-only work needs text/link/diff validation; app builds and suites
are not required unless requested. Setup smoke checks do not establish feature
acceptance. Real capture, camera interruptions and long recording endurance
still require a physical phone; see [device acceptance](device-acceptance.md).
Record observed results in [simulator verification](simulator-verification.md)
without replacing historical evidence or checking off unobserved manual tests.

## Local XcodeBuildMCP setup

The local Codex host uses the user-level `~/.codex/config.toml`. No signing
values, credentials, simulator UDIDs or user-specific MCP config belong in Git.
XcodeBuildMCP is developer tooling, not an application dependency.

Verified package: **xcodebuildmcp 2.7.0**, pinned rather than auto-upgraded.
The published release supports Node 18+ and Xcode 16+; this Mac has Node 24.22.0
and Xcode 27.0. The upstream main branch now uses the MobileBuildMCP name;
recheck release-specific guidance before any future migration or upgrade.

Installed on demand through npm/npx and registered with:

```sh
codex mcp add XcodeBuildMCP \
  --env XCODEBUILDMCP_SENTRY_DISABLED=true \
  --env XCODEBUILDMCP_ENABLED_WORKFLOWS=simulator,ui-automation \
  -- /usr/local/bin/npx -y xcodebuildmcp@2.7.0 mcp
```

Do not rerun this blindly over an existing entry. Inspect first with
`codex mcp get XcodeBuildMCP`; preserve unrelated configuration. The configured
server has `startup_timeout_sec = 120` and `tool_timeout_sec = 600` in its own
`[mcp_servers.XcodeBuildMCP]` table. Telemetry is disabled. The executable path
is specific to this Mac; locate npx before using the command on another machine.

After configuration, restart the MCP connection in the desktop app's MCP server
settings and check `/mcp` in a local Codex session. A saved config entry is not
proof that an already-running chat has reloaded its tools. In this setup, both
the direct MCP connection and availability in the desktop chat were verified;
see the setup verification below.

## Session setup and safe use

1. Call `list_sims` and select **Courtside Tests** (or the designated SE).
2. Call `session_set_defaults` with the absolute project path, scheme
   `Courtside`, selected simulator ID and bundle ID `com.awave.courtside`.
   Use `persist: false` for machine-specific defaults. Confirm with
   `session_show_defaults`; never rely on an arbitrary booted simulator.
3. For simulator builds/tests, use a scratch DerivedData directory and explicit
   command-line overrides `DEVELOPMENT_TEAM=` and `CODE_SIGNING_ALLOWED=NO`.
   Pass these as `extraArgs` where supported. Never edit the project file for
   this purpose. Do not print unrestricted build settings or raw logs that may
   contain signing values. Keep warnings visible and report them separately.
4. Use `build_sim`, `test_sim`, `get_sim_app_path`, `install_app_sim` and
   `launch_app_sim` as needed for the approved task. The launch result provides
   runtime/OSLog paths. An existing installed build may be used for a tooling
   smoke check only; do not claim it represents current source without building.
5. Use `snapshot_ui` before interaction; `tap` and `type_text` take element refs
   from the latest snapshot. Wait for the expected UI after navigation with
   `wait_for_ui`, then refresh. The structured target list can omit targets
   present in the full text snapshot; consult the full snapshot before treating
   a control as missing. Use `screenshot` for visual evidence and `open_sim`
   to open the Simulator window.
6. Keep captures/logs local, outside Git. Do not erase simulators, uninstall the
   app, delete library files or manipulate the founder's real Mac library as
   setup cleanup. Do not disable host security protections to make tools work.

If CoreSimulator queries fail with permission/connection errors in a restricted
command environment, retry through the host's approved permission mechanism.
Do not conclude that Xcode or the simulator is broken from that error alone.
If tool calls time out, inspect the server-specific timeout and the underlying
operation before retrying; do not hide failed or incomplete checks.

## Official references

- [XcodeBuildMCP 2.7.0 release README](https://github.com/getsentry/XcodeBuildMCP/blob/v2.7.0/README.md)
- [Upstream MCP client configuration](https://github.com/getsentry/xcodebuildmcp.com/blob/main/app/docs/_content/clients.mdx)
- [Upstream configuration](https://github.com/getsentry/xcodebuildmcp.com/blob/main/app/docs/_content/configuration.mdx)
- [Upstream privacy and telemetry](https://github.com/getsentry/xcodebuildmcp.com/blob/main/app/docs/_content/privacy.mdx)
- [OpenAI MCP configuration](https://developers.openai.com/codex/mcp)

The upstream main-branch pages may describe the renamed package. The pinned
release README and the installed version's tool schemas govern this setup.

## Setup verification — 2026-12-17

Performed against the existing installed SnagPlay build on **Courtside Tests**,
iOS 27.0; no fresh application build or test suite was run for this documentation
and tooling task. These checks do not verify the pending score/deletion feature.

| Check | Observed result |
|---|---|
| Codex registration | Enabled stdio server, version pinned to 2.7.0; timeouts and environment read back successfully |
| Actual MCP initialization/tool discovery | Server reported xcodebuildmcp 2.7.0 and advertised 36 tools |
| Simulator connectivity | MCP enumerated 13 available simulators; selected Courtside Tests was booted |
| In-chat MCP availability — 2026-12-17 | The desktop chat successfully called XcodeBuildMCP `list_sims`, returning 13 available simulators, including booted Courtside Tests |
| Session defaults | Explicit test simulator, project, scheme and bundle ID accepted without persistence |
| App launch | Existing com.awave.courtside launched successfully through MCP |
| Logs | Runtime and OSLog paths returned; both files existed and were nonempty |
| UI inspection | Games list runtime snapshot captured, including Settings and Add Game |
| Screenshot | Image captured and visually inspected by the agent; Games list visible |
| Simulator window | open_sim returned success |
| Interaction | Settings opened and closed through MCP taps; explicit waits and final snapshot confirmed Games list restored |

Application test counts for this task: **0 passed, 0 failed, 0 skipped (not run)**.
Build/test tools and text-entry tools were advertised but not exercised. No
settings were edited; no game was imported or deleted by the setup checks.
No founder visual review, manual Mac acceptance or physical-phone check was
observed. The initial setup checks used a direct MCP client with the configured
launch command/env. A subsequent successful `list_sims` call through this desktop
chat confirmed that XcodeBuildMCP was loaded and connected here; the chat-level
connection check is complete. This does not establish manual feature acceptance.

Warnings and resolved check issues:
- npm emitted one deprecation/security notice for transitive dependency
  `glob@13.0.7`. No dependency override or audit fix was applied to third-party
  tooling; review upstream updates before upgrading the pinned package.
- Initial restricted-shell simulator access failed with CoreSimulator permission
  and connection diagnostics; the approved host-level query and MCP access worked.
- Two navigation-check attempts failed their local Done-target lookup. One
  inspected before a settled transition; another used the structured target
  subset instead of the complete text snapshot. The final check used explicit
  waits and full snapshot refs and passed. These were setup-check failures,
  not application unit-test failures.
- No fresh app build was run, so this task makes no zero-build-warning claim.

Temporary local evidence (not committed): `/tmp/snagplay-mcp-tools.json`,
`/tmp/snagplay-mcp-snapshot_ui.json`, `/tmp/snagplay-mcp-screenshot.png` and the
launch logs under `~/Library/Developer/XcodeBuildMCP/workspaces/`.
