# Quotio Desktop Preview

The Preview is the new Quotio desktop app. It is in English and you update it
by hand. It runs on:

- Apple Silicon Macs with macOS 15 or newer
- Ubuntu 24.04 (x86_64) with a Wayland session

The current Quotio Mac app stays the main download. Installing the Preview does
not replace or change it.

This guide covers privately supplied candidates, not a release announcement.
Get the package, source commit, and checksum manifest from a trusted supplier.
A checksum detects corruption only if you trust the manifest's source.

## Install on macOS

1. Download `QuotioDesktop-<version>-macos-universal.dmg` (or the `.zip` with
   the same name).
2. Quit the current Quotio app. Never run two Quotio apps at the same time.
3. Open the DMG and drag **Quotio Desktop Preview** to Applications.
4. Open Quotio Desktop Preview from Applications.

**Not tested yet:** opening the Preview for the first time from Finder. If
macOS says it cannot open or verify the app, do not work around the warning.
Report the exact message instead.

## Install on Ubuntu 24.04

You need a working graphics driver with Vulkan and a Wayland session.

1. Download these two files into one folder:
   - `quotio-desktop-x86_64-unknown-linux-gnu.tar.gz`
   - `quotio-desktop-x86_64-unknown-linux-gnu.SHA256SUMS`
2. Check the download and unpack it:

   ```sh
   sha256sum -c --ignore-missing quotio-desktop-x86_64-unknown-linux-gnu.SHA256SUMS
   tar -xzf quotio-desktop-x86_64-unknown-linux-gnu.tar.gz
   ```

   The first command must print `quotio-desktop-x86_64-unknown-linux-gnu.tar.gz: OK`.
3. Start the app:

   ```sh
   ./quotio-desktop-<version>/quotio-desktop
   ```

Optional: to start Quotio from the app menu, copy
`quotio-desktop` to `~/.local/bin`, `app.quotio.Quotio.png` to
`~/.local/share/icons/hicolor/512x512/apps`, and `app.quotio.Quotio.desktop`
to `~/.local/share/applications`. Create those directories if needed. The
graphical session's `PATH` must include `~/.local/bin`. Otherwise, set the
desktop entry's `Exec` to the executable's absolute path. This launcher was
tested under headless Sway, not the GNOME app menu.

## First run

- Quotio lives in the menu bar (macOS) or the system tray (Linux). Click its
  icon to see your quota. Open **Settings** from its menu.
- If Linux has no system tray, Quotio opens the Settings window instead.
  **Not tested yet:** whether the tray icon appears on a standard Ubuntu 24.04
  (GNOME) desktop.
- On macOS, if you hide the menu-bar icon, click Quotio in the Dock to open
  Settings.
- Quotio looks for existing sign-ins of supported tools and refreshes quota
  every 10 minutes. Change both in **Settings → General**.
- Add accounts in **Settings → Accounts**. If a provider rejects a key, Quotio
  says so and does not save the account.
- Linux trays show an icon only. Account pins and text next to the icon are
  macOS features. The active-account mark in an account row is not a tray pin.
- On macOS, Keychain may ask whether Quotio can use your saved accounts.
  Choose **Always Allow**. A one-time **Allow** is not enough for background
  refreshes.

## Install a newer Preview

The Preview never updates itself.

1. Download the newer Preview and check it as described under Install.
2. Choose **Quit Quotio** from its menu. Closing the window does not quit it.
3. Quit any CLI process using the same store, then back up your complete data
   folders and key (see [Where your data is](#where-your-data-is)).
4. Keep the previous download.
5. Replace only the app: drag the new app over the old one in Applications,
   or extract the new Linux archive separately and replace the installed copy.
   If you installed a launcher copy in `~/.local/bin`, update that copy too.
6. Start Quotio and check account names, paused state, preferences, populated
   history, and refresh with the saved credentials.

Never delete the data folders, even if Quotio does not start. Report the
problem instead.

## Known limits

- English only.
- No automatic updates, proxy, iPhone sharing or start at login.
- Preferences and menu-bar pins from the current Quotio app are not copied.
  Set them again in the Preview. The current app keeps its own settings.
- Accounts stored on a YubiKey (PIV) cannot be moved to the Preview.
- Only Apple Silicon Macs with macOS 15+ and Ubuntu 24.04 on Wayland are
  supported. Intel Macs, macOS 14, X11, other Linux distributions and Windows
  are not part of this Preview.
- On Linux, the key that unlocks your saved accounts is a file in your home
  folder. Quotio does not use the desktop keyring.

## Where your data is

### Linux

| What | Where |
| --- | --- |
| Settings and the key for your saved accounts | `~/.config/quotio/` (`host.toml`, `desktop.json`, `vault.key`) |
| Saved accounts and quota history | `~/.local/share/quotio/accounts/` |

Back up both folders together. Without `vault.key`, the saved accounts cannot
be opened. Preserve the complete `~/.local/share/quotio/` directory, including
related state outside `accounts/`.

If set, `XDG_CONFIG_HOME` and `XDG_DATA_HOME` replace `~/.config` and
`~/.local/share`. If you use `QUOTIO_VAULT_KEY_FILE` or
`QUOTIO_VAULT_KEY_FD`, preserve the external key through its secure backup
procedure. Keep backups private and preferably encrypted. Never attach keys,
vaults, or complete backups to a bug report.

### macOS

| What | Where |
| --- | --- |
| Saved accounts | Keychain, item `app.quotio.cli.accounts.v1` |
| Quota history and settings | `~/Library/Application Support/quotio/` |
| Preview preferences | `~/Library/Application Support/app.Quotio.Quotio/` |

The Preview shares saved accounts with the `quotio` command-line tool and with
Quotio 1.0 beta.

Copying Application Support alone does not preserve Keychain credentials.
Preserve the corresponding Keychain items with an authorized system backup.
A separate Preview bundle does not isolate the shared account store. Use a
disposable macOS user for synthetic acceptance.

## Go back to the current Quotio app

**Not tested yet** with this Preview.

1. Choose **Quit Quotio** in the Preview.
2. Open the current Quotio app. You can move the Preview to the Trash; this
   does not delete its data.

- **Quotio 0.x** keeps its own accounts and settings, which the Preview does
  not read or change. Accounts you added in the Preview do not appear there.
- **Quotio 1.0 beta** uses the same saved accounts as the Preview, so accounts
  you added in the Preview also appear there.

### Linux

If the new executable fails to launch, reinstall the verified candidate while
preserving the store. Do not delete data to repair a launch failure.

To go back to an earlier Preview, quit Quotio and preserve a separate complete
copy of the post-update data and key. Restore the earlier executable with its
matched pre-update data and key backup. Do not assume an older executable can
read a newer schema. Changes after that backup remain in the separate copy,
not in the restored store. To retry the newer Preview, restore its matching
post-update state before starting it.

## Acceptance and retained risks

The [Ubuntu acceptance record](../../specs/gpui-cutover/UBUNTU-PREVIEW-ACCEPTANCE.md#independent-exact-package-https-run-2026-12-28)
covers an exact `a6735cd` package in Ubuntu userspace with headless Sway and CPU
rendering. It does not cover a newer executable, GNOME, a real GPU, or macOS.
Windows remains experimental and unsupported. See [dependency triage](DEPENDENCY-TRIAGE.md)
for retained advisories. Passing functional acceptance is not a security waiver
or permission to distribute.
