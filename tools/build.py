#!/usr/bin/env python3
"""Build the PortMaster package. Needs Python 3.8+ and nothing else.

Usage: python3 tools/build.py [--author NAME]

Creates in dist/:
  pleineffet.love        the game alone (runs with LÖVE 11.5 on a computer)
  pleineffet.zip         the PortMaster package, laid out as PortMaster installs it
  submission/ports/...   the folder to copy into a fork of PortMaster-New
"""
import argparse
import json
import re
import shutil
import struct
import sys
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NAME = "pleineffet"
SCRIPT = "Plein Effet.sh"
PORT = ROOT / "ports" / NAME
DIST = ROOT / "dist"
STAMP = (2026, 1, 1, 0, 0, 0)  # fixed date: the same sources give the same zip


def fail(message):
    sys.exit(f"error: {message}")


def add(archive, name, data, mode=0o644):
    info = zipfile.ZipInfo(name, STAMP)
    info.compress_type = zipfile.ZIP_DEFLATED
    info.create_system = 3  # Unix, so that the file mode is kept
    info.external_attr = (0o100000 | mode) << 16
    archive.writestr(info, data, compresslevel=9)


def zip_files(path, files):
    with zipfile.ZipFile(path, "w") as archive:
        for name in sorted(files):
            add(archive, name, files[name], 0o755 if name.endswith(".sh") else 0o644)


def check(folder):
    """Check the PortMaster packaging rules that a script can verify."""
    port = json.loads((folder / "port.json").read_text("utf-8"))
    if port["name"] != f"{NAME}.zip" or port["items"] != [SCRIPT, NAME]:
        fail("port.json: 'name' or 'items' does not match the files")
    # PortMaster provides LÖVE 11.5 for these two architectures only.
    if set(port["attr"]["arch"]) - {"aarch64", "x86_64"}:
        fail("port.json: PortMaster has no LÖVE 11.5 for this architecture")
    if not re.fullmatch(r"[a-z0-9][a-z0-9._]*", NAME):
        fail("bad port name")
    game = ET.parse(folder / "gameinfo.xml").getroot().find("game")
    if game.findtext("path") != f"./{SCRIPT}":
        fail("gameinfo.xml: wrong <path>")
    for image in ("screenshot.png", "cover.png"):
        data = (folder / image).read_bytes()
        if data[:8] != b"\x89PNG\r\n\x1a\n" or struct.unpack(">II", data[16:24]) != (640, 480):
            fail(f"{image} must be a 640x480 PNG")
        if len(data) > 100 * 1024:
            fail(f"{image} is larger than 100 KB")
    for path in folder.rglob("*"):
        if path.is_symlink():
            fail(f"symbolic link: {path}")
        if path.suffix in (".sh", ".json", ".xml", ".md") and b"\r" in path.read_bytes():
            fail(f"Windows line endings: {path}")


def read_language(path):
    """Read a language file: {key: text}. Same rules as src/lang.lua."""
    try:
        text = path.read_text("utf-8-sig")
    except UnicodeDecodeError:
        fail(f"{path.name} is not saved as UTF-8")
    texts = {}
    for number, line in enumerate(text.splitlines(), 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        match = re.fullmatch(r"\s*(\w+)\s*=\s*(.*?)\s*", line, re.ASCII)
        if not match:
            fail(f"{path.name}, line {number}: expected 'name = text'")
        if match[1] in texts:
            fail(f"{path.name}, line {number}: '{match[1]}' appears twice")
        texts[match[1]] = match[2]
    return texts


def check_languages():
    """Compare every language file with the English one. Returns the files."""
    paths = sorted((ROOT / "src").glob("lang-*.txt"))
    english = read_language(ROOT / "src" / "lang-en.txt")
    for path in paths:
        texts = read_language(path)
        font = texts.pop("font", None)
        if font and not (ROOT / "src" / font).is_file():
            fail(f"{path.name}: the font {font} is not in src/")
        for key, text in texts.items():
            if key not in english:
                fail(f"{path.name}: unknown name '{key}'")
            if set(re.findall(r"{\w+}", text)) != set(re.findall(r"{\w+}", english[key])):
                fail(f"{path.name}: '{key}' must keep the same {{words}} as in English")
        missing = [key for key in english if not texts.get(key)]
        if missing:
            print(f"warning: {path.name}: shown in English: {', '.join(missing)}")
    return paths


def main():
    parser = argparse.ArgumentParser(description="Build the PortMaster package")
    parser.add_argument("--author", default="Plein Effet authors",
                        help="name written in port.json and gameinfo.xml")
    author = parser.parse_args().author
    if not re.fullmatch(r"[\w .\-]+", author):
        fail("the author name may only hold letters, digits, spaces, '.', '-' and '_'")

    shutil.rmtree(DIST, ignore_errors=True)
    DIST.mkdir()

    languages = check_languages()

    # 1. The game: a .love file is a plain zip of the sources.
    love = DIST / f"{NAME}.love"
    zip_files(love, {p.relative_to(ROOT / "src").as_posix(): p.read_bytes()
                     for p in (ROOT / "src").rglob("*") if p.is_file()})

    # 2. The submission folder, in the layout of the PortMaster-New repository.
    folder = DIST / "submission" / "ports" / NAME
    shutil.copytree(PORT, folder)
    shutil.copy(love, folder / NAME / love.name)
    for path in languages:  # beside the game, where players can edit them
        shutil.copy(path, folder / NAME / path.name)
    shutil.copy(ROOT / "LICENSE", folder / NAME / "licenses" / f"LICENSE.{NAME}.txt")
    for name in ("port.json", "gameinfo.xml"):
        path = folder / name
        path.write_bytes(path.read_bytes().replace(b"@AUTHOR@", author.encode()))
    check(folder)

    # 3. The installable zip: PortMaster keeps the metadata inside the port folder.
    files = {}
    for path in folder.rglob("*"):
        if not path.is_file():
            continue
        name = path.relative_to(folder).as_posix()
        if name == "README.md":
            name = f"{NAME}/{NAME}.md"
        elif "/" not in name and name != SCRIPT:
            name = f"{NAME}/{name}"
        files[name] = path.read_bytes()
    zip_files(DIST / f"{NAME}.zip", files)

    for path in (love, DIST / f"{NAME}.zip"):
        print(f"{path.relative_to(ROOT)}  {path.stat().st_size / 1024:.0f} KB")


if __name__ == "__main__":
    main()
