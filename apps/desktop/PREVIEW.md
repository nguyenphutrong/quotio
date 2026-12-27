# Quotio Desktop Preview

The Preview is the new Quotio desktop app. It is in English and you update it
by hand. It runs on:

- Apple Silicon Macs with macOS 15 or newer
- Ubuntu 24.04 (x86_64) with a Wayland session

The current Quotio Mac app stays the main download. Installing the Preview does
not replace or change it.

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

Optional, not tested yet: to start Quotio from the app menu, copy
`quotio-desktop` to `~/.local/bin`, `app.quotio.Quotio.png` to
`~/.local/share/icons/hicolor/512x512/apps`, and `app.quotio.Quotio.desktop`
to `~/.local/share/applications`.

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
- On macOS, Keychain may ask whether Quotio can use your saved accounts.
  Choose **Always Allow**. A one-time **Allow** is not enough for background
  refreshes.

## Install a newer Preview

The Preview never updates itself.

1. Download the newer Preview and check it as described under Install.
2. Choose **Quit Quotio** from its menu. Closing the window does not quit it.
3. Back up your data folders (see [Where your data is](#where-your-data-is)).
4. Keep the previous download.
5. Replace only the app: drag the new app over the old one in Applications,
   or unpack the new Linux archive in place of the old folder.
6. Start Quotio and check your accounts and history.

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
be opened.

### macOS

| What | Where |
| --- | --- |
| Saved accounts | Keychain, item `app.quotio.cli.accounts.v1` |
| Quota history and settings | `~/Library/Application Support/quotio/` |
| Preview preferences | `~/Library/Application Support/app.Quotio.Quotio/` |

The Preview shares saved accounts with the `quotio` command-line tool and with
Quotio 1.0 beta.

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

There is no earlier Linux app. To go back to an earlier Preview, quit Quotio,
restore both data folders from the backup you made before updating, then start
the earlier Preview. Changes made after that backup are lost.
