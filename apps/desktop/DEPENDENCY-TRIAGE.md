# Desktop Preview dependency advisory triage

This triage describes `Cargo.lock` at source commit
`a6735cd17ac3bfc9d2fdbfca6ae80e0d9298a7e3`. It does not waive advisories or
change the acceptance candidate. The initial OSV scan reported 21 advisory IDs
across the 12 requested packages. The final scan on 2026-12-28 reports 22 IDs
across 13 packages, including `zbus` below. Two IDs describe the same `glib`
issue, so this is not 22 independent vulnerabilities.

Ten packages have maintenance notices. `glib` has an unsound iterator,
`heapless` has nine memory-safety or concurrency advisories, and `zbus` has a
denial-of-service vulnerability. An informational `unsound` label does not
make undefined behavior harmless.

## Scope and evidence

Run the following commands in a checkout of `a6735cd` to inspect its locked
Preview graph. Newer source already contains the heapless patch. Repeat the
tree command for `aarch64-apple-darwin` and `x86_64-pc-windows-msvc`:

```sh
python3 apps/cli/scripts/check-advisories.py --lockfile apps/desktop/Cargo.lock
cargo +stable tree --manifest-path apps/desktop/Cargo.toml --locked \
  --features preview --target x86_64-unknown-linux-gnu -i heapless@0.9.3
```

The advisory command is expected to exit 1 for this lockfile. Do not call that
a clean security check. Advisory metadata below comes from the linked OSV
records, fetched during this review. Target-specific trees and source reads
establish static dependency and call paths, not runtime exploitability proofs.
No exploit was attempted.

In the tables, **GPUI** means the pinned `gpui-kit 0.7.3` family, including
`gpui-base`, `gpui-component`, and `gpui-pre 0.3.9`. **Inactive** means absent
from all three individual target trees above. `--target all` combines mutually
exclusive target dependencies and can show paths that no native build selects.

## Package dispositions

