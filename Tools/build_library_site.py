#!/usr/bin/env python3
"""Build the static GitHub Pages library and its Debian repository.

Only explicitly listed packages are published. TestFixtures contains
deliberately unsafe/invalid packages for the verifier's unit tests; those are
never copied here.
"""

from __future__ import annotations

import hashlib
import io
import json
import shutil
import tarfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
BASE_URL = "https://hayaralv.github.io/Sileo-lite"

# file, category, short feature list, published test fixture?
PACKAGES = [
    ("DemoTweaks/Packages/DemoGravity-2.0.0.deb", "Visual", ["springboard", "physics", "tilt", "shake"], False),
    ("DemoTweaks/Packages/DemoSnow-1.0.0.deb", "Visual", ["home-screen", "snow", "sliders"], False),
    ("DemoTweaks/Packages/DemoIconShapes-1.0.0.deb", "Visual", ["home-screen", "icon-mask"], False),
    ("DemoTweaks/Packages/DemoIconBounce-1.0.0.deb", "Visual", ["home-screen", "animation"], False),
    ("DemoTweaks/Packages/DemoCylinder-1.0.0.deb", "Visual", ["home-screen", "perspective"], False),
    ("DemoTweaks/Packages/DemoOpenApp-1.2.0.deb", "Action", ["one-shot", "springboard"], False),
    ("DemoTweaks/Packages/DemoOpenSafari-1.2.0.deb", "Action", ["one-shot", "springboard"], False),
    ("LumenCore-1.3.0.deb", "Test fixture", ["configuration", "test-only"], True),
    ("AuroraAccent-2.1.0.deb", "Test fixture", ["color-picker", "slider", "test-only"], True),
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
    stanzas = []
    for relative, category, features, is_fixture in PACKAGES:
        source = ROOT / relative
        control, manifest = inspect(source)
        filename = source.name
        destination = library_dir / filename
        shutil.copyfile(source, destination)
        shutil.copyfile(source, debs_dir / filename)
        digest = sha256(source)
        if category == "Test fixture":
            if manifest.get("id") not in (
                "com.sileolite.fixtures.library", "com.sileolite.fixtures.aurora"
            ):
                raise ValueError(f"unexpected published fixture: {filename}")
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
            "size": source.stat().st_size,
            "testFixture": is_fixture,
        })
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
            f"Size: {source.stat().st_size}",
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
    print(f"Published {len(packages)} packages to {library_dir}")
    for package in packages:
        print(" ", package["id"], package["version"], package["sha256"][:16])


if __name__ == "__main__":
    main()
