# Build local desktop packages

Run these commands from the repository root. Use Python 3.11 or newer and the
Rust stable toolchain. The packager creates a new output directory and never
publishes a release, uploads a feed, or changes a tag.

## Prepare the core Preview candidate

Use `--preview` to build with the `preview` Cargo feature. This candidate exposes
accounts, quota, refresh, history, and local preferences in English. It hides
proxy, iPhone sharing, launch-at-login, and self-update controls. Saved proxy or
sharing preferences do not start those services. It does not import Swift
preferences or pins. Existing GPUI preferences are retained; this is not a data
reset or an isolated vault.

The acceptance targets are Apple Silicon on macOS 15 or newer, Ubuntu 24.04
x86_64 on Wayland, and Windows 11 x86_64. Intel, macOS 14, Linux X11, other
distributions, Windows ARM, and PIV migration are outside this Preview's scope.
The universal Mac packager still includes an Intel slice and targets macOS 14
at the binary level; that does not extend the supported Preview matrix.

```sh
python3 apps/desktop/scripts/package.py --preview \
  --target x86_64-unknown-linux-gnu --output dist/preview-linux
```

On Windows, use `--target x86_64-pc-windows-msvc`. On a Mac, use:

```sh
python3 apps/desktop/scripts/package.py --preview \
  --target universal-apple-darwin --output dist/preview-macos \
  --build-number 1 --sign-identity 'Developer ID Application: YOUR IDENTITY'
```

Core Preview bundles contain no Sparkle framework, update feed, or update key.
Do not supply those options. The default separate bundle ID and URL scheme are
required; do not replace the installed Swift app. Developer ID Preview builds
still use the shared account vault, as described below. `--binary` accepts only
a matching executable whose `--version` reports `quotio-desktop 0.1.0 preview`
(with the selected version). `--version` does not start the host or UI.

Updates are manual: quit Quotio, retain the previous package and a backup of
the data, and replace only the app with the verified newer Preview. Do not run
two versions against the same store. Test the manual upgrade and recovery path
with synthetic populated data before distribution; do not assume an older
binary can read a newer database schema. Never delete the data directory to
recover an app launch failure.

Packaging is not acceptance or publishing. Before distributing, verify core
flows, credential errors, accounts and populated-history persistence, and
manual upgrade/recovery on each target above. macOS also needs authorized
notarization and quarantine first-launch checks. Keep bridge89 available with
migration instructions. Swift remains the default download until a separate
cutover approval.

## Package Linux or Windows

Build on the target OS. On Linux, install the development libraries listed in
`.github/workflows/desktop-release.yml` first.

```sh
python3 apps/desktop/scripts/package.py \
  --target x86_64-unknown-linux-gnu --output dist/linux
```

On Windows, use an MSVC Rust toolchain and run:

```sh
python apps/desktop/scripts/package.py --target x86_64-pc-windows-msvc --output dist/windows
```

Each directory contains the raw updater executable, a portable archive, and a
platform-specific SHA256 manifest. The archive includes the icon, license, and
installation notes. Linux also includes a desktop entry. To package an existing
release executable, add `--binary PATH`.

The Linux package targets x64 Ubuntu 24.04 or a compatible system with glibc
2.39 or newer. It needs Vulkan, a working GPU driver, X11 or Wayland,
fontconfig, FreeType, and xkbcommon. It is not an AppImage or a Flatpak.

The Windows x64 ZIP is portable, not an installer. It has no Authenticode
signature and may trigger SmartScreen. Ed25519 updater signatures do not
replace Authenticode signatures. The in-app updater needs write access beside
the executable.

### Build a Windows x64 installer

For a per-user installer with an English or Simplified Chinese wizard, use the
Windows packaging script from the repository root. It requires Python 3.11+
with Pillow, Rust stable MSVC, Visual Studio C++ Build Tools, the Windows SDK,
Inno Setup 6.7.3 and its Simplified Chinese translation. See the
[Windows build guide](scripts/windows/BUILD-Windows.md) for a PowerShell
example with pinned downloads and checksums.

