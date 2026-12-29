#!/usr/bin/env python3
"""Build a Sileo-lite-compatible .deb from a folder containing SileoLite/manifest.json.

Only the standard library is required. The output uses plain (uncompressed)
control.tar/data.tar, which Sileo-lite verifies like any other .deb.

Example:
    python3 Tools/build_sileolite_deb.py MyTweak/ MyTweak-1.0.0.deb \
        --depends "firmware (>= 27.0)"
"""

import argparse
import hashlib
import io
import json
import sys
import tarfile
from pathlib import Path

INSTALLABLE_RUNTIMES = {"javascript", "resource", "configuration"}
CONTROL_OPTIONS = {
    "depends": "Depends",
    "conflicts": "Conflicts",
    "provides": "Provides",
    "replaces": "Replaces",
}


def fail(message):
    print("error: " + message, file=sys.stderr)
    raise SystemExit(1)


def tar_info(name, size, mode=0o644):
    info = tarfile.TarInfo(name)
    info.size = size
    info.mode = mode
    info.mtime = 0
    info.uid = 0
    info.gid = 0
    info.uname = "root"
    info.gname = "wheel"
    info.type = tarfile.REGTYPE
    return info


def tar_bytes(members):
    output = io.BytesIO()
    with tarfile.open(fileobj=output, mode="w", format=tarfile.USTAR_FORMAT) as archive:
        for name, data in members:
            archive.addfile(tar_info(name, len(data)), io.BytesIO(data))
    return output.getvalue()


def tar_paths(files):
    output = io.BytesIO()
    with tarfile.open(fileobj=output, mode="w", format=tarfile.USTAR_FORMAT) as archive:
        for source, archive_name in files:
            info = tar_info(archive_name, source.stat().st_size)
            with source.open("rb") as handle:
                archive.addfile(info, handle)
    return output.getvalue()


def ar_bytes(members):
    output = bytearray(b"!<arch>\n")
    for name, data in members:
        if len(name) > 15:
            fail("internal ar member name is too long: " + name)
        try:
            header = (
                f"{name:<16}{0:<12}{0:<6}{0:<6}{'100644':<8}{len(data):<10}`\n"
            ).encode("ascii")
        except UnicodeEncodeError:
            fail("internal ar header must be ASCII")
        assert len(header) == 60
        output += header + data
        if len(data) % 2:
            output += b"\n"
    return bytes(output)


def single_line(value, label, allow_empty=True):
    if "\n" in value or "\r" in value or "\0" in value:
        fail(f"{label} must be a single line")
    value = value.strip()
    if not value and not allow_empty:
        fail(f"{label} must not be empty")
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path, help="payload folder containing SileoLite/manifest.json")
    parser.add_argument("output", type=Path, help=".deb file to write")
    parser.add_argument("--section", default="Tweaks", help="Debian Section (default: Tweaks)")
    for option in CONTROL_OPTIONS:
        parser.add_argument("--" + option, dest=option, default="",
                            help=f"Debian {CONTROL_OPTIONS[option]} field")
    args = parser.parse_args()

    payload = args.input.resolve()
    if not payload.is_dir():
        fail(f"payload folder does not exist: {payload}")
    if args.output.suffix.lower() != ".deb":
        fail("output must end in .deb")
    try:
        args.output.resolve().relative_to(payload)
    except ValueError:
        pass
    else:
        fail("the output .deb must be outside the payload folder")

    manifest_path = payload / "SileoLite" / "manifest.json"
    if not manifest_path.is_file():
        fail("missing SileoLite/manifest.json in payload")
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        fail(f"cannot read manifest.json: {error}")
    if not isinstance(manifest, dict):
        fail("manifest.json must contain a JSON object")

    package_id = manifest.get("id")
    version = manifest.get("version")
    name = manifest.get("name")
    runtime = manifest.get("runtime")
    if not isinstance(package_id, str) or not package_id.strip():
        fail("manifest.id is required")
    if not isinstance(version, str) or not version.strip():
        fail("manifest.version is required")
    if not isinstance(name, str) or not name.strip():
        fail("manifest.name is required")
    if runtime not in INSTALLABLE_RUNTIMES:
        fail("runtime must be javascript, resource or configuration; "
             "Sileo-lite does not install native libraries or SpringBoard extensions")
    if manifest.get("schemaVersion", 1) != 1:
        fail("manifest.schemaVersion must be 1")

    if runtime == "javascript":
        entry = manifest.get("entryPoint")
        if not isinstance(entry, str) or not entry.startswith("SileoLite/") or not entry.endswith(".js"):
            fail("a JavaScript package needs entryPoint under SileoLite/ ending in .js")
        entry_path = (payload / entry).resolve()
        try:
            entry_path.relative_to(payload)
        except ValueError:
            fail("entryPoint escapes the payload folder")
        if not entry_path.is_file():
            fail("entryPoint file does not exist: " + entry)

    files = []
    for path in sorted(payload.rglob("*")):
        if path.is_symlink():
            fail("symlinks are not allowed in the payload: " + str(path.relative_to(payload)))
        if path.is_dir() or path.name == ".DS_Store":
            continue
        if not path.is_file():
            fail("unsupported payload entry: " + str(path.relative_to(payload)))
        files.append((path, path.relative_to(payload).as_posix()))
    if not files:
        fail("payload is empty")

    author = manifest.get("author") if isinstance(manifest.get("author"), str) else ""
    summary = manifest.get("summary") if isinstance(manifest.get("summary"), str) else ""
    section = single_line(args.section, "section", allow_empty=False)
    fields = [
        ("Package", single_line(package_id, "manifest.id", allow_empty=False)),
        ("Version", single_line(version, "manifest.version", allow_empty=False)),
        ("Architecture", "iphoneos-arm64"),
        ("Name", single_line(name, "manifest.name", allow_empty=False)),
        ("Author", single_line(author, "manifest.author")),
        ("Maintainer", single_line(author, "manifest.author")),
        ("Description", single_line(summary, "manifest.summary") or name),
        ("Section", section),
    ]
    for option, field in CONTROL_OPTIONS.items():
        value = getattr(args, option)
        if value:
            fields.append((field, single_line(value, "--" + option)))
    control = "".join(f"{field}: {value}\n" for field, value in fields).encode("utf-8")

    control_tar = tar_bytes([("control", control)])
    data_tar = tar_paths(files)
    deb = ar_bytes([
        ("debian-binary", b"2.0\n"),
        ("control.tar", control_tar),
        ("data.tar", data_tar),
    ])
    try:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_bytes(deb)
    except OSError as error:
        fail(f"cannot write {args.output}: {error}")

    digest = hashlib.sha256(deb).hexdigest()
    print(f"Wrote {args.output} ({len(deb)} bytes)")
    print(f"Package: {package_id} {version} ({runtime})")
    print(f"SHA-256: {digest}")
    print("Copy it into Sileo-lite, or use Settings → Sileo-lite → Import Local .deb…")


if __name__ == "__main__":
    main()
