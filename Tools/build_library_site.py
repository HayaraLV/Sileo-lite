#!/usr/bin/env python3
"""Build the static GitHub Pages library and its Debian repository.

Packages are compiled from the checked-in tweak sources into the published
repository. Sileo-lite no longer bundles demo .deb files inside the app; the
repository is the single delivery path. TestFixtures contains deliberately
unsafe/invalid packages for verifier unit tests and is never published.
"""

from __future__ import annotations

import hashlib
import io
import json
import shutil
import subprocess
import sys
import tarfile
import tempfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
BASE_URL = "https://hayaralv.github.io/Sileo-lite"

# source folder, published filename prefix, category, short feature list
PACKAGES = [
    ("Gravity", "DemoGravity", "Visual", ["springboard", "physics", "tilt", "shake"]),
    ("Snow", "DemoSnow", "Visual", ["home-screen", "snow", "sliders"]),
    ("IconShapes", "DemoIconShapes", "Visual", ["home-screen", "icon-mask"]),
    ("SileoOrbit", "DemoSileoOrbit", "Visual", ["floating-icon", "core-animation", "sileo"]),
    ("AniTime", "DemoAniTime", "Visual", ["lock-screen", "clock", "characters", "gif"]),
    ("StatusClock", "DemoStatusClock", "Visual", ["status-bar", "clock", "format"]),
    ("StatusBarColors", "DemoStatusBarColors", "Visual", ["status-bar", "colors", "tint"]),
    ("IslandGlow", "DemoIslandGlow", "Visual", ["dynamic-island", "glow", "color"]),
    ("CyanideHideDock", "CyanideHideDock", "Visual", ["cyanide", "home-screen", "dock", "hide"]),
    ("CyanideDockColor", "CyanideDockColor", "Visual", ["cyanide", "home-screen", "dock", "color"]),
    ("CyanideHideSearchPill", "CyanideHideSearchPill", "Visual", ["cyanide", "home-screen", "search-pill", "legacy"]),
    ("CyanideFloatingIcons", "CyanideFloatingIcons", "Visual", ["cyanide", "home-screen", "icons", "animation"]),
    ("CyanideDumpViews", "CyanideDumpViews", "Utility", ["cyanide", "diagnostics", "view-dump"]),
]


def read_ar(data: bytes) -> dict[str, bytes]:
    if not data.startswith(b"!<arch>\n"):
        raise ValueError("not an ar archive")
    offset = 8
    entries: dict[str, bytes] = {}
    while offset + 60 <= len(data):
        header = data[offset:offset + 60]
        offset += 60
        name = header[:16].decode("utf8", "replace").strip()
        if name.endswith("/"):
            name = name[:-1]
        size = int(header[48:58].decode("ascii").strip())
        entries[name] = data[offset:offset + size]
        offset += size + (size % 2)
    return entries


def tar_file(archive: bytes, candidates: tuple[str, ...]) -> bytes:
    with tarfile.open(fileobj=io.BytesIO(archive)) as tar:
        for candidate in candidates:
            for member in tar.getmembers():
                if member.name.lstrip("./") == candidate:
                    stream = tar.extractfile(member)
                    if stream is not None:
                        return stream.read()
    raise ValueError("missing archive member: " + ", ".join(candidates))


def parse_control(text: str) -> dict[str, str]:
    fields: dict[str, str] = {}
    key = None
    for line in text.splitlines():
        if line.startswith((" ", "\t")):
            if key:
                fields[key] += "\n" + line.strip()
        elif ":" in line:
            key, value = line.split(":", 1)
            fields[key.strip().lower()] = value.strip()
    return fields


def inspect(path: Path) -> tuple[dict[str, str], dict]:
    entries = read_ar(path.read_bytes())
    control = parse_control(
        tar_file(entries["control.tar"], ("control", "control.tar/control")).decode("utf8")
    )
    manifest = json.loads(
        tar_file(entries["data.tar"], ("SileoLite/manifest.json",)).decode("utf8")
    )
    if manifest.get("id") != control.get("package"):
        raise ValueError(f"{path.name}: package id mismatch")
    if manifest.get("version") != control.get("version"):
        raise ValueError(f"{path.name}: version mismatch")
    return control, manifest


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def build_package(source: Path, destination: Path) -> None:
    builder = ROOT / "Tools" / "build_sileolite_deb.py"
    result = subprocess.run(
        [sys.executable, str(builder), str(source), str(destination),
         "--depends", "firmware (>= 27.0)"],
        check=False, capture_output=True, text=True,
    )
    if result.returncode != 0:
        raise RuntimeError(f"failed to build {source}:\n{result.stderr.strip() or result.stdout.strip()}")