```powershell
python apps/desktop/scripts/windows/release.py --iscc "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" --chinese ".\ChineseSimplified.isl" --output dist/windows-x64
```

Choose a new output directory. The script builds the full desktop app with
the locked dependencies and produces an unsigned installer, a portable ZIP
and SHA256SUMS.txt. Both packages include the required MSVC runtime files and
license notices. The installer adds a Start menu entry, an optional desktop
shortcut and an uninstaller. It leaves account data and preferences in place.
This produces a local, full desktop build, not the restricted core Preview. It
does not publish a release, change the signed update channel or imply release
acceptance. Follow the verification steps below before distributing packages.

## Package a universal macOS preview

Use a Mac with Xcode command-line tools and both Rust targets installed:

```sh
rustup target add aarch64-apple-darwin x86_64-apple-darwin
```

Obtain and verify Sparkle 2.8.1 separately. Pass its universal
`Sparkle.framework` directory explicitly. The packager does not download it.
Supply a public Ed25519 key whose private key can sign your update archives.
Do not put a private key in a command, repository, or log.

```sh
python3 apps/desktop/scripts/package.py \
  --target universal-apple-darwin --output dist/macos-preview \
  --sparkle-framework /path/to/Sparkle.framework \
  --feed-url https://example.invalid/preview-appcast.xml \
  --public-key "$SPARKLE_PUBLIC_KEY" --build-number 1 \
  --sign-identity 'Developer ID Application: YOUR IDENTITY'
```

Replace the example feed with your test feed before running the app. The
packager builds both architectures with a macOS 14.0 deployment target. It
checks both executable slices and all bundled Mach-O architectures, creates
the app and icon, signs nested components before the outer bundle, and creates
ZIP and DMG files.

Without `--sign-identity`, the app receives an ad-hoc signature for local
development. That build is not suitable for distribution or shared-vault
Keychain testing.

The default bundle is `app.bytrong.quotio.preview`, named
`Quotio Desktop Preview`, with the `quotio-gpui-preview` URL scheme. A preview
bundle ID does **not** isolate data. Developer ID builds use the
`dev.quotio.cli` code-signing identifier and can access the standalone CLI's
shared vault. Do not launch a preview against a real user's account data as a
synthetic test. Disposable-Keychain probes require the separate fail-closed
test hooks described in `specs/gpui-cutover/TECH.md`.

For a loopback HTTP test feed, use a bundle ID ending in `.preview` and add
`--allow-local-feed`. Other feeds must use HTTPS. Use `--update-channel beta`
to allow Sparkle's beta channel. The production beta bundle ID requires that
option. A future replacement of an installed Swift app must keep its bundle
ID and update channel and use a build number greater than the installed build.
Do not change production bundle IDs or feeds just to run this preview.

## Notarize an authorized test bundle

Only submit to Apple when authorized. Add either `--notary-profile PROFILE`
for an existing `notarytool` profile or `--notarize-asc` for an existing ASC
connection. Both require Developer ID signing. The packager submits the ZIP,
staples the app, recreates the ZIP, then submits and staples the DMG. It checks
the resulting tickets and Gatekeeper policy. A failure stops packaging.

Submission does not publish the package. Keep the returned submission IDs and
logs. Test a fresh extracted or Finder-copied app with quarantine intact.
Packaging checks do not prove that first launch or an update succeeds.

## Verify before distributing

For macOS, test Sparkle's whole-bundle update and relaunch with signed A and B
builds. Check automatic updates on and off, the beta channel, and rejection of
a bad update signature. Verify the copied app's signature, notarization ticket,
and Gatekeeper result. Run migration with disposable synthetic data and verify
that source data remains unchanged.

For Linux and Windows, extract the archive on a clean native system and run
the executable. Check dependencies, tray behavior, restart, and signed updates.
The release workflow builds portable archives but does not prove these runtime
behaviors. Manual dispatch of that workflow publishes a prerelease. Do not use
dispatch as a packaging-only test.

The macOS appcast still needs separately generated Sparkle archive signatures.
Linux and Windows release assets need the existing Ed25519 release-signing
step. SHA256 manifests alone do not authenticate an update.
