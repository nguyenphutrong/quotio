# Quotio Desktop Preview guide

The Preview is the new Quotio desktop app, in English, with manual updates. It
targets Apple Silicon Macs on macOS 15 or newer and Ubuntu 24.04 x86_64 on
Wayland. The Swift macOS app stays the default download; the Preview does not
replace or update it.

Each statement below names its evidence. **Unverified** marks what no test has
confirmed yet. "This branch" means a Linux run of the Preview build made from
this branch in a Debian 12 orb without a display, not Ubuntu or macOS
acceptance. "Earlier test" means a synthetic-data test of Preview candidate 40
(commit `2b007740`), recorded in the GPUI cutover audit. Since that commit,
only dependency updates touched the desktop app and CLI.

## Install

### macOS (Apple Silicon, macOS 15 or newer)

1. Download `QuotioDesktop-<version>-macos-universal.dmg` or the `.zip` of the
   same name. The packager creates both ([package.py](scripts/package.py#L117-L131)).
2. Quit the Swift Quotio app first. Never run two Quotio versions against the
   same account store at once ([package.py](scripts/package.py#L158)).
3. Drag **Quotio Desktop Preview** to Applications and open it. Its bundle ID,
   `app.bytrong.quotio.preview`, differs from the Swift app's, so both apps can
   stay installed ([package.py](scripts/package.py#L184-L185)).
4. If macOS refuses to open the app, do not remove the quarantine attribute.
   Report the message instead.

**Unverified:** no Preview package from this branch has been notarized, and
nobody has tested its first launch from Finder with quarantine. An earlier test
notarized a different GPUI test bundle; that result does not carry over.

### Ubuntu 24.04 (x86_64, Wayland)

The app needs glibc 2.39 or newer, Vulkan with a working GPU driver, a Wayland
session, fontconfig, FreeType and xkbcommon
([package.py](scripts/package.py#L164)).

1. Download `quotio-desktop-x86_64-unknown-linux-gnu.tar.gz` and
   `quotio-desktop-x86_64-unknown-linux-gnu.SHA256SUMS` into one folder.
2. Check the files, then extract:

   ```sh
   sha256sum -c quotio-desktop-x86_64-unknown-linux-gnu.SHA256SUMS
   tar -xzf quotio-desktop-x86_64-unknown-linux-gnu.tar.gz
   ```

   The checksum detects a damaged download. It does not prove who built the
   file.
3. Run `quotio-desktop-<version>/quotio-desktop`. The folder also contains
   `README.txt`, `LICENSE`, the icon `app.quotio.Quotio.png` and the desktop
   entry `app.quotio.Quotio.desktop`. To add a launcher, copy the binary to
   `~/.local/bin`, the icon to `~/.local/share/icons/hicolor/512x512/apps` and
   the desktop entry to `~/.local/share/applications`.
4. `quotio-desktop --version` prints `quotio-desktop 0.1.0 preview`.

Evidence: this branch packaged the Preview build, checked both checksum lines,
extracted the archive and found exactly those five files. `--version` printed
the line above.

**Unverified:** running the package on a real Ubuntu 24.04 desktop with a GPU,
GNOME or a real tray. An earlier test ran the package in Ubuntu 24.04
userspace on headless Sway with software rendering.

## First run

- Quotio runs as a tray or menu-bar icon with a quota popup and a Settings
  window. If Linux has no StatusNotifierItem tray host, the app prints
  `Tray unavailable (…); opening the settings window.` and opens Settings
  instead ([main.rs](src/main.rs#L163-L195)). This branch reproduced that
  message without a D-Bus session. **Unverified:** whether stock GNOME on
  Ubuntu 24.04 shows the tray icon.
- On macOS, if you hide the menu-bar icon, click the Dock icon to open
  Settings ([main.rs](src/main.rs#L125-L127)).
- With empty settings, the host tracks every provider, looks for existing
  logins automatically, keeps quota history and refreshes every 600 seconds
  ([host.rs](src/host.rs#L214-L224)). This branch's first run wrote those values
  to `host.toml`.
- Add accounts in Settings → Accounts. A rejected key shows "the provider did
  not accept this credential" ([host.rs](src/host.rs#L62)), and no account is
  saved. The earlier test confirmed this, plus refresh, restart and populated
  history, with a fake provider.
- On macOS, Keychain may ask whether Quotio can read the shared account store.
  Choose **Always Allow**; a one-time Allow does not cover background reads
  ([privacy.rs](src/ui/settings/privacy.rs#L212)). An earlier test with a
  disposable Keychain confirmed this.

## Install a newer Preview by hand

The Preview never checks for, downloads or installs updates
([updater.rs](src/updater.rs#L77-L109)). Settings → About shows "This Preview
uses manual updates only" ([about.rs](src/ui/settings/about.rs#L111-L119)).

1. Get the newer Preview package and check its checksum as in Install.
2. Quit Quotio with **Quit Quotio** in the tray or popup menu. Closing the
   Settings window does not quit it.
3. Back up the data folders listed under
   [Data location](#data-location). On Linux, include `vault.key`; without it
   the account file cannot be decrypted.
4. Keep the previous package.
5. Replace only the app: drag the new app over the old one in Applications, or
   replace the extracted Linux folder. Do not delete the data folders.
6. Start Quotio and check your accounts and history.

Evidence: the earlier test did an app-only upgrade from an older Linux build
to candidate 40. Accounts, preferences and history stayed byte-identical, and
a deliberately broken executable did not change any data.

**Unverified:** a Preview-to-Preview upgrade, because there is only one
Preview so far, and any upgrade on macOS.

## Known limits

- English only. The language list has a single entry
  ([general.rs](src/ui/settings/general.rs#L101-L111)).
- No self-update, CLIProxyAPI proxy, iPhone sharing or launch at login
  ([README notes](scripts/package.py#L158), [main.rs](src/main.rs#L148),
  [host.rs](src/host.rs#L206)).
- Swift preferences, menu-bar pins and proxy settings are not imported.
  Configure them again. The Swift app's data stays unchanged
  ([privacy.rs](src/ui/settings/privacy.rs#L226-L227),
  [prefs.rs](src/prefs.rs#L158-L159)).
- PIV and YubiKey accounts from old Swift versions cannot be moved
  ([README notes](scripts/package.py#L158)).
- Supported targets: Apple Silicon on macOS 15 or newer and Ubuntu 24.04
  x86_64 on Wayland. Intel Macs, macOS 14, X11, other Linux distributions and
  Windows are outside this Preview, even though the Mac package also contains
  an Intel binary ([PACKAGING.md](PACKAGING.md)).
- On Linux, the account file and its key both live in your home folder; the
  app does not use the desktop keyring ([host.rs](src/host.rs#L286-L334)).
- On Linux, the Preview still creates an unused proxy key at
  `~/.local/share/quotio/proxy/management.key`
  ([proxy.rs](src/proxy.rs#L222-L228)). This branch's first run created it.

## Data location

### Linux

| What | Path |
| --- | --- |
| Host settings, app preferences, account-file key | `~/.config/quotio/host.toml`, `desktop.json`, `vault.key` |
| Encrypted accounts | `~/.local/share/quotio/accounts/vault-quotio-desktop/accounts.enc` |
| Quota history | `~/.local/share/quotio/accounts/accounts-quotio-desktop.history/quota.sqlite` |

`$XDG_CONFIG_HOME` and `$XDG_DATA_HOME` replace `~/.config` and
`~/.local/share` when set. Set `QUOTIO_VAULT_KEY_FILE` to use your own key file
instead of `vault.key` ([host.rs](src/host.rs#L286-L298)).

Evidence: this branch's first run with an empty home folder created these
files with owner-only permissions (folders `0700`, files `0600`). The history
database passed SQLite's integrity check. `desktop.json` appears after you
change a preference.

### macOS

A Preview signed with Developer ID shares the account store of the standalone
`quotio` CLI and of Swift Quotio 1.x builds with the signed helper
([host.rs](src/host.rs#L166-L175), [host.rs](src/host.rs#L240-L249), [RELEASE.md](../macos/RELEASE.md#L65)).

| What | Location |
| --- | --- |
| Accounts | Keychain item, service `app.quotio.cli.accounts.v1`, account `vault` |
| Quota history | `~/Library/Application Support/quotio/accounts.history/quota.sqlite` |
| Host settings | `~/Library/Application Support/quotio/config.toml` |
| App preferences | `~/Library/Application Support/app.Quotio.Quotio/desktop.json` |

Sources: [vault.rs](../cli/src/accounts/vault.rs#L31-L33),
[vault.rs](../cli/src/accounts/vault.rs#L291-L296),
[config.rs](../cli/src/config.rs#L84-L87), [prefs.rs](src/prefs.rs#L352-L355).
A build without Developer ID signing keeps its own store under
`~/Library/Application Support/app.Quotio.Quotio/accounts/`.

**Unverified:** these macOS paths come from the code; this branch did not run
on a Mac.

## Go back to the old app

### macOS

1. Quit the Preview with **Quit Quotio**.
2. Open the Swift Quotio app. You may move the Preview to the Trash; this does
   not delete its data.

Swift Quotio 1.x with the signed helper reads the same account store, so
accounts you added in the Preview appear there too. An earlier test went from
Swift beta 87 to a GPUI build and back to Swift 87 and kept the accounts
without a Keychain prompt. **Unverified** for this Preview.

If the Preview ever writes a newer store format, an older app refuses to open
it instead of overwriting it (test
`accounts::vault::tests::enterprise_copilot_hosts_require_format_twenty`,
passing on this branch). An older app opens a newer history database without
history rather than changing it ([history.rs](../cli/src/history.rs#L422-L425)).

Swift 0.x keeps accounts in its own older store, which the Preview does not
read. Add those accounts again in the Preview. The Swift bridge build that can
move them has not been published.

### Linux

There is no older Linux app. To go back to a previous Preview package:

1. Quit Quotio.
2. Keep a copy of the current data folders.
3. Restore both data folders from the backup you made before the update.
4. Run the previous package.

Restore the backup together with the package it came from. The earlier test
restored an older build with its backup and got back exactly the backed-up
accounts, names, theme and history. Changes made after the backup are lost.

Never delete the data folders to fix a launch failure.
