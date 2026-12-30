#!/usr/bin/env python3
import argparse
import hashlib
import os
import plistlib
import shutil
import subprocess
import tarfile
import tempfile
import urllib.parse
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOVE_DOWNLOAD = "https://github.com/love2d/love/releases/download/{version}/{asset}"
APPIMAGETOOL_DOWNLOAD = "https://github.com/AppImage/AppImageKit/releases/download/continuous/appimagetool-x86_64.AppImage"
ASSET_SHA256 = {
    "linux": "65a673406431eff7167a15a032bf7a2e4ba50108e091eb7b176465831f9b5e00",
    "windows": "ba6e56be2685e53c817749c4a5007f51137136fe5a3ab64920508babc2e74369",
    "macos": "6795bb3a1656af6a2fdfe741e150787b481886d3a280327a261a3fdded586913",
}
APPIMAGETOOL_SHA256 = "b90f4a8b18967545fda78a445b27680a1642f1ef9488ced28b65398f2be7add2"


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def download(url, destination, expected_sha256):
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists() and sha256(destination) == expected_sha256:
        return
    parts = urllib.parse.urlparse(url).path.strip("/").split("/")
    repository = "/".join(parts[:2])
    tag = parts[4]
    asset = "/".join(parts[5:])
    subprocess.run(
        ["gh", "release", "download", tag, "--repo", repository, "--pattern", asset, "--output", str(destination)],
        check=True,
    )
    actual = sha256(destination)
    if actual != expected_sha256:
        raise RuntimeError(f"SHA-256 mismatch for {url}: expected {expected_sha256}, got {actual}")


def create_love(output):
    files = [ROOT / "main.lua", ROOT / "conf.lua", ROOT / "README.md"]
    files.extend(sorted((ROOT / "assets").rglob("*")))
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
        for path in files:
            if path.is_file():
                archive.write(path, path.relative_to(ROOT).as_posix())


def source_files(output):
    result = subprocess.check_output(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard", "-z"],
        cwd=ROOT,
    )
    output = output.resolve()
    files = []
    for raw in result.decode().split("\0"):
        if not raw:
            continue
        path = ROOT / raw
        resolved = path.resolve()
        if raw.startswith((".git/", "dist/", "build/", ".cache/")):
            continue
        if "__pycache__" in raw or raw.endswith(".pyc"):
            continue
        if resolved == output or output in resolved.parents:
            continue
        if path.is_file():
            files.append(path)
    return sorted(files)


def create_source_tarball(output):
    with tarfile.open(output, "w:gz") as archive:
        for path in source_files(output.parent):
            archive.add(path, arcname="tetris-love2d/" + path.relative_to(ROOT).as_posix(), recursive=False)


def extract_zip(archive, destination):
    destination.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as handle:
        handle.extractall(destination)


def zip_directory(directory, output, top_level):
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
        for path in sorted(directory.rglob("*")):
            if path.is_file():
                archive.write(path, (Path(top_level) / path.relative_to(directory)).as_posix())


def build_windows(work, love_file, output):
    asset = f"love-{LOVE_VERSION}-win64.zip"
    archive = work / "windows.zip"
    download(LOVE_DOWNLOAD.format(version=LOVE_VERSION, asset=asset), archive, ASSET_SHA256["windows"])
    extract_zip(archive, work / "windows")
    love_exe = next((work / "windows").rglob("love.exe"))
    runtime = love_exe.parent
    fused = runtime / "tetris.exe"
    with love_exe.open("rb") as source, fused.open("wb") as destination:
        shutil.copyfileobj(source, destination)
        with love_file.open("rb") as game:
            shutil.copyfileobj(game, destination)
    love_exe.unlink()
    lovec = runtime / "lovec.exe"
    if lovec.exists():
        lovec.unlink()
    zip_directory(runtime, output, "tetris-windows-x86_64")


