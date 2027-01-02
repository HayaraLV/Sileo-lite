#!/usr/bin/env python3
"""Sileo_deb_Porter_Ultra — one-link Jinsb/Cyanide repository porter.

Fetches a repository index, ranks the heaviest tweaks, converts JavaScript
tweaks into Sileo-lite package sources, and builds ordinary .deb archives.
Native binaries (MobileSubstrate/Cyanide .dylib) are inspected and reported as
"native_port_required"; this tool never executes them and never pretends they
were converted.

Examples:
  python3 Sileo_deb_Porter_Ultra.py https://example.com/repo.json
  python3 Sileo_deb_Porter_Ultra.py https://example.com/repo.json --limit 12
  python3 Sileo_deb_Porter_Ultra.py https://example.com/repo.json --select com.urzex.controlcenter18
  python3 Sileo_deb_Porter_Ultra.py URL --list --limit 30 --dry-run

Standard library only. No upstream code is executed.
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import json
import re
import shutil
import subprocess
import sys
import tarfile
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent
TOOLS = ROOT / "Tools"
USER_AGENT = "Sileo-lite/2.2.0 Sileo_deb_Porter_Ultra/1.0"
DEFAULT_OUT = ROOT / "Build" / "SileoDebPorterUltra"
SUPPORTED_BUILDS = [">=45"]

HEAVY_KEYWORDS = {
    "control center": 14, "controlcenter": 14, "cc18": 14, "control centre": 14,
    "milkyway": 15, "multitasking": 12, "floating window": 11, "freeform": 11,
    "qennnt": 13, "arcwin": 12, "glasswindow": 11, "meizu": 10, "pullover": 9,
    "dynamic island": 10, "liquid glass": 8, "live": 4, "island": 4,
    "gravity": 9, "snow": 8, "dock": 6, "springboard": 7, "home screen": 5,
    "lock screen": 4, "always on": 5, "video wallpaper": 9, "wallpaper": 4,
    "window": 6, "respring": 4, "focus": 4, "blur": 4, "material": 4,
    "theme": 4, "icon": 3, "status bar": 4, "notification": 3, "animation": 3,
    "gesture": 3, "keyboard": 3, "audio": 4, "battery": 2, "switcher": 5,
    "pill": 4, "layout": 3, "tint": 2, "color": 2, "colour": 2, "font": 2,
}

DANGEROUS = re.compile(r"(?<![\w$.])(hook|always|filter|whenGone|pref|on_cleanup|backgroundHold)\s*\(")


def fetch(url: str, timeout: int = 25) -> tuple[bytes, urllib.response.addinfourl]:
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return response.read(), response


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def safe_id(value: str) -> str:
    value = str(value or "").strip().lower()
    if not re.match(r"^[a-z0-9+.\-]+$", value) or value.startswith(".") or "/" in value:
        raise ValueError(f"unsafe package id: {value!r}")
    return value


def parse_deb822(text: str) -> list[dict]:
    records, current, key = [], {}, None
    for line in text.splitlines():
        if not line.strip():
            if current:
                records.append(current)
                current, key = {}, None
            continue
        if line[0] in " \t" and key:
            current[key] += "\n" + line.strip()
        elif ":" in line:
            key, value = line.split(":", 1)
            key, value = key.strip().lower(), value.strip()
            current[key] = value
    if current:
        records.append(current)
    return records


def normalize_record(item: dict) -> dict:
    return {
        "id": str(item.get("id") or item.get("package") or "").strip(),
        "name": str(item.get("name") or item.get("package") or item.get("id") or "").strip(),
        "version": str(item.get("version") or "0.0.0").strip(),
        "author": str(item.get("author") or "").strip(),
        "section": str(item.get("section") or "Tweaks").strip(),
        "description": str(item.get("description") or item.get("summary") or "").strip(),
        "file": item.get("file") or item.get("filename") or item.get("Filename"),
        "sha256": item.get("sha256") or item.get("SHA256"),
        "script": item.get("script"),
        "scriptURL": item.get("scriptURL") or item.get("script_url") or item.get("downloadURL"),
        "prefs": item.get("prefs"),
    }


def candidate_urls(value: str) -> list[str]:
    value = value.strip()
    path = urllib.parse.urlparse(value).path
    candidates: list[str] = []
    if path.endswith((".json", ".gz")) or path.endswith("/Packages"):
        candidates.append(value)
    else:
        base = value.rstrip("/") + "/"
        candidates.extend(base + name for name in ("repo.json", "stable.json", "stable-en.json", "Packages.gz", "Packages"))
    # raw.githubusercontent.com intermittently returns 404 for repositories
    # that are still served by GitHub's CDN. Keep the supplied URL first and
    # add jsDelivr as a read-only fallback. The same mirror path is used for
    # relative package JSON/deb URLs once the index came from jsDelivr.
    parsed = urllib.parse.urlparse(value)
    if parsed.netloc.lower() == "raw.githubusercontent.com":
        parts = [p for p in parsed.path.split("/") if p]
        if len(parts) >= 4:
            user, repo, branch = parts[0], parts[1], parts[2]
            rest = "/".join(parts[3:])
            suffix = "/" + rest if rest else "/"
            candidates.append(f"https://cdn.jsdelivr.net/gh/{user}/{repo}@{branch}{suffix}")
    return candidates


def load_index(value: str) -> tuple[str, str, list[dict], bytes]:
    """Return (kind, used_url, records, raw_index_bytes)."""
    errors = []
    for url in candidate_urls(value):
        try:
            data, _ = fetch(url)
        except Exception as error:  # try the next conventional index name
            errors.append(f"{url}: {error}")
            continue
        if data[:2] == b"\x1f\x8b":
            data = gzip.decompress(data)
        text = data.decode("utf-8", "replace").strip()
        try:
            obj = json.loads(text)
        except Exception:
            records = [normalize_record(x) for x in parse_deb822(text)]
            if records:
                return "packages", url, records, data
            errors.append(f"{url}: not JSON or Debian Packages")
            continue
        items = obj.get("packages") if isinstance(obj, dict) else obj
        if isinstance(items, dict):
            items = list(items.values())
        if not isinstance(items, list):
            errors.append(f"{url}: no packages array")
            continue
        return "json", url, [normalize_record(x) for x in items if isinstance(x, dict)], data
    raise RuntimeError("could not load repository index\n  " + "\n  ".join(errors))


def heavy_score(record: dict) -> tuple[int, list[str]]:
    text = " ".join(str(record.get(k, "")) for k in ("name", "section", "description")).lower()
    score, hits = 0, []
    for keyword, weight in HEAVY_KEYWORDS.items():
        if keyword in text:
            score += weight
            hits.append(keyword)
    if record.get("script"):
        score += 2
        hits.append("inline-js")
    if str(record.get("file", "")).lower().endswith(".json"):
        score += 2
    if str(record.get("file", "")).lower().endswith(".deb"):
        score += 1
    return score, hits


def rank(records: list[dict]) -> list[tuple[int, list[str], dict]]:
    ranked = [(heavy_score(r)[0], heavy_score(r)[1], r) for r in records if r["id"]]
    ranked.sort(key=lambda x: (-x[0], x[2]["name"].lower(), x[2]["id"]))
    return ranked


def import_helpers():
    sys.path.insert(0, str(TOOLS))
    import import_external_tweaks as tools  # noqa: PLC0415
    return tools


def read_ar(data: bytes) -> dict[str, bytes]:
    if not data.startswith(b"!<arch>\n"):
        raise ValueError("not an ar archive")
    offset, entries = 8, {}
    while offset + 60 <= len(data):
        header = data[offset:offset + 60]
        name = header[:16].decode("ascii", "replace").strip().rstrip("/")
        size = int(header[48:58].decode("ascii", "replace").strip() or "0")
        body_start = offset + 60
        body = data[body_start:body_start + size]
        if name and name not in ("/", "//"):
            entries[name] = body
        offset = body_start + size + (size % 2)
    return entries


def deb_summary(data: bytes) -> dict:
    entries = read_ar(data)
    data_tar = entries.get("data.tar") or entries.get("data.tar.gz")
    if not data_tar:
        return {"kind": "unknown", "paths": []}
    names = []
    try:
        mode = "r:gz" if "data.tar.gz" in entries else "r:"
        with tarfile.open(fileobj=io.BytesIO(data_tar), mode=mode) as archive:
            names = [m.name for m in archive.getmembers()[:300]]
            for m in archive:
                if m.name.endswith("SileoLite/manifest.json"):
                    return {"kind": "sileo-ready", "paths": names}
                if m.name.lower().endswith((".dylib", ".framework")):
                    return {"kind": "native-binary", "paths": names}
    except Exception:
        pass
    if any(n.endswith(".js") for n in names):
        return {"kind": "javascript-unpackaged", "paths": names}
    return {"kind": "native-or-unknown", "paths": names}


def get_package_payload(record: dict, index_url: str, listing_url: str) -> dict:
    """Load the package JSON/script; return an enriched copy."""
    item = dict(record)
    file_name = str(item.get("file") or "")
    if file_name and not file_name.lower().endswith((".json", ".deb")):
        file_name = ""
    url = item.get("scriptURL")
    if file_name.lower().endswith(".json"):
        file_url = urllib.parse.urljoin(listing_url, file_name)
        raw, _ = fetch(file_url)
        if item.get("sha256"):
            digest = sha256(raw)
            if digest.lower() != str(item["sha256"]).lower():
                raise ValueError(f"package JSON sha256 mismatch for {item['id']}")
        package = json.loads(raw.decode("utf-8", "replace"))
        item.update({k: v for k, v in package.items() if k not in ("id",)})
        item["id"] = str(package.get("id") or item["id"])
        url = item.get("scriptURL") or item.get("script_url")
    if isinstance(item.get("script"), str) and item["script"].strip():
        return item
    if url:
        raw, _ = fetch(urllib.parse.urljoin(listing_url, url))
        item["script"] = raw.decode("utf-8", "replace")
        return item
    if file_name.lower().endswith(".deb"):
        return item
    raise ValueError("package has no inline/downloadable JS or .deb")


def write_manifest(item: dict, tools) -> dict:
    config, skipped = tools.config_from_prefs(item.get("prefs"))
    summary = " ".join(str(item.get("description") or item.get("name") or "").split())
    summary = (summary + " Ported from upstream JavaScript. Hook compatibility is limited.")[:900]
    manifest = {
        "schemaVersion": 1,
        "id": safe_id(item["id"]),
        "name": " ".join(str(item.get("name") or item["id"]).split())[:120],
        "version": str(item.get("version") or "0.0.0"),
        "author": " ".join(str(item.get("author") or "Unknown").split())[:80],
        "summary": summary,
        "runtime": "javascript",
        "activation": "persistent",
        "background": "persist",
        "entryPoint": "SileoLite/main.js",
        "minIOS": "27.0",
        "architectures": ["iphoneos-arm64", "all"],
        "permissions": ["remote-call", "configuration"],
        "supportedBuilds": SUPPORTED_BUILDS,
        "depends": [],
        "conflicts": [],
        "config": config,
    }
    return manifest


def port_with_port(record: dict, payload: dict, out_dir: Path, tools, build_deb: bool) -> dict:
    package_id = safe_id(payload["id"])
    source = out_dir / "sources" / package_id / "SileoLite"
    source.mkdir(parents=True, exist_ok=True)
    script = payload["script"]
    (source / "main.js").write_text(script, encoding="utf-8")
    manifest = write_manifest(payload, tools)
    (source / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    result = {
        "id": package_id,
        "name": manifest["name"],
        "version": manifest["version"],
        "status": "ported-js",
        "source": str(source.parent),
        "uses": sorted(set(DANGEROUS.findall(script))),
        "script_sha256": sha256(script.encode("utf-8")),
        "build": None,
    }
    if build_deb:
        deb_dir = out_dir / "debs"
        deb_dir.mkdir(parents=True, exist_ok=True)
        prefix = "Demo" + re.sub(r"[^A-Za-z0-9]+", "", package_id)[:48]
        name = f"{prefix}-{re.sub(r'[^A-Za-z0-9.+~-]+', '_', manifest['version'])}.deb"
        deb_path = deb_dir / name
        command = [sys.executable, str(TOOLS / "build_sileolite_deb.py"),
                   str(source.parent), str(deb_path), "--depends", "firmware (>= 27.0)"]
        proc = subprocess.run(command, capture_output=True, text=True)
        if proc.returncode != 0:
            result["status"] = "port-error"
            result["error"] = (proc.stderr or proc.stdout).strip()[-1000:]
        else:
            result["build"] = str(deb_path)
            result["deb_size"] = deb_path.stat().st_size
    return result


def inspect_deb(record: dict, out_dir: Path, build_deb: bool, tools) -> dict:
    file_name = str(record.get("file") or "")
    url = urllib.parse.urljoin(index_url_global[0], file_name) if file_name else None
    if not url:
        raise ValueError("package has no .deb file URL")
    raw, _ = fetch(url)
    if record.get("sha256") and sha256(raw).lower() != str(record["sha256"]).lower():
        raise ValueError("deb sha256 mismatch")
    result = {"id": record["id"], "name": record["name"], "version": record["version"],
              "status": "native_port_required", "sha256": sha256(raw), "url": url}
    summary = deb_summary(raw)
    result["kind"] = summary["kind"]
    if summary["kind"] == "sileo-ready":
        result["status"] = "ready-deb"
        if build_deb:
            out_dir.joinpath("debs").mkdir(parents=True, exist_ok=True)
            name = re.sub(r"[^A-Za-z0-9.+~_-]+", "_", f"{record['id']}-{record['version']}.deb")
            dest = out_dir / "debs" / name
            dest.write_bytes(raw)
            result["build"] = str(dest)
    else:
        # Record the externally visible shape only. Do not execute or extract.
        result["paths"] = summary["paths"][:60]
        result["note"] = "Native/hook-based payload: needs a real Sileo-lite API bridge; no fake .deb was produced."
    return result


index_url_global = [""]


def main() -> int:
    parser = argparse.ArgumentParser(description="Rank and port tweaks from one Jinsb/Cyanide repository link.")
    parser.add_argument("url", help="repository JSON, directory or Packages URL")
    parser.add_argument("--limit", type=int, default=8, help="number of heaviest packages to inspect (default 8)")
    parser.add_argument("--select", action="append", default=[], help="port only these package IDs (repeatable or comma-separated)")
    parser.add_argument("--list", action="store_true", help="print ranked candidates without downloading package payloads")
    parser.add_argument("--dry-run", action="store_true", help="do not write sources or .deb files")
    parser.add_argument("--no-build", action="store_true", help="write JS sources but skip .deb packaging")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT, help="output directory")
    args = parser.parse_args()

    try:
        kind, used_url, records, raw = load_index(args.url)
    except Exception as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    index_url_global[0] = used_url
    ranked = rank(records)
    selected_ids = []
    for value in args.select:
        selected_ids.extend(x.strip().lower() for x in value.split(",") if x.strip())
    if selected_ids:
        wanted = set(selected_ids)
        chosen = [(score, hits, r) for score, hits, r in ranked if r["id"].lower() in wanted]
        missing = sorted(wanted - {r["id"].lower() for _, _, r in chosen})
        if missing:
            print(f"warning: not found in index: {', '.join(missing)}", file=sys.stderr)
    else:
        chosen = ranked[:max(1, args.limit)]
    print(f"index: {kind} · {used_url}")
    print(f"packages: {len(records)} · index sha256: {sha256(raw)}")
    print("ranked candidates:")
    for score, hits, record in chosen:
        print(f"  {score:3d}  {record['id']:<42} {record['name'][:58]}")
        if args.list:
            print(f"       {', '.join(hits[:8]) or 'no heavy keyword'}")
    if args.list:
        return 0
    if not chosen:
        print("error: no packages selected", file=sys.stderr)
        return 2
    if args.dry_run:
        print("dry-run: no files written")
        return 0

    out_dir = args.out.resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    tools = import_helpers()
    results = []
    for score, hits, record in chosen:
        print(f"→ {record['id']} ({record['name'][:50]})")
        try:
            payload = get_package_payload(record, used_url, used_url)
            if isinstance(payload.get("script"), str) and payload["script"].strip():
                results.append(port_with_port(record, payload, out_dir, tools, not args.no_build))
            elif str(payload.get("file") or "").lower().endswith(".deb"):
                results.append(inspect_deb(payload, out_dir, not args.no_build, tools))
            else:
                results.append({"id": record["id"], "name": record["name"], "version": record["version"],
                                "status": "no_js_or_deb"})
        except Exception as error:
            results.append({"id": record["id"], "name": record["name"], "version": record["version"],
                            "status": "port-error", "error": str(error)[:1000]})
    report = {
        "schema": 1,
        "tool": "Sileo_deb_Porter_Ultra",
        "repoURL": args.url,
        "indexURL": used_url,
        "indexKind": kind,
        "indexSHA256": sha256(raw),
        "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "supportedBuilds": SUPPORTED_BUILDS,
        "results": results,
    }
    report_path = out_dir / "porter-report.json"
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("\nresults:")
    for item in results:
        line = f"  {item['status']:<22} {item['id']}"
        if item.get("build"):
            line += f" → {item['build']}"
        elif item.get("error"):
            line += f" · {item['error'][:120]}"
        print(line)
    print(f"\nreport: {report_path}")
    return 0 if any(x["status"] in ("ported-js", "ready-deb") for x in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
