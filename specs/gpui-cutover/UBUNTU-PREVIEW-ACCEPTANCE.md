# Ubuntu 24.04 Preview acceptance (a6735cd)

The first report below records the 2026-12-27 local-CA run. A separate
[exact-package HTTPS run](#independent-exact-package-https-run-2026-12-28)
completed the provider cases on 2026-12-28 without changing the executable or
TLS features. The two runs have different package hashes and baselines.
Neither result accepts the newer source on `master` or authorizes distribution.

**Result:** the a6735cd Linux Preview package passes C1, C3 and every C2 case
that does not need a provider response, in an Ubuntu 24.04 userspace with
headless Sway (Wayland). The exact package cannot add or refresh an account
against a local test CA, because it trusts only its bundled Mozilla roots. Those
provider cases passed only on a separately labelled test build, which does not
count for the package. Whether that is enough for release is Trong's decision.

Run on 2026-12-27. Nothing was pushed, published, notarized or tagged.

## Packages and provenance

| Package | Source | Archive sha256 | Binary sha256 | Version | Exit |
| --- | --- | --- | --- | --- | --- |
| Candidate `quotio-desktop-x86_64-unknown-linux-gnu.tar.gz` | a6735cd17ac3bfc9d2fdbfca6ae80e0d9298a7e3 | `5dc3f255d97621b3ecb32e776640561a67b93c356c974b8136a5ebec480e7de0` | `a1c64186c7426d34e4a176fb088669d754fdda753821c73e2cad52a9b8fd0279` | `quotio-desktop 0.1.0 preview` | 0 |
| Baseline (C3 only), same file name | 2b007740de5095eb5ee8fd0b60eb551efecbe364 | `c40f334a8e1fd44d6a6ffb9dea0538c89124e63a0f13bdc5fed2784ad62abd64` | `cab7734c13200c055af9d25785a1f9fa16f0ff49825d25aa1eef7985b5d5b7db` | `quotio-desktop 0.1.0 preview` | 0 |

Both were built inside the Ubuntu 24.04 chroot (glibc 2.39, rustc 1.101.0) with
`python3 apps/desktop/scripts/package.py --preview --target x86_64-unknown-linux-gnu`.
The candidate was built from this checkout: HEAD a6735cd at build start and
now, no tracked changes, and `.amp/` is ignored. The baseline was built from a
`git archive 2b007740` export. A reference worktree at 2b007740 has a clean
`git status`, and `diff -r` against the build tree reports no differences.
Between the two commits, `apps/desktop` and `apps/cli` differ only in
`Cargo.lock`. Proof: `provenance.log`, `build.log`, `build-extra.log`.

The baseline is not byte-identical to the earlier candidate40 archive
(`47e79729…`), because the toolchain differs. Treat it as a 2b007740 rebuild.

## Environment

- Ubuntu Base 24.04.5 amd64 (sha256 `e77b6f10…` matches the official
  SHA256SUMS; the GPG signature was not checked), run as a chroot on the
  Debian 13 orb with kernel 6.1. This is Ubuntu userspace, not an Ubuntu boot.
- Test user UID 1100, private session D-Bus, Sway 1.9 headless (pixman),
  Waybar 0.9.24 as the StatusNotifier host. There is no GNOME, logind, GPU,
  Xwayland or physical input.
- Rendering uses Vulkan on llvmpipe (CPU, LLVM 20.1.2).
- **Display path for every result below: Wayland/Sway.** X11 was not needed.
- Input: a persistent wlroots virtual pointer and `wtype`. One-shot `wlrctl`
  clicks were lost because each call adds and removes a pointer device, and the
  first key of each `wtype` run was sometimes dropped. Both are harness
  artifacts, diagnosed in `c1/input-diagnosis-wayland-debug.log`, and were
  fixed in the harness. They are not app defects.
- App exits are confirmed by the PID recorded at start disappearing from
  `/proc` (`c3/logs/process-identity.log`). Vault and history snapshots are
  taken only after that.

Evidence is in the orb at `.amp/in/orb-backup/ubuntu-acceptance-evidence/`,
which is not in git. Paths below are relative to that directory.

## C1: package, first launch, desktop integration

| Case | Result | Evidence |
| --- | --- | --- |
| Archive checksum, contents, README | Pass | `c1-install.log` |
| Dependencies | Pass: `ldd` reports nothing missing, highest symbol GLIBC_2.39, Vulkan and Wayland load at runtime | `c1-install.log`, `c1/c1-vulkaninfo.txt` |
| `.desktop` entry | Pass: `desktop-file-validate` exits 0, and its `Exec=` started the app through Sway. The icon was installed to hicolor, but no launcher displayed it (no GNOME) | `c1-install.log` |
| First launch | Pass: process hash matches the package, native Wayland (no DISPLAY), config and data dirs 0700, key, vault and SQLite files 0600 | `c1/01-first-launch-tray.png`, `c1/state-before-quit.sha256` |
| Window | Pass: popup and settings window render. Sway tiles the popup instead of anchoring it near the tray, which is compositor placement | `c1/02-tray-activate-popup.png`, `c1/03-settings-window.png` |
| Tray | Pass on Waybar: item registered, a real pointer click opens the popup, and the popup's Quit exits the app and unregisters the item. GNOME AppIndicator: not run (no GNOME) | `c1/04-real-tray-click-popup.png` |
| Relaunch | Pass: same binary, tray registers again, `vault.key` and `host.toml` unchanged | `c1/c1-relaunch.log`, `c1/state-*.sha256` |
| Real GPU, GNOME, logind, physical tray and input | Not run: not available in an orb | — |

## C2: account flows

The mock is a synthetic LiteLLM gateway on `https://127.0.0.1:8443` with a
throwaway CA that only the chroot trusts. Alpha starts at spend 13/100 and Beta
at 49/70. The **test build** is a6735cd compiled with the extra Cargo feature
`reqwest/rustls-tls-native-roots` (binary `b945eec6…`). It has no source
change, it is not packaged and it is not on this branch. The test build seeded
the accounts and history; the exact package then ran the remaining flows on
that same data.

| Case | Exact package | Test build |
| --- | --- | --- |
| Empty state | Pass: "No accounts yet", 0 accounts (`c2-e01`, `c1/02`) | Not run (exact package covers it) |
| Add account | **Not run:** a valid key and URL fail with `credential_validation_failed`, the gateway receives 0 requests, and `curl` with the system store succeeds. The package trusts only bundled webpki roots (see F2). (`c2-e06`, `c2-e07`, `c2-exact-1.log`) | Pass: Alpha and Beta added, gateway logs `/key/info` and `/user/info` (`c2-p02`) |
| Invalid key rejected (401) | Not run: same TLS reason | Pass: gateway returns 401 and logs REJECTED, UI shows the rejection, 0 accounts saved (`c2-p01`) |
| Duplicate rejected | Not run: same TLS reason | Pass: "This account is already in Quotio.", still 2 accounts (`c2-p04`) |
| Quotas and history from provider | Not run: refresh shows "Couldn't refresh" and the gateway receives 0 requests (`c2-e23`) | Pass: 13%/70% used, then 37%/10% after the mock changed; history populated (`c2-p03`, `c2-p05`, `c2-p06`) |
| Stored quotas and history display | Pass: 37%/10% and Alpha history render from stored data with no error (`c2-e10`, `c2-e11`) | — |
| Rename | Pass: "Alpha Saved", persisted in `resolved.labels` (`c2-e13`, `state/s2-after-restart`) | Not run (exact package covers it) |
| Pause and resume | Pass: paused, resumed with stored 10% shown, paused again; `enabled` persisted (`c2-e14`, `c2-e16`, `c2-e17`) | Not run |
| Delete | Pass: Cancel keeps both accounts and 8 observations. Confirm removes Beta and exactly its 4 observations; Alpha's 4 rows are unchanged including timestamps (`c2-e18` to `c2-e22`, `state/s3`, `state/s4`) | Not run |
| Preferences | Pass: Dark, Manual, discovery off, Used, Rings saved (`c2-e02`, `c2-e05`) | — |
| Restart comparison | Pass: vault metadata, observations, `desktop.json`, `host.toml` and integrity byte-identical across restarts. Rechecked with PID-based exit confirmation (`state/r1-before`, `state/r2-after`, also `s1`→`s2`, `s4`→`s5`) | — |
| Credential and history integrity | Pass: credential fingerprints unchanged through every edit, SQLite `integrity_check` ok at every stage | Pass: after all exact-package edits, the stored Alpha key still refreshes (gateway logs `alpha`, 50% recorded) (`c2-p07`, `state/s6`) |
| Legacy-service suppression | Pass: with proxy `auto_start` (v8.0.56), sharing on local_network+proxy and `manual_updates=false` seeded, the only listener is the host on 127.0.0.1. No 8317 or 6768 listener, a tripwire `cli-proxy-api` never ran, no child processes, and in about 60 s strace saw 0 non-loopback connects and 0 DNS lookups (`logs/legacy-suppression-result.txt`, `logs/legacy-strace.log`) | — |

The first preferences-restart snapshot was taken with a name-based exit check
that matched its own shell. It was discarded and replaced by the PID-based
recheck above.

## C3: manual upgrade and rollback (2b007740 to a6735cd)

| Step | Result | Evidence |
| --- | --- | --- |
| Seed under 2b007740 | Data created with 2b007740 code (2b007740 test build `21fdfd7f…`). The 2b007740 exact package then renamed Alpha to "Before upgrade Alpha" and set Dark, Manual and discovery off | `c3-01` to `c3-04` |
| Backup | App stopped (PID gone), tar of `~/.config/quotio` and `~/.local/share/quotio`, including `vault.key` (sha256 `18ddc1fe…`). Old package kept | `logs/c3-backup.log`, `state/B0-baseline-backup` |
| Corrupt archive | Pass: a copy truncated by 1024 bytes fails `sha256sum -c` and is not installed; the installed binary is still 2b007740 | `logs/c3-corrupt-archive.log` |
| App-only upgrade | Pass: vault, credential fingerprints, 12 observations, prefs and full SQL dump identical to the backup. UI shows Dark, "Before upgrade Alpha" 63%, Beta 90%, history. `quota.sqlite` raw bytes change only in SQLite bookkeeping | `c3-05` to `c3-07`, `state/U1` |
| Change on the candidate | "After upgrade Alpha" and Light | `c3-08`, `state/U2` |
| Broken executable | Pass: test install truncated to 4 bytes, exit 126 (ENOEXEC), no process, data file hashes unchanged | `logs/c3-broken-executable.log` |
| Reinstall candidate | Pass: changes kept (Light, "After upgrade Alpha") | `c3-09`, `state/U3` |
| Roll back with the matching backup | Pass: post-upgrade data kept separately (`ea9b74ae…`). With the 2b007740 package reinstalled and the backup restored, file hashes match the backup manifest. After running it, all snapshots are identical to the backup; UI shows Dark and "Before upgrade Alpha" | `c3-10`, `c3-11`, `state/R0`, `state/R1` |
| Retry upgrade | Pass: a6735cd reads the restored data unchanged | `c3-12`, `state/U4` |

Not covered: crash or power loss during a write, an old binary reading a newer
schema (the two commits share a schema), and native key backends other than
the Linux key file.

## Findings

**F1. A network or TLS failure is shown as a rejected credential when adding an
account.** On the exact package the add request never reached the server, yet
the UI said "The provider did not accept this credential". The test build added
the same key successfully, and refresh on the exact package correctly says
"Couldn't refresh". Cause: `account_code` in
`apps/cli/src/server/management.rs:36` maps every `AccountError::Provider(_)`
to `credential_validation_failed`. That includes Transient (TLS or connect
failure, from `send_error` in `apps/cli/src/providers/http.rs:22`), Timeout,
RateLimited and InvalidData (also returned for a malformed base URL).
`apps/desktop/src/host.rs:61` shows that code as a rejected credential. A
malformed base URL gets the same message.

Proposed fix: map only `Provider(Authentication)` to
`credential_validation_failed`. Add `provider_unreachable` for Timeout,
Transient and Unavailable, `provider_rate_limited` for RateLimited, and keep
InvalidData separate. Give each new code a message in `host.rs` and in Swift
`QuotioCLIBackend.swift:385` and `:952`, with a host test per mapping. Not
changed here, because it alters an error contract the Swift client also reads.

**F2. The package cannot use a system or enterprise CA.** reqwest is built with
`rustls-tls`, which means webpki-roots only; `rustls-native-certs` is not in the
Linux dependency tree. Public providers work. Self-hosted gateways behind a
private CA (LiteLLM, LLM Proxy, Sub2API) cannot be added. Enabling
`reqwest/rustls-tls-native-roots` would fix this and is the only difference in
the test build. Trong decides whether the Preview should trust the OS store.

**F3. Refresh within the cache TTL does not fetch.** `host.toml` has
`cache_ttl_seconds = 300`. A second Refresh about a minute after the first returned
cached values without contacting the gateway, yet the header said "updated just
now". This is an observation, not a confirmed bug.

**F4. Updates.** `manual_updates` defaults to `false` in `desktop.json`, but the
Preview never reads it. `updater::init`, `check`, `install` and `automatic` all
return early under `cfg!(feature = "preview")`, and the network trace above
shows no outbound connection. The Preview cannot check for or download an
update, so nothing was changed.

## Decision for Trong: account pins on Linux

The account menu's "Show in menu bar" and "Remove from menu bar" items are
gated by `.when(cfg!(target_os = "macos"), …)` in
`apps/desktop/src/ui/settings/accounts.rs:841`. On Linux the Tray settings page
has no pinned-accounts section (`c2-e03`), and the row menu has no pin item
(`c2-e12`). The Linux tray shows one ring for the lowest remaining quota across
all accounts, plus a tooltip listing every account (`sync_tray` in `main.rs`);
`tray.menu_bar` is macOS-only. The pin glyph on an account row is unrelated: it
marks the active login among sibling sources (`model.rs:397`), which a Linux
user could mistake for a tray pin.

| Option | What users get | Cost and risk |
| --- | --- | --- |
| A. Keep as is (recommended for this Preview) | Ring = lowest across all accounts; tooltip lists all | No code. Document "no pins on Linux" in the Preview notes |
| B. Pins choose what the Linux tray summarizes | Pin menu items on Linux; ring and tooltip use pinned accounts | Small UI and tray change plus tests; needs a check on real GNOME |
| C. macOS-style text next to the icon | Percentages beside the icon | Needs the Ayatana label extension; GNOME AppIndicator only, KDE ignores it; largest and least portable |

Swift pins are not imported in the Preview on any OS, so no option needs
migration work.

## Open for Trong

1. Whether test-build evidence for add, 401, duplicate and refresh is enough
   for Linux release, given F2.
2. Whether the Preview should trust the OS certificate store (F2).
3. Whether to change the add-account error contract (F1), which touches Swift.
4. The Linux pin option (A, B or C).
5. Physical Ubuntu GNOME with a GPU and AppIndicator is still untested.

## Independent exact-package HTTPS run (2026-12-28)

This run passes C1–C3 on a separately rebuilt, unmodified `a6735cd` package.
The provider cases use a temporary synthetic HTTPS gateway with a publicly
trusted certificate. They need no extra native-roots feature, custom CA,
TLS bypass, demo mode, or fixture injection. This does not resolve F2 for
private enterprise CAs. F1 was subsequently fixed in `384b71ef`; that newer
source was not packaged or accepted by this run.

### Provenance and limits

| Item | Value |
| --- | --- |
| Candidate source | `a6735cd17ac3bfc9d2fdbfca6ae80e0d9298a7e3` |
| Candidate archive SHA256 | `b0854af6ff187ac18aabe9ed25fba45ebbfaa73e335ceb7d1b033f54896b19ca` |
| Candidate executable SHA256 | `4824850dc4490570a88b1c99ff133a11da7d181517a3c78c2c3a7b9f9171fc4f` |
| Candidate version | `quotio-desktop 0.1.0 preview` |
| Recovery baseline source | `a45d8e9f106eb48af2ca1ae0f7cb0e32cf98344f` |
| Baseline archive SHA256 | `21f0bd700dde37b78db2b2b8a249984dca9af5f05f50b51cccadbc951fa3d5c5` |
| Baseline executable SHA256 | `31e7b8172d022873fe6ef020fce85ff1753f10590f198d26fc05f9473ab07441` |

Both packages were built in Ubuntu 24.04.5 userspace, glibc 2.39, using
`package.py --preview --target x86_64-unknown-linux-gnu`. The source commits
differ only in the CLI and desktop lockfiles. Both report the same version,
so hashes identify the installed executable at each step.

The session uses Sway 1.9, Waybar 0.9.24, private D-Bus, and CPU Vulkan in a
Linux orb. This is not an Ubuntu boot, GNOME, a real GPU, logind, or a physical
disk durability test. All account identities and provider responses are
synthetic. A read-only inspector independently compares decrypted metadata
and SQLite observations after process exit. It does not create app state.

### Executed cases

| Case | Observed result | Local evidence |
| --- | --- | --- |
| C1 package and launch | Checksums, version, dependencies, tray popup, context menu, Quit, desktop-entry relaunch, and executable identity pass under Sway/Waybar | `package-checksums.log`, `ldd.txt`, `version.txt`, `c1-desktop-open-settings.png`, `c1-tray-final.mp4` |
| C2 invalid credential | Gateway returns 401, UI rejects the key, and no account is saved | `synthetic-https.log`, `c2-invalid-401.png` |
| C2 add and duplicate | Exact packaged executable adds Alpha and Beta through HTTPS. A repeated Alpha key is rejected, leaving two accounts | `c2-add-refresh.mp4`, `c2-after-duplicate.json` |
| C2 refresh and history | Asymmetric remaining quotas change from Alpha 87% and Beta 30% to 63% and 90%. New observations appear in history | `c2-refresh-history.mp4`, `c2-first-state.json`, `c2-refreshed-state.json` |
| C2 edits and removal | Rename, pause, resume, and cancelled deletion preserve the intended state. Confirmed deletion removes Beta and only Beta's history | `c2-account-actions.mp4`, `c2-cancelled-removal.json`, `c2-removed-state.json` |
| C2 restart | Credentials, names, enabled state, dark/rings preferences, and populated history persist. Refresh uses the saved key after restart | `c2-before-restart.json`, `c2-after-restart.json`, `c2-restart.mp4` |
| C2 retained preferences | Seeded legacy proxy/sharing settings do not start those services | `c2-legacy-service-check.log` |
| C3 baseline and upgrade | Baseline actually writes a rename. Full config, data, and key backup precedes app-only replacement. Candidate preserves the backed-up account state and history | `c3-pre.json`, `c3-upgraded.json`, `c3-upgrade.mp4` |
| C3 invalid inputs | Manual checksum verification rejects a damaged archive. A four-byte executable fails with ENOEXEC and leaves all data-file hashes unchanged | `c3-bad-checksum.log`, `c3-bad-executable.log` |
| C3 recovery | Reinstall keeps post-upgrade edits. Baseline plus matched pre-backup restores the old state. Candidate plus matched post-state restores the newer state and refreshes | `c3-post.json`, `c3-recovered.json`, `c3-restored.json`, `c3-retry.json`, `c3-final.json` |

The checksum rejection is a manual installation check, not an automatic
Preview update feature. Recovery does not prove schema downgrade compatibility:
these two source revisions share a schema. Power loss and writes to physical
storage remain untested. The temporary HTTPS access and all synthetic app
services were closed, and temporary secrets were destroyed after acceptance.

Evidence filenames above are relative to the audit orb's
`.amp/in/artifacts/ubuntu-acceptance/`, which is not committed. Exported JSON
contains metadata and credential fingerprints, not keys or encrypted vaults.
The [GPUI cutover audit, section 44](https://ampcode.com/artifacts/gpui-audit-va-ke-hoach-cutover-khoi-macos-swift-d05761c6-5300-4372-b2fe-db59919d7748?version=1)
holds the review record. Access to that audit follows its existing sharing.

### Distribution remains a separate decision

`master` subsequently acquired `heapless 0.9.4` and the host error-contract
fix. Do not transfer these exact-package results to that changed candidate.
The final `a6735cd` scan found 22 advisory IDs across 13 packages, including
active Linux `zbus 5.19.0` DoS advisory `RUSTSEC-2026-0724`. See
[dependency triage](../../apps/desktop/DEPENDENCY-TRIAGE.md) for scope and
dispositions. No risk waiver is recorded here. Native macOS acceptance and
final notarized, quarantined first launch remain open. Windows remains
experimental and unsupported.
