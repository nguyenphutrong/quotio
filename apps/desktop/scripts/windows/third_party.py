"""Write UTF-8 notices from the cached, locked Windows dependency tree."""

import argparse
import os
from pathlib import Path
import re
import subprocess
import tomllib


APP = Path(__file__).resolve().parents[2]
TARGET = "x86_64-pc-windows-msvc"
REGISTRY = Path(os.environ.get("CARGO_HOME", Path.home() / ".cargo")) / "registry" / "src"
NOTICE = re.compile(r"^(?:licen[cs]es?|copying|copyright|notice|unlicense)(?:$|[._-])", re.I)


def crates():
    """Use the active target graph, not every platform and dev tool in Cargo.lock."""
    tree = subprocess.check_output(
        ["cargo", "tree", "--locked", "--offline", "--target", TARGET,
         "--edges", "normal", "--prefix", "none", "--format", "{p}"],
        cwd=APP, encoding="utf-8",
    )
    packages = tomllib.loads((APP / "Cargo.lock").read_text(encoding="utf-8"))["package"]
    sources = {(p["name"], p["version"]): p.get("source") for p in packages}
    roots = sorted(REGISTRY.glob("index.crates.io-*"))
    result = {}
    for line in tree.splitlines():
        name, version, *_ = line.split()
        key = (name, version.removeprefix("v"))
        source = sources[key]
        if not source or key in result:  # local applications, or a repeated dependency
            continue
        if source != "registry+https://github.com/rust-lang/crates.io-index":
            raise ValueError(f"Unsupported dependency source for {key}: {source}")
        for root in roots:
            path = root / f"{name}-{key[1]}"
            if (path / "Cargo.toml").is_file():
                result[key] = path
                break
        else:
            raise FileNotFoundError(f"Build the Windows target first. Missing {key} in {REGISTRY}")
    return result


def notices(path):
    # Include nested notices, e.g. ring's bundled sources and Unicode tables.
    for folder, _, files in os.walk(path):
        for name in files:
            if NOTICE.match(name) and not name.lower().endswith(".svg"):
                yield Path(folder) / name


def generate(output):
    deps = crates()
    # Some published crates declare SPDX terms but omit a standalone file.
    # Reuse the unpersonalized texts shipped by the locked anyhow dependency.
    standard = next(path for (name, _), path in deps.items() if name == "anyhow")
    lines = [
        "Quotio Desktop | Rust dependency notices",
        f"{TARGET} | {len(deps)} third-party packages",
        "",
        "The Source links provide the exact published source archives.",
        "References in brackets point to shared texts reproduced at the end.",
        "License expressions are from the packages' Cargo manifests.",
        "",
    ]
    texts = {}
    missing = []
    for (name, version), path in sorted(deps.items()):
        meta = tomllib.loads((path / "Cargo.toml").read_text(encoding="utf-8"))["package"]
        license_id = meta.get("license") or meta["license-file"]
        lines.extend([
            f"{name} {version} | {license_id}",
            f"  Source: https://crates.io/api/v1/crates/{name}/{version}/download",
        ])
        files = {p.relative_to(path).as_posix(): p for p in notices(path)}
        if "license-file" in meta:
            key = meta["license-file"]
            files[key] = path / key
        if not files:
            missing.append(name)
            if meta.get("authors"):
                lines.append("  Authors: " + ", ".join(meta["authors"]))
            if "Apache-2.0" in license_id and " AND " not in license_id:
                files["Standard Apache-2.0 terms"] = standard / "LICENSE-APACHE"
            elif license_id == "MIT":
                files["Standard MIT terms"] = standard / "LICENSE-MIT"
            else:
                raise ValueError(f"Missing license text for {name} {version}: {license_id}")
        for label, file in sorted(files.items()):
            text = file.read_text(encoding="utf-8-sig").strip()
            if not text:
                raise ValueError(f"Empty notice: {file}")
            index = texts.setdefault(text, len(texts) + 1)
            lines.append(f"  [{index}] {label}")
        lines.append("")
    lines.append("LICENSES AND NOTICES")
    for text, index in texts.items():
        lines.extend(["", f"[{index}]", "-" * 72, text, ""])
    output.write_text("\n".join(lines), encoding="utf-8", newline="\r\n")
    print(f"{len(deps)} crates, {len(texts)} unique texts, {len(missing)} using standard terms.")
    if missing:
        print("Review crates without standalone license files: " + ", ".join(missing))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    generate(parser.parse_args().output)