def replace_package_list(packages: list[dict], versions: list[str]) -> None:
    page = SITE / "repo" / "index.html"
    if not page.is_file():
        return
    text = page.read_text(encoding="utf8")
    start, end = "<!-- PACKAGES:START -->", "<!-- PACKAGES:END -->"
    if start not in text or end not in text:
        raise ValueError("repo/index.html is missing package-list markers")
    rows = []
    for package, version in zip(packages, versions):
        filename = package["download"].rsplit("/", 1)[-1]
        rows.append(
            f'      <li><a href="debs/{filename}">{package["name"]}</a>'
            f'<span>{version} · {package.get("category", "Visual").lower()}</span></li>'
        )
    body = "\n".join(rows)
    text = text[:text.index(start) + len(start)] + "\n" + body + "\n    " + text[text.index(end):]
    page.write_text(text, encoding="utf8")


def main() -> None:
    library_dir = SITE / "library"
    repo_dir = SITE / "repo"
    debs_dir = repo_dir / "debs"
    for generated in (library_dir, debs_dir):
        if generated.exists():
            shutil.rmtree(generated)
        generated.mkdir(parents=True, exist_ok=True)
    repo_dir.mkdir(parents=True, exist_ok=True)

    packages = []
    versions = []
    stanzas = []
    with tempfile.TemporaryDirectory(prefix="sileolite-packages.") as temporary:
        staging = Path(temporary)
        for folder, prefix, category, features in PACKAGES:
            source = ROOT / "DemoTweaks" / "Sources" / folder
            source_manifest = json.loads((source / "SileoLite" / "manifest.json").read_text(encoding="utf8"))
            version = source_manifest["version"]
            filename = f"{prefix}-{version}.deb"
            built = staging / filename
            build_package(source, built)
            control, manifest = inspect(built)
            if manifest.get("runtime") != "javascript" or manifest.get("activation", "persistent") != "persistent":
                raise ValueError(f"{filename}: published visuals must be persistent JavaScript tweaks")
            shutil.copyfile(built, library_dir / filename)
            shutil.copyfile(built, debs_dir / filename)
            digest = sha256(built)
            config = [
                {"key": field.get("key", ""), "title": field.get("title", ""), "type": field.get("type", "")}
                for field in manifest.get("config", [])
            ]
            packages.append({
                "id": manifest["id"],
                "name": manifest.get("name", manifest["id"]),
                "version": manifest["version"],
                "author": manifest.get("author", ""),
                "summary": manifest.get("summary", ""),
                "category": category,
                "activation": manifest.get("activation", "persistent"),
                "runtime": manifest.get("runtime", "unknown"),
                "minIOS": manifest.get("minIOS"),
                "features": features,
                "config": config,
                "download": f"{BASE_URL}/library/{filename}",
                "sha256": digest,
                "size": built.stat().st_size,
            })
            versions.append(manifest["version"])
            stanza = [
                f"Package: {manifest['id']}",
                f"Version: {manifest['version']}",
                f"Architecture: {control.get('architecture', 'iphoneos-arm64')}",
                f"Name: {manifest.get('name', manifest['id'])}",
                f"Author: {manifest.get('author', '')}",
                f"Maintainer: {control.get('maintainer', manifest.get('author', ''))}",
                f"Description: {manifest.get('summary', '')}",
                f"Section: {control.get('section', category)}",
            ]
            depends = control.get("depends")
            if depends:
                stanza.append(f"Depends: {depends}")
            stanza.extend([
                f"Filename: debs/{filename}",
                f"Size: {built.stat().st_size}",
                f"SHA256: {digest}",
                f"SileoLite-Runtime: {manifest.get('runtime', 'unknown')}",
                f"SileoLite-MinIOS: {manifest.get('minIOS', '27.0')}",
                "SileoLite-Updated: " + datetime.now(timezone.utc).strftime("%Y-%m-%d"),
            ])
            stanzas.append("\n".join(stanza))

    library = {
        "schemaVersion": 1,
        "name": "Sileo-lite Library",
        "updatedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "siteURL": BASE_URL + "/",
        "repositoryURL": BASE_URL + "/repo/",
        "packages": packages,
    }
    (SITE / "library.json").write_text(
        json.dumps(library, ensure_ascii=False, indent=2) + "\n", encoding="utf8"
    )
    (repo_dir / "Packages").write_text("\n\n".join(stanzas) + "\n", encoding="utf8")
    replace_package_list(packages, versions)
    print(f"Published {len(packages)} packages to {library_dir}")
    for package in packages:
        print(" ", package["id"], package["version"], package["sha256"][:16])


if __name__ == "__main__":
    main()
