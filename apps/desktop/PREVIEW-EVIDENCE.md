# Preview guide evidence

Evidence for each statement in [PREVIEW.md](PREVIEW.md). **Unverified** marks
statements that no test has confirmed.

Sources:

- **Code:** a link to the source line.
- **Branch run:** the Linux Preview build from branch `preview/deps-and-guide`,
  run in an Amp orb on 2026-12-27. `/etc/os-release` reports Debian GNU/Linux
  13 (trixie), `DEBIAN_VERSION_FULL=13.8`, x86_64, with no display or D-Bus
  session. This is not Ubuntu or macOS acceptance.
- **Earlier test:** synthetic-data tests of Preview candidate 40 (commit
  `2b007740`), recorded in the GPUI cutover audit. Since that commit, only
  dependency updates had touched the desktop app and CLI at the branch run.
  Newer source also contains the host error-contract fix in `384b71ef`.
- **Exact-package run:** the independent 2026-12-28 HTTPS run of `a6735cd`,
  recorded with hashes and evidence filenames in
  [Ubuntu acceptance](../../specs/gpui-cutover/UBUNTU-PREVIEW-ACCEPTANCE.md#independent-exact-package-https-run-2026-12-28).
  It uses Ubuntu userspace, headless Sway, Waybar, and CPU rendering. It does
  not accept a package from the newer source or resolve retained advisories.

## Install on macOS

- Package names `QuotioDesktop-<version>-macos-universal.dmg` and `.zip`, the
  app `Quotio Desktop Preview.app`, the DMG volume `Quotio Desktop Preview`
  and the manifest `quotio-desktop-universal-apple-darwin.SHA256SUMS`: code,
  [package.py](scripts/package.py#L54), [L117-L131](scripts/package.py#L117-L131),
  [L186](scripts/package.py#L186), [L236-L237](scripts/package.py#L236-L237).
  **Unverified:** no macOS package was built from this branch.
- Bundle ID `app.bytrong.quotio.preview`, separate from the Swift app: code,
  [package.py](scripts/package.py#L187).
- Never run two versions against one store: packaged README note, code,
  [package.py](scripts/package.py#L158).
- **Unverified:** notarization and first launch from Finder with quarantine for
  a Preview from this branch. An earlier test notarized a different GPUI test
  bundle; that result does not carry over.

## Install on Ubuntu 24.04

- Requirements (glibc 2.39+, Vulkan with a GPU driver, fontconfig, FreeType,
  xkbcommon): packaged README note, code,
  [package.py](scripts/package.py#L166).
- File and folder names: branch run. The packager wrote
  `quotio-desktop-x86_64-unknown-linux-gnu`,
  `quotio-desktop-x86_64-unknown-linux-gnu.tar.gz` and
  `quotio-desktop-x86_64-unknown-linux-gnu.SHA256SUMS`. The archive holds one
  folder, `quotio-desktop-0.1.0/`, with `LICENSE`, `README.txt`,
  `app.quotio.Quotio.desktop`, `app.quotio.Quotio.png` and `quotio-desktop`.
  The folder name follows the version in `Cargo.toml`
  ([package.py](scripts/package.py#L148), [L189](scripts/package.py#L189)).
- Checksum command: branch run. The manifest lists both the raw binary and the
  archive. With only the archive and the manifest in the folder, plain
  `sha256sum -c` exits 1 because the binary is missing.
  `sha256sum -c --ignore-missing` prints
  `quotio-desktop-x86_64-unknown-linux-gnu.tar.gz: OK` and exits 0. The checksum
  detects a damaged download; it does not prove who built the file.
- `--version` prints `quotio-desktop 0.1.0 preview`: branch run.
- Desktop-entry `Exec` launch: exact-package run, under Sway. The installed
  copy must be on the graphical session's `PATH`, or `Exec` must name its
  absolute path. **Unverified:** GNOME app-menu icon display and any run on a
  real Ubuntu 24.04 desktop with a GPU or GNOME.

## First run

- Menu-bar or tray icon, popup, Settings from its menu: code,
  [main.rs](src/main.rs#L163-L195), [linux.rs](src/tray/linux.rs#L69).
- Without a tray host, the app prints `Tray unavailable (…); opening the
  settings window.` and opens Settings: code,
  [main.rs](src/main.rs#L163-L195); branch run reproduced the message without
  D-Bus. **Unverified:** the tray on stock GNOME on Ubuntu 24.04.
- Dock icon opens Settings on macOS: code, [main.rs](src/main.rs#L125-L127).
  **Unverified** on a Mac.
- First-run defaults (all providers, automatic login discovery, history on,
  refresh every 600 seconds): code, [host.rs](src/host.rs#L217-L227); branch run
  wrote those values to `host.toml`. Both settings appear on Settings →
  General: code, [general.rs](src/ui/settings/general.rs#L115-L160).
- Rejected key shows "the provider did not accept this credential" and saves
  nothing: code, [host.rs](src/host.rs#L65); earlier test with a fake provider,
  which also covered refresh, restart and populated history. The exact-package
  run confirms 401 rejection, add, duplicate rejection, refresh, and history
  over publicly trusted synthetic HTTPS without changing TLS features.
- Linux tray has no account pins or text labels: code,
  [accounts.rs](src/ui/settings/accounts.rs), [linux.rs](src/tray/linux.rs).
  Exact-package run confirms the available account menu and tray preferences.
- Keychain **Always Allow**; one-time Allow does not cover background reads:
  code, [privacy.rs](src/ui/settings/privacy.rs#L212); earlier test with a
  disposable Keychain. **Unverified** with this Preview.

## Install a newer Preview

- The Preview never checks for, downloads or installs updates: code,
  [updater.rs](src/updater.rs#L77-L109). About says "This Preview uses manual
  updates only": code, [about.rs](src/ui/settings/about.rs#L111-L119).
- Closing the window does not quit: code, `QuitMode::Explicit` in
  [main.rs](src/main.rs#L122-L124).
- Steps: Preview About text and packaged README note. The earlier test did an
  app-only upgrade from an older Linux build to candidate 40. Accounts,
  preferences and history stayed byte-identical, and a deliberately broken
  executable changed no data.
- Exact-package run: manual replacement from an `a45d8e9` rebuild to `a6735cd`,
  with populated synthetic data, a rejected archive checksum, failed executable
  launch, reinstall, and matched-backup recovery. Both are Preview builds with
  the same schema and version string. Hashes distinguish them. This does not
  prove schema downgrade safety. **Unverified:** any upgrade on macOS.

## Known limits

- English only: code, [general.rs](src/ui/settings/general.rs#L101-L111).
- No self-update, proxy, iPhone sharing or launch at login: code,
  [main.rs](src/main.rs#L148), [host.rs](src/host.rs#L209),
  [updater.rs](src/updater.rs#L77), [mod.rs](src/ui/settings/mod.rs#L187).
- Swift preferences, pins and proxy settings are not imported: code,
  [prefs.rs](src/prefs.rs#L158-L159),
  [privacy.rs](src/ui/settings/privacy.rs#L226-L227).
- PIV accounts cannot be moved: packaged README note,
  [package.py](scripts/package.py#L158).
- Supported targets: Trong's Preview scope; [PACKAGING.md](PACKAGING.md) and
  packaged Windows notes now mark Windows experimental and unsupported.
  Windows native C1–C3 and SmartScreen/Defender remain unverified.
- Linux key file beside the data, no keyring: code,
  [host.rs](src/host.rs#L289-L337).
- Not in the user guide: the Preview still creates an unused proxy key at
  `~/.local/share/quotio/proxy/management.key` (directory mode 0755). Code,
  [proxy.rs](src/proxy.rs#L222-L228); branch run created it.

## Where your data is

- Linux paths: branch run with an empty home folder created
  `~/.config/quotio/{host.toml,host.toml.lock,vault.key}` and, under
  `~/.local/share/quotio/accounts/`, `vault-quotio-desktop/accounts.enc`,
  `accounts-quotio-desktop.lock` and
  `accounts-quotio-desktop.history/quota.sqlite`. Folders are `0700`, files
  `0600`. The history database reports `user_version` 2 and passes
  `integrity_check`. `desktop.json` appears after a preference changes. Code,
  [host.rs](src/host.rs#L169-L227), [host.rs](src/host.rs#L289-L337),
  [prefs.rs](src/prefs.rs#L352-L355).
- `$XDG_CONFIG_HOME`, `$XDG_DATA_HOME` and `QUOTIO_VAULT_KEY_FILE` override the
  defaults: code, [host.rs](src/host.rs#L289-L301).
- External-key FD support: code, [host.rs](src/host.rs#L289-L337). Complete
  config/data/key backup and restore: exact-package run. The guide's macOS
  Keychain backup requirement is a safety instruction, not a claim that this
  Linux run exercised Keychain backup or restore.
- macOS paths, Developer ID build sharing the CLI store: code,
  [host.rs](src/host.rs#L169-L178), [host.rs](src/host.rs#L243-L252),
  [vault.rs](../cli/src/accounts/vault.rs#L31-L33),
  [vault.rs](../cli/src/accounts/vault.rs#L291-L296),
  [config.rs](../cli/src/config.rs#L84-L87),
  [server.rs](../cli/src/server.rs#L1204-L1208),
  [prefs.rs](src/prefs.rs#L352-L355), [RELEASE.md](../macos/RELEASE.md#L65).
  A build without Developer ID signing keeps its own store under
  `~/Library/Application Support/app.Quotio.Quotio/accounts/`. **Unverified:**
  not run on a Mac.

## Go back to the current Quotio app

- Swift 1.0 betas with the signed helper share the Preview's account store:
  code, [host.rs](src/host.rs#L243-L252), [RELEASE.md](../macos/RELEASE.md#L65).
  An earlier test went from Swift beta build 87 to a GPUI build and back and
  kept the accounts without a Keychain prompt. **Unverified** with this
  Preview.
- Swift 0.x (latest `v0.33.1`) has no Rust helper and keeps its own store:
  the audit's earlier inspection of the `v0.33.1` archive. The Preview has no
  code that reads or writes that store. **Unverified:** no test.
- An older app refuses a newer account-store format instead of overwriting it:
  test `accounts::vault::tests::enterprise_copilot_hosts_require_format_twenty`,
  passing on this branch. An older app opens a newer history database without
  history and leaves it unchanged: code,
  [history.rs](../cli/src/history.rs#L422-L425).
- **Unverified:** the Swift bridge build that moves 0.x accounts is not
  available. Checked read-only with `gh release list -R nguyenphutrong/quotio`
  on 2026-12-27 at 09:54 UTC: 94 releases, including 4 drafts (all CLI). None
  is a bridge build or a `desktop-v*` release. The newest app release is
  `v1.0.0-beta.11` (2026-10-28); the newest non-beta app release is `v0.33.1`.
  "Not published" rests on that list; whether a bridge exists elsewhere is
  not checked.
- Linux backup restore: the earlier test restored an older build with its
  matching backup and got back exactly the backed-up accounts, names, theme
  and history. The exact-package run also restores matched pre-update and
  post-update state between the two Preview rebuilds described above.

## Acceptance and retained risks

The exact-package run supplies C1–C3 functional evidence for its recorded
binary only. [Dependency triage](DEPENDENCY-TRIAGE.md) pins the final scan to
`a6735cd` and distinguishes the newer heapless patch from retained zbus risk.
Neither the guide nor functional acceptance waives advisories or authorizes
distribution. macOS final-package first launch and native acceptance remain
unverified.
