"""Build the x64 desktop release, installer and portable archive on Windows."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
import zipfile

from PIL import Image

HERE = Path(__file__).resolve().parent
APP = HERE.parents[1]
ROOT = APP.parents[1]
VERSION = tomllib.loads((APP / "Cargo.toml").read_text("utf-8"))["package"]["version"]
TARGET = "x86_64-pc-windows-msvc"
PF86 = Path(os.environ["ProgramFiles(x86)"])
EXE = "quotio-desktop.exe"


def run(*args, cwd=APP):
    subprocess.run([str(a) for a in args], cwd=cwd, check=True)


def sha256(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def newest(root, pattern):
    return max(root.glob(pattern), key=lambda p: tuple(map(int, re.findall(r"\d+", str(p)))))


def make_resources(stage, target_dir):
    rc = newest(PF86 / "Windows Kits/10/bin", "10.*/x64/rc.exe")
    with Image.open(APP / "assets/app-icon.png") as image:
        image.convert("RGBA").save(stage / "quotio.ico",
            sizes=[(n, n) for n in (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)])
    numeric = VERSION.split("-")[0].replace(".", ",")
    (stage / "version.h").write_text(
        f'#define VERSION_TUPLE {numeric},0\n#define VERSION_STR "{VERSION}\\0"\n',
        encoding="ascii")
    shutil.copyfile(HERE / "quotio.rc", stage / "quotio.rc")
    run(rc, "/nologo", "/fo", "quotio.res", "quotio.rc", cwd=stage)
    # A changed icon or version must invalidate Cargo's final link step.
    resource = stage / "quotio.res"
    dest = target_dir / ("quotio-" + sha256(resource)[:16] + ".res")
    shutil.copyfile(resource, dest)
    return dest


def include_runtime(stage):
    where = PF86 / "Microsoft Visual Studio/Installer/vswhere.exe"
    vs = Path(subprocess.check_output([where, "-latest", "-products", "*", "-requires",
        "Microsoft.VisualStudio.Component.VC.Tools.x86.x64", "-property", "installationPath",
        "-utf8"], encoding="utf-8").strip())
    dumpbin = newest(vs / "VC/Tools/MSVC", "*/bin/Hostx64/x64/dumpbin.exe")
    imports = subprocess.check_output([dumpbin, "/nologo", "/dependents", stage / EXE])
    dlls = set(re.findall(rb"(?im)^\s*([\w.-]+\.dll)\s*$", imports))
    if not dlls:
        raise RuntimeError("Could not read the PE imports")
    print("Direct imports:", ", ".join(sorted(d.decode() for d in dlls)))
    # Ship the app-local MSVC redistributables actually needed, including
    # dependencies of those DLLs. Never copy DLLs out of System32.
    crt = re.compile(r"(?:vcruntime|msvcp|concrt)140\w*\.dll", re.I)
    pending = [d.decode().lower() for d in dlls if crt.fullmatch(d.decode())]
    while pending:
        name = pending.pop()
        if (stage / name).exists():
            continue
        source = newest(vs / "VC/Redist/MSVC", f"*/x64/Microsoft.VC*.CRT/{name}")
        shutil.copy2(source, stage / name)
        more = subprocess.check_output([dumpbin, "/nologo", "/dependents", source])
        pending.extend(d.decode().lower() for d in more.split() if crt.fullmatch(d.decode("ascii", "ignore")))


def package(options):
    if not re.fullmatch(r"\d+\.\d+\.\d+(?:-[a-zA-Z0-9.-]+)?", VERSION):
        raise ValueError("Unsupported Cargo version")
    out = options.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    compiler = options.iscc.resolve()
    chinese = (options.chinese or compiler.parent / "Languages/ChineseSimplified.isl").resolve()
    if not compiler.is_file() or not chinese.is_file():
        raise FileNotFoundError("Specify the Inno Setup compiler and ChineseSimplified.isl")
    target_dir = (APP / os.environ.get("CARGO_TARGET_DIR", "target")).resolve()
    target_dir.mkdir(parents=True, exist_ok=True)
    # Remap source locations in panic strings and debug information for distribution.
    flags = os.environ.get("CARGO_ENCODED_RUSTFLAGS", "")
    if not flags:
        flags = "\x1f".join(os.environ.get("RUSTFLAGS", "").split())
    cargo_home = Path(os.environ.get("CARGO_HOME", Path.home() / ".cargo")).resolve()
    remaps = [
        f"--remap-path-prefix={Path.home()}=/user",
        f"--remap-path-prefix={cargo_home}=/cargo",
        f"--remap-path-prefix={ROOT}=/quotio",
        f"--remap-path-prefix={target_dir}=/target",
    ]
    os.environ["CARGO_ENCODED_RUSTFLAGS"] = "\x1f".join(filter(None, [flags, *remaps]))
    stem = f"Quotio-{VERSION}-Windows-x64"
    with tempfile.TemporaryDirectory(dir=target_dir, prefix="setup-") as tmp:
        stage = Path(tmp)
        res = make_resources(stage, target_dir)
        run("cargo", "rustc", "--locked", "--release", "--target", TARGET,
            "--bin", "quotio-desktop", "--", "-C", f"link-arg={res}",
            "-C", "link-arg=/PDBALTPATH:%_PDB%")
        exe = stage / EXE
        shutil.copy2(target_dir / TARGET / "release" / EXE, exe)
        include_runtime(stage)
        actual = subprocess.check_output([exe, "--version"], encoding="utf-8").strip()
        if actual != "quotio-desktop " + VERSION:
            raise RuntimeError(f"Unexpected desktop version: {actual!r}")
        shutil.copyfile(ROOT / "LICENSE", stage / "LICENSE.txt")
        shutil.copyfile(APP / "assets/fonts/OFL.txt", stage / "Inter-OFL.txt")
        run(sys.executable, HERE / "third_party.py", stage / "THIRD-PARTY-NOTICES.txt")
        shutil.copyfile(HERE / "README-Windows.txt", stage / "README-Windows.txt")
        run(compiler, "/Q", f"/O{out}", f"/DPayload={stage}", f"/DAppVersion={VERSION}",
            f"/DFileVersion={VERSION.split('-')[0]}.0", f"/DChineseFile={chinese}",
            HERE / "quotio.iss")
        setup = out / (stem + "-Setup.exe")
        portable = out / (stem + "-Portable.zip")
        with zipfile.ZipFile(portable, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
            for f in sorted(stage.iterdir()):
                if f.suffix.lower() in {".exe", ".dll", ".txt"}:
                    z.write(f, f"Quotio/{f.name}")
        for file in (setup, portable):
            print(file, file.stat().st_size, "bytes")
        (out / "SHA256SUMS.txt").write_text(
            "".join(f"{sha256(f)}  {f.name}\n" for f in (setup, portable)),
            encoding="ascii", newline="\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True, help="New directory")
    parser.add_argument("--iscc", type=Path, default=PF86 / "Inno Setup 6/ISCC.exe")
    parser.add_argument("--chinese", type=Path, help="Official Simplified Chinese .isl")
    package(parser.parse_args())