| Locked package | Advisory and type | Dependency path and actual reach | Update disposition |
| --- | --- | --- | --- |
| `chrono 0.4.45` | [RUSTSEC-2026-0543](https://osv.dev/vulnerability/RUSTSEC-2026-0543), unmaintained | Direct desktop dependency and GPUI dependency. `store.rs::offset` uses the local timezone during normal display. The updater also uses it, but automatic updates are off in Preview. | No fixed chrono release in the advisory. Our calls can migrate to a maintained timezone API, but that alone leaves GPUI's dependency. A complete removal needs GPUI migration too. |
| `glib 0.18.5` | [RUSTSEC-2024-0429](https://osv.dev/vulnerability/RUSTSEC-2024-0429), alias [GHSA-wrw7-89jp-8q8g](https://osv.dev/vulnerability/GHSA-wrw7-89jp-8q8g), unsound `VariantStrIter` | Inactive. The union tree shows `tray-icon → libappindicator/muda → gtk 0.18 → glib`, but Quotio enables `tray-icon` only on macOS and Windows; its GTK dependencies require Linux. Linux uses `ksni` instead. No active Preview path to the affected iterator was found. | Fixed in `glib >=0.20`, which is outside GTK 0.18's compatible range. A lock-only update cannot replace that API family. Upgrade the owning tray/GTK stack if it becomes active. This is not a reason to introduce GTK into Linux. |
| `heapless 0.9.3` | [RUSTSEC-2026-0574](https://osv.dev/vulnerability/RUSTSEC-2026-0574) through [RUSTSEC-2026-0582](https://osv.dev/vulnerability/RUSTSEC-2026-0582), nine unsoundness notices | `GPUI → gpui-pre/gpui-pre-sum-tree → heapless`. Active on all three native targets. Source uses `Vec`, including owned iteration in the sum tree. A panicking element destructor reaching the affected iterator is not ruled out by this review. Other affected collections were not found in those direct callers. | All nine records name `0.9.4` as fixed. GPUI requests `^0.9.2`; a dry-run update to `0.9.4` resolves without an upstream change. Rust requirement is 1.88. Prioritize a separately rebuilt and tested candidate using that patch. The exact `a6735cd` package reviewed here still contains `0.9.3`. |
| `instant 0.1.13` | [RUSTSEC-2024-0384](https://osv.dev/vulnerability/RUSTSEC-2024-0384), unmaintained | `GPUI → gpui-base/gpui-component → instant`. Active UI timing: input cursor blink, hover, scrollbars, and progress. | No fixed release. Upstream must replace it with `web-time` or platform timing APIs. A direct unused dependency would not remove this edge. |
| `paste 1.0.15` | [RUSTSEC-2024-0436](https://osv.dev/vulnerability/RUSTSEC-2024-0436), unmaintained | Build-time macro through `gpui-component` theme generation and `GPUI → image → exr → pulp`. It executes during compilation, not as an independent runtime parser. | No fixed paste release. Owning crates must switch to a maintained macro implementation such as `pastey`. Not a lock-only version bump. |
| `proc-macro-error 1.0.4` | [RUSTSEC-2024-0370](https://osv.dev/vulnerability/RUSTSEC-2024-0370), unmaintained | Inactive. Union paths include `glib-macros → glib` and `gtk3-macros → gtk` in the inactive GTK tray stack. | No fixed release. Removing the edge requires the owning macros/GTK stack to migrate. No active Preview runtime path. |
| `rustls-pemfile 2.2.0` | [RUSTSEC-2025-0134](https://osv.dev/vulnerability/RUSTSEC-2025-0134), unmaintained | Inactive. Union path: `gpui-kit-assets → gpui-pre-reqwest 0.12.15 → rustls-pemfile`. That assets dependency is gated to the WASM target family. Native desktop `reqwest 0.12.28` does not select it in these trees. | No fixed release. The owning WASM HTTP crate must use `rustls-pki-types::pem` or otherwise remove the edge. No native Preview change is needed to avoid executing this package. |
| `rustybuzz 0.20.1` | [RUSTSEC-2026-0206](https://osv.dev/vulnerability/RUSTSEC-2026-0206), unmaintained | `GPUI → usvg 0.46 → rustybuzz`. Selected in native builds for SVG text shaping. The app renders embedded SVGs; this review did not prove that their text-shaping branch executes. | No fixed rustybuzz release. Upgrade the owning SVG/text stack to a maintained shaper such as `harfrust`. Requires upstream dependency work, not a Quotio lock-only bump. |
| `ttf-parser 0.25.1` | [RUSTSEC-2026-0192](https://osv.dev/vulnerability/RUSTSEC-2026-0192), unmaintained | GPUI's SVG renderer calls `ttf_parser::Face::parse`; other paths include `usvg`, `rustybuzz`, `fontdb`, and Linux `cosmic-text`. Font parsing is part of the shipped rendering stack. | No fixed ttf-parser release. Move the owning font/SVG crates to a maintained parser such as `skrifa`. Removing an app-level import would not remove these transitive paths. |
| `zbus_names 4.3.5` | [RUSTSEC-2026-0371](https://osv.dev/vulnerability/RUSTSEC-2026-0371), unmaintained standalone crate | Linux D-Bus stack through `zbus 5.19`, `ksni`, GPUI portals, accessibility, notifications, and keyring integration. The packaged run actually registers an SNI tray over this stack. | Merged into `zbus 6::names`. Requires coordinated major-version migration in `ksni` and GPUI's D-Bus dependents. Not fixed by adding a second `zbus 6` dependency to Quotio. |
| `zvariant 5.15.1` | [RUSTSEC-2026-0370](https://osv.dev/vulnerability/RUSTSEC-2026-0370), unmaintained standalone crate | Linux runtime D-Bus wire encoding through `zbus`, `ksni`, `ashpd`, `oo7`, and AT-SPI. Also used by their build-time macros. Tray behavior exercises runtime D-Bus, though no coverage claim is made for every serializer branch. | Merged into `zbus 6::wire`. Upgrade the owning dependents together. Some GVariant consumers instead need `zgvariant`. |
| `zvariant_derive 5.15.1` | [RUSTSEC-2026-0372](https://osv.dev/vulnerability/RUSTSEC-2026-0372), unmaintained standalone crate | Build-time derive macros in the same Linux `zvariant`/D-Bus graph. No separate runtime procedural-macro execution. | Derives moved into `zbus 6`. Remove this edge as part of the same coordinated upstream migration. |

## The final scan also flags active zbus

`zbus 5.19.0` has [RUSTSEC-2026-0724](https://osv.dev/vulnerability/RUSTSEC-2026-0724),
alias GHSA-pw6x-mf6v-82h4, published on 2026-12-26. Unknown D-Bus header fields
or flags can stop a connection's reader. The process may keep its bus name
while no longer answering calls. The advisory names `6.9.0` as fixed and gives
the vector `CVSS:3.1/AV:L/AC:L/PR:L/UI:N/S:U/C:N/I:N/A:H`.

The Linux Preview selects this version through `ksni 0.3.6`, GPUI's `ashpd`,
accessibility, `oo7`, and notification dependencies. The Waybar acceptance
exercised the SNI/D-Bus connection. This establishes an active dependency,
not that a malformed message was delivered or the denial of service reproduced.
No such attack was attempted. Ubuntu's newer bus daemon is not a blanket
exemption: the advisory separately describes unknown flags before zbus 6.

The documentation base `d661e566` still locks `zbus 5.19.0`. This is a retained
vulnerability, not a maintenance notice resolved by the heapless patch. Moving to `6.9.0`
crosses a major version and requires the owning dependencies to migrate.
Adding zbus 6 beside the affected zbus 5 would not fix its callers. Resolve
this dependency migration or obtain an explicit, scoped risk decision before
claiming the Linux candidate is ready to distribute.

## Heapless advisory detail

All rows affect the locked `0.9.3` and name `0.9.4` as fixed. The direct GPUI
callers inspected use `heapless::Vec`, not the other collection types below.
Absence of a named call in those files is static evidence, not a formal proof
of unreachability across every feature or future caller.

| RUSTSEC ID | Affected operation | Assessment for current direct callers |
| --- | --- | --- |
| `2026-0574` | `sorted_linked_list::FindMutView::pop`, use after free | No direct sorted-list use found. |
| `2026-0575` | `spsc::Spsc::peek`, incorrect memory ordering | No direct SPSC use found. |
| `2026-0576` | `index_map::IndexMap::truncate`, memory corruption | No direct IndexMap use found. |
| `2026-0577` | Panicking element destructors in deque/history/map operations and `vec::IntoIter::drop` | GPUI does use Vec owned iteration. The required unwinding path was not proven absent. |
| `2026-0578` | `SortedLinkedList::zeroize`, invalid state | No direct sorted-list use found. |
| `2026-0579` | Full `Deque::try_from`, invalid state | No direct Deque use found. |
| `2026-0580` | Pool Treiber stack race | No direct pool use found. |
| `2026-0581` | `Deque::make_contiguous`, out-of-bounds write | No direct Deque use found. |
| `2026-0582` | `IndexMap::insert` at `u16::MAX` elements | No direct IndexMap use found. |

## The newer remote source already contains the heapless patch

After this exact-source acceptance run, the documentation was reconciled with
`origin/HEAD` at `d661e566e448744b7de3d533f3c6296f4b7c3419`. Its lockfile
already contains `heapless 0.9.4`, introduced by commit
[`b583d6d`](https://github.com/nguyenphutrong/quotio/commit/b583d6d95261fcf83b05ee8f83cb4167cdb07e01).
Do not apply the same patch again or distribute the older `a6735cd` package
on the strength of that source change. This run did not rebuild or accept a
package from the newer HEAD. It also contains a host error-contract fix, so
the new candidate needs its own affected-flow checks.

The update below was tested as a dry run against `a6735cd` before that remote
change was observed:

```sh
cargo +stable update --manifest-path apps/desktop/Cargo.toml \
  -p heapless --precise 0.9.4 --dry-run
```

That dry run succeeded during this review and did not write the lockfile.
Use the already-patched source for the next candidate. Verify the full CLI
and desktop default/Preview tests, rebuild the package, and rerun affected
acceptance against its new executable hash. Do not transfer this candidate's
package acceptance result to a changed lockfile automatically.

Keep the maintenance migrations separate from that patch. The maintenance
notices do not claim a specific exploit, but they do indicate that future fixes
may not arrive. Any decision to distribute with remaining notices must name
the retained packages and scope. No such approval is recorded by this file.