def build_macos(work, love_file, output):
    asset = f"love-{LOVE_VERSION}-macos.zip"
    archive = work / "macos.zip"
    download(LOVE_DOWNLOAD.format(version=LOVE_VERSION, asset=asset), archive, ASSET_SHA256["macos"])
    extract_zip(archive, work / "macos")
    app = next(path for path in (work / "macos").rglob("love.app") if path.is_dir())
    shutil.copy2(love_file, app / "Contents" / "Resources" / "tetris.love")
    plist_path = app / "Contents" / "Info.plist"
    with plist_path.open("rb") as handle:
        plist = plistlib.load(handle)
    plist["CFBundleName"] = "Tetris"
    plist["CFBundleDisplayName"] = "Tetris"
    plist["CFBundleIdentifier"] = "com.dinxium.tetris"
    with plist_path.open("wb") as handle:
        plistlib.dump(plist, handle)
    renamed = app.with_name("Tetris.app")
    app.rename(renamed)
    zip_directory(renamed, output, "Tetris.app")


def extract_appimage(appimage, work):
    work.mkdir(parents=True, exist_ok=True)
    appimage.chmod(appimage.stat().st_mode | 0o111)
    subprocess.run(
        [str(appimage), "--appimage-extract"],
        cwd=work,
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    return work / "squashfs-root"


def build_linux(work, love_file, output):
    asset = f"love-{LOVE_VERSION}-x86_64.AppImage"
    appimage = work / "love.AppImage"
    download(LOVE_DOWNLOAD.format(version=LOVE_VERSION, asset=asset), appimage, ASSET_SHA256["linux"])
    app_dir = extract_appimage(appimage, work / "linux")
    shutil.copy2(love_file, app_dir / "tetris.love")
    apprun = app_dir / "AppRun"
    content = apprun.read_text()
    updated = content.replace('#FUSE_PATH="$APPDIR/my_game.love"', 'FUSE_PATH="$APPDIR/tetris.love"')
    if updated == content:
        raise RuntimeError("Could not configure AppRun for the fused game")
    apprun.write_text(updated)
    tool = work / "appimagetool.AppImage"
    download(APPIMAGETOOL_DOWNLOAD, tool, APPIMAGETOOL_SHA256)
    tool_dir = extract_appimage(tool, work / "appimagetool")
    tool_run = tool_dir / "AppRun"
    tool_run.chmod(tool_run.stat().st_mode | 0o111)
    env = os.environ.copy()
    env["ARCH"] = "x86_64"
    if output.exists():
        output.unlink()
    subprocess.run(
        [str(tool_run), "--no-appstream", str(app_dir), str(output)],
        cwd=work / "linux",
        env=env,
        check=True,
    )
    output.chmod(output.stat().st_mode | 0o111)


def write_checksums(output):
    lines = []
    for path in sorted(output.iterdir()):
        if path.is_file() and path.name != "SHA256SUMS":
            lines.append(f"{sha256(path)}  {path.name}")
    (output / "SHA256SUMS").write_text("\n".join(lines) + "\n")


def main():
    global LOVE_VERSION
    parser = argparse.ArgumentParser()
    parser.add_argument("--love-version", default="11.5")
    parser.add_argument("--output", default="dist")
    args = parser.parse_args()
    LOVE_VERSION = args.love_version
    output = Path(args.output).resolve()
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="tetris-release-") as temporary:
        work = Path(temporary)
        love_file = output / "tetris.love"
        create_love(love_file)
        create_source_tarball(output / "tetris-source.tar.gz")
        build_windows(work, love_file, output / "tetris-windows-x86_64.zip")
        build_macos(work, love_file, output / "tetris-macos-universal.zip")
        build_linux(work, love_file, output / "tetris-linux-x86_64.AppImage")
    write_checksums(output)
    for path in sorted(output.iterdir()):
        if path.is_file():
            print(path.name)


if __name__ == "__main__":
    main()
