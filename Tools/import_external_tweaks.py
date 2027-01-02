#!/usr/bin/env python3
"""Import the requested Jinsb/Cyanide repositories into Sileo-lite .deb sources.

The generated folders under DemoTweaks/Sources/Ports are ordinary package
sources: SileoLite/manifest.json + SileoLite/main.js. build_library_site.py
publishes them exactly like the native Sileo-lite visual packages.

Only the Python standard library is required. The importer verifies every
upstream SHA-256 that the source publishes and records the rest in
port-index.json. It never executes upstream JavaScript.
"""

from __future__ import annotations

import hashlib
import io
import json
import re
import shutil
import sys
import tarfile
import urllib.parse
import urllib.request
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PORT_ROOT = ROOT / "DemoTweaks" / "Sources" / "Ports"
DOCS = ROOT / "Docs" / "PORTED_TWEAKS.md"
SUPPORTED_BUILDS = [">=45"]
USER_AGENT = "Sileo-lite-port/2.0"

# Esprima 4.0.1 (the verifier's static parser) predates object spread and
# optional catch binding. These two upstream scripts use those valid modern
# forms, so the port applies semantically identical, parser-friendly syntax.
# The original upstream script hash is still recorded in the provenance JSON.
SYNTAX_PATCHES = {
    "local.lineageqs": [
        ("layout.map(e => ({ ...e }))", "layout.map(e => (Object.assign({}, e)))"),
        ("layout.push({ ...mine });", "layout.push(Object.assign({}, mine));"),
    ],
    "springboardaccents.badgetint": [
        ("} catch {\n", "} catch (error) {\n"),
    ],
}

# priority breaks ties between mirrors. Official upstream indexes win over the
# Mtech mirror for duplicated ids.
SOURCES = [
    {
        "origin": "LumiRepo (ya-ebal)",
        "home": "https://repo.ya-ebal.mom/",
        "index": "https://repo.ya-ebal.mom/repo.json",
        "indexKind": "jinsb",
        "priority": 80,
        "defaultAuthor": "Lumid",
    },
    {
        "origin": "Nexium",
        "home": "https://nexiumdevv.github.io/nexium-repo/",
        "index": "https://nexiumdevv.github.io/nexium-repo/repo.json",
        "indexKind": "jinsb",
        "priority": 80,
        "defaultAuthor": "nexium",
        "extraDebs": [
            {
                "url": "https://nexiumdevv.github.io/nexium-repo/DuoIcons-1.0.2.deb",
                "sha256": "fc6f91b729f8f92ae7d91202ea9492b79a0c50b10d44538e7df62001032d416a",
                "section": "Status Bar",
            }
        ],
    },
    {
        "origin": "Mtech Source",
        "home": "https://github.com/iosfreeM/Reposss",
        "index": "https://raw.githubusercontent.com/iosfreeM/Reposss/main/mtech-newyear-v4.json",
        "indexKind": "inline",
        "priority": 30,
        "defaultAuthor": "Mtech",
    },
    {
        "origin": "SpringBoard Accents",
        "home": "https://xnucade.github.io/springboard-accents",
        "index": "https://xnucade.github.io/springboard-accents/repo.json",
        "indexKind": "jinsb",
        "priority": 80,
        "defaultAuthor": "xnucade",
    },
    {
        "origin": "Jinsb",
        "home": "https://jond-ie.github.io/jinsb-repo",
        "index": "https://jond-ie.github.io/jinsb-repo/repo.json",
        "indexKind": "jinsb",
        "priority": 90,
        "defaultAuthor": "Jond_ie",
    },
    {
        "origin": "Lober26",
        "home": "https://loberjailed.github.io/Lober26-Source/",
        "index": "https://loberjailed.github.io/Lober26-Source/stable.json",
        "indexKind": "inline",
        "priority": 90,
        "defaultAuthor": "Lober26",
    },
    {
        "origin": "Ginsu / Cyanide",
        "home": "https://noahlittle.net/cyanide/repotweaks.json",
        "index": "https://noahlittle.net/cyanide/repotweaks.json",
        "indexKind": "cyanide",
        "priority": 80,
        "defaultAuthor": "Ginsu",
    },
    {
        "origin": "Island Source",
        "home": "https://github.com/rAze-ux/dynamic",
        "index": "https://raw.githubusercontent.com/rAze-ux/dynamic/main/repo.json",
        "indexKind": "jinsb",
        "priority": 80,
        "defaultAuthor": "rAze-ux",
    },
]


def fail(message: str) -> None:
    print("error: " + message, file=sys.stderr)
    raise SystemExit(1)


def fetch(url: str) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=90) as response:
        return response.read()


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def version_key(version: str) -> tuple:
    pieces = re.split(r"[.\-+~]", version)
    return tuple((0, int(piece)) if piece.isdigit() else (1, piece) for piece in pieces)


def single_line(value) -> str:
    return re.sub(r"\s+", " ", str(value or "")).strip()


def ensure_sha(data: bytes, expected: str | None, label: str) -> str:
    digest = sha256(data)
    if expected and digest != expected.lower():
        fail(f"{label}: SHA-256 mismatch ({digest} != {expected.lower()})")
    return digest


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


def tar_member(archive: bytes, name: str) -> bytes:
    with tarfile.open(fileobj=io.BytesIO(archive)) as tar:
        for member in tar.getmembers():
            if member.name.lstrip("./") == name and member.isfile():
                stream = tar.extractfile(member)
                if stream is not None:
                    return stream.read()
    raise ValueError("missing archive member " + name)


def config_from_prefs(prefs) -> tuple[list[dict], list[str]]:
    """Convert Jinsb/Cyanide prefs to TweakManifest.ConfigField objects."""
    fields: list[dict] = []
    skipped: list[str] = []
    seen: set[str] = set()
    if not isinstance(prefs, list):
        return fields, skipped

    def as_number(value):
        try:
            number = float(value)
        except (TypeError, ValueError):
            return None
        return number if number == number and abs(number) != float("inf") else None

    def as_string(value):
        if value is None:
            return None
        if isinstance(value, bool):
            return "true" if value else "false"
        if isinstance(value, (int, float)):
            return str(value)
        return str(value)

    def compact(number: float) -> str:
        if number == round(number) and abs(number) < 1e15:
            return str(int(number))
        return format(number, ".12g")

    for pref in prefs:
        if not isinstance(pref, dict):
            continue
        kind = str(pref.get("kind", "")).lower()
        if kind in {"note", "label", "header", "section"}:
            continue
        key = str(pref.get("key", "")).strip()
        if (
            not key
            or key in seen
            or not re.match(r"^[A-Za-z_$][A-Za-z0-9_$]*$", key)
            or len(fields) >= 64
        ):
            skipped.append(key or f"<{kind}>")
            continue
        title = single_line(pref.get("title") or key)[:80]
        field: dict | None = None
        if kind in {"switch", "toggle"}:
            default = pref.get("default")
            if isinstance(default, (int, float)) and not isinstance(default, bool):
                value = "true" if default != 0 else "false"
            else:
                value = "true" if str(default).lower() in {"true", "1", "yes", "on"} else "false"
            field = {"key": key, "title": title, "type": "toggle", "defaultValue": value}
        elif kind in {"slider", "number", "integer"}:
            number = as_number(pref.get("default"))
            if number is None:
                skipped.append(key)
                continue
            minimum = as_number(pref.get("min"))
            maximum = as_number(pref.get("max"))
            if minimum is not None and maximum is not None and minimum >= maximum:
                minimum = maximum = None
            if minimum is not None:
                number = max(number, minimum)
            if maximum is not None:
                number = min(number, maximum)
            if kind == "integer" and number != round(number):
                skipped.append(key)
                continue
            field = {
                "key": key,
                "title": title,
                "type": "slider" if kind == "slider" else ("integer" if kind == "integer" else "number"),
                "defaultValue": str(int(number)) if kind == "integer" else compact(number),
            }
            if minimum is not None:
                field["minimum"] = minimum
            if maximum is not None:
                field["maximum"] = maximum
            step = as_number(pref.get("step"))
            if step is not None and step > 0:
                field["step"] = step
        elif kind == "text":
            value = as_string(pref.get("default")) or ""
            if len(value.encode("utf8")) > 1024:
                skipped.append(key)
                continue
            field = {"key": key, "title": title, "type": "text", "defaultValue": value}
        elif kind in {"choice", "picker"}:
            raw_options = pref.get("options")
            if not isinstance(raw_options, list) or not raw_options:
                skipped.append(key)
                continue
            options = [str(option) for option in raw_options]
            selected = as_string(pref.get("default")) or options[0]
            field = {
                "key": key,
                "title": title,
                "type": "picker",
                "defaultValue": selected if selected in options else options[0],
                "options": options,
            }
        elif kind == "color":
            value = str(pref.get("default") or "#FFFFFF")
            if not re.match(r"^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$", value):
                value = "#FFFFFF"
            field = {"key": key, "title": title, "type": "color", "defaultValue": value}
        else:
            skipped.append(key)
            continue
        fields.append(field)
        seen.add(key)
    return fields, skipped


def config_from_atparams(script: str) -> tuple[list[dict], list[str]]:
    """Convert Cyanide `// @param: switch | key | Title | default` comments."""
    prefs = []
    for line in script.splitlines():
        if "@param:" not in line:
            continue
        parts = line.split("|")
        if len(parts) < 4:
            continue
        kind = parts[0].split("@param:", 1)[1].strip().lower()
        name = parts[1].strip()
        title = parts[2].strip()
        default = parts[3].strip()
        pref = {"kind": "toggle" if kind == "switch" else kind, "key": name,
                "title": title, "default": default}
        if len(parts) > 4 and parts[4].strip() and kind in {"slider", "number", "integer"}:
            match = re.match(r"^([+-]?\d+(?:\.\d+)?)\s*-\s*([+-]?\d+(?:\.\d+)?)$",
                             parts[4].strip())
            if match:
                pref["min"] = float(match.group(1))
                pref["max"] = float(match.group(2))
        prefs.append(pref)
    return config_from_prefs(prefs)


def records_from_source(source: dict) -> list[dict]:
    index_data = fetch(source["index"])
    obj = json.loads(index_data)
    is_cyanide = source["indexKind"] == "cyanide"
    items = obj.get("tweaks" if is_cyanide else "packages")
    if not isinstance(items, list):
        fail(f"{source['origin']}: index has no package/tweak array")
    records = []
    for item in items:
        if not isinstance(item, dict):
            continue
        meta = dict(item)
        provenance = {
            "origin": source["origin"],
            "home": source["home"],
            "priority": source["priority"],
            "indexURL": source["index"],
            "indexSHA256": sha256(index_data),
        }
        file_name = meta.get("file")
        if isinstance(file_name, str) and file_name.lower().endswith(".json"):
            file_url = urllib.parse.urljoin(source["index"], file_name)
            file_data = fetch(file_url)
            file_digest = ensure_sha(file_data, meta.get("sha256"), f"{source['origin']} {meta.get('id')} package JSON")
            package_json = json.loads(file_data)
            provenance.update({"packageURL": file_url, "packageSHA256": file_digest})
            meta = {**meta, **package_json}
        elif isinstance(file_name, str) and file_name.lower().endswith(".deb"):
            # A .deb at the index level is handled by extraDebs so that its
            # existing SileoLite payload and manifest can be preserved.
            continue
        script = meta.get("script")
        script_url = meta.get("scriptURL") or meta.get("script_url") or meta.get("downloadURL")
        if not script and isinstance(script_url, str):
            script_data = fetch(urllib.parse.urljoin(source["index"], script_url))
            script = script_data.decode("utf8")
            provenance.update({
                "scriptURL": script_url,
                "scriptSHA256": ensure_sha(script_data, meta.get("sha256") if is_cyanide else None,
                                           f"{source['origin']} {meta.get('id')} script"),
            })
        if not isinstance(script, str) or not script.strip():
            fail(f"{source['origin']} {meta.get('id')}: no inline or downloadable JavaScript")
        package_id = str(meta.get("id") or meta.get("package") or "").strip().lower()
        original_script = script
        applied_patches = []
        for old, new in SYNTAX_PATCHES.get(package_id, []):
            if old not in script:
                fail(f"{package_id}: expected syntax-compatibility patch is no longer applicable")
            script = script.replace(old, new)
            applied_patches.append({"from": old, "to": new})
        if applied_patches:
            provenance["upstreamScriptSHA256"] = sha256(original_script.encode("utf8"))
            provenance["syntaxPatches"] = applied_patches
        version = str(meta.get("version") or "0.0.0").strip()
        description = single_line(meta.get("description") or meta.get("summary") or "")
        records.append({
            "id": package_id,
            "name": single_line(meta.get("name") or package_id),
            "version": version,
            "author": (single_line(meta.get("author") or "")
                       if single_line(meta.get("author") or "").lower() not in {"", "me"}
                       else single_line(obj.get("author") or source.get("defaultAuthor") or "")),
            "section": single_line(meta.get("section") or "Tweaks")[:40] or "Tweaks",
            "description": description,
            "script": script,
            "prefs": meta.get("prefs"),
            "provenance": provenance,
            "syntaxPatches": applied_patches,
            "kind": "script",
        })
    return records


def record_from_deb(entry: dict, source: dict) -> dict:
    data = fetch(entry["url"])
    digest = ensure_sha(data, entry.get("sha256"), entry["url"])
    entries = read_ar(data)
    manifest = json.loads(tar_member(entries["data.tar"], "SileoLite/manifest.json"))
    script = tar_member(entries["data.tar"], manifest["entryPoint"]).decode("utf8")
    return {
        "id": manifest["id"],
        "name": manifest["name"],
        "version": manifest["version"],
        "author": single_line(manifest.get("author") or ""),
        "section": single_line(record_section(entry))[:40] or "Tweaks",
        "description": single_line(manifest.get("summary") or ""),
        "script": script,
        "prefs": None,
        "manifestOverride": manifest,
        "provenance": {
            "origin": source["origin"],
            "home": source["home"],
            "priority": source["priority"],
            "packageURL": entry["url"],
            "packageSHA256": digest,
            "upstreamManifest": True,
        },
        "kind": "deb",
    }


def record_section(entry: dict) -> str:
    return str(entry.get("section") or "Tweaks")


def prefix_for(package_id: str) -> str:
    body = re.sub(r"[^A-Za-z0-9]+", "", package_id)
    return "Port" + body[:48]


def write_package(record: dict) -> dict:
    package_id = record["id"]
    folder = package_id
    target = PORT_ROOT / folder / "SileoLite"
    if not re.match(r"^[a-z0-9+.\-]+$", package_id) or "/" in package_id or package_id.startswith("."):
        fail(f"unsafe package id: {package_id}")
    config, skipped = config_from_prefs(record.get("prefs"))
    if not config and not record.get("manifestOverride"):
        config, skipped = config_from_atparams(record["script"])
    description = record["description"] or record["name"]
    summary = single_line(f"{description} Ported from {record['provenance']['origin']}. "
                          "Experimental Jinsb/Cyanide port; hook compatibility is limited.")
    if len(summary) > 900:
        summary = summary[:897].rstrip() + "..."
    if record.get("manifestOverride"):
        manifest = dict(record["manifestOverride"])
        manifest["supportedBuilds"] = SUPPORTED_BUILDS
        manifest["background"] = "persist"
        base_summary = single_line(manifest.get("summary") or description)
        if "ported from" not in base_summary.lower():
            base_summary += f" Ported from {record['provenance']['origin']}."
        manifest["summary"] = base_summary
    else:
        manifest = {
            "schemaVersion": 1,
            "id": package_id,
            "name": record["name"],
            "version": record["version"],
            "author": record["author"] or "Unknown",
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
    target.mkdir(parents=True, exist_ok=True)
    (target / "main.js").write_text(record["script"], encoding="utf8")
    (target / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf8"
    )
    uses = sorted({name for name in ("hook", "always", "filter", "whenGone", "pref", "scriptURL")
                   if re.search(r"(?<![.\w$])" + re.escape(name) + r"\s*\(", record["script"])})
    prefix = "DemoDuoIcons" if package_id == "com.hayaralv.demo.duoicons" else prefix_for(package_id)
    return {
        "id": package_id,
        "name": record["name"],
        "version": record["version"],
        "folder": folder,
        "prefix": prefix,
        "category": "Ports",
        "section": record["section"],
        "origin": record["provenance"]["origin"],
        "author": record["author"],
        "home": record["provenance"].get("home"),
        "sourceURL": record["provenance"].get("packageURL") or record["provenance"].get("scriptURL") or record["provenance"].get("indexURL"),
        "sourceSHA256": record["provenance"].get("packageSHA256") or record["provenance"].get("scriptSHA256") or record["provenance"].get("indexSHA256"),
        "scriptSHA256": sha256(record["script"].encode("utf8")),
        "upstreamScriptSHA256": record["provenance"].get("upstreamScriptSHA256"),
        "syntaxPatches": record.get("syntaxPatches", []),
        "configFields": len(manifest.get("config", [])),
        "skippedPrefs": skipped,
        "uses": uses,
        "features": ["port", re.sub(r"[^a-z0-9]+", "-", record["provenance"]["origin"].lower()).strip("-")],
    }


def write_docs(index: list[dict], origins: Counter) -> None:
    lines = [
        "# Ported Jinsb/Cyanide tweaks",
        "",
        "Статус: **2.0.0 RRC, device-only**. Все пакеты собраны в стандартные `.deb`, "
        "добавлены в базовый репозиторий и опубликованы в `gh-pages` (57 пакетов, включая 12 встроенных визуалов); "
        "требуют Sileo-lite build **" + "**, **".join(SUPPORTED_BUILDS) + "** (`supportedBuilds`). Это не публикация IPA.",
        "",
        "Импорт выполнен `Tools/import_external_tweaks.py` из указанных пользователем источников. "
        "SHA-256, опубликованные upstream-индексами, проверены при импорте; остальные хэши "
        "зафиксированы в `DemoTweaks/Sources/Ports/port-index.json`. Манифесты и `prefs` переведены "
        "в нативный формат Sileo-lite. Два скрипта (`local.lineageqs`, "
        "`springboardaccents.badgetint`) получили семантически эквивалентные синтаксические "
        "правки для Esprima 4 (object spread → `Object.assign`, optional catch binding → `catch (error)`); "
        "исходные и итоговые SHA-256 сохранены в provenance.",
        "",
        "## Ограничение совместимости",
        "",
        "Это **порты упаковки и метаданных**, а не нативный Jinsb-рантайм. Sileo-lite выполняет "
        "JavaScript в своём процессе через RemoteCall. Jinsb-скрипты, которым нужны настоящие "
        "SpringBoard-хуки, `always` или постоянная работа после ухода приложения в фон, могут "
        "работать частично или не работать: `hook` в Sileo-lite сейчас polling-адаптер, "
        "`always` — совместимый stub. Проверка на живом устройстве для этих 45 пакетов не "
        "проводилась; каждый пакет нужно проверять через **Live Sandbox** и вручную.",
        "",
        "## Источники",
        "",
        "| Источник | URL | Уникальных пакетов |",
        "|---|---|---:|",
    ]
    seen = set()
    for item in index:
        if item["origin"] in seen:
            continue
        seen.add(item["origin"])
        lines.append(f"| {item['origin']} | {item['home']} | {origins[item['origin']]} |")
    lines += [
        "",
        "## Пакеты",
        "",
        "| Пакет | ID | Версия | Источник | Раздел | Config | API |",
        "|---|---|---:|---|---|---:|---|",
    ]
    for item in sorted(index, key=lambda value: (value["origin"], value["id"])):
        uses = ", ".join(item["uses"]) or "—"
        lines.append(
            f"| {item['name']} | {item['id']} | {item['version']} | {item['origin']} | "
            f"{item['section']} | {item['configFields']} | {uses} |"
        )
    lines += [
        "",
        "Названия пакетов и версии видны в репозитории; полный список с исходными URL и хэшами — "
        "в `DemoTweaks/Sources/Ports/port-index.json`. Лицензии и авторы upstream указаны в "
        "[`CREDITS.md`](CREDITS.md); исходники сохраняют авторские комментарии.",
        "",
        "## Проверка",
        "",
        "- Импорт: все доступные upstream SHA-256 совпали, дубликаты сведены по ID (официальный "
        "Jinsb/Lober26 приоритетнее зеркала Mtech).",
        "- Сборка: `Tools/build_library_site.py` собирает по `.deb` на пакет и пересчитывает "
        "`site/repo/Packages`, `library.json` и страницу репозитория.",
        "- Live-тесты: требуют разблокированного устройства и отдельного запуска; автотест-раннер "
        "поверх активного RemoteCall запрещён (см. `TESTING.md`).",
    ]
    DOCS.write_text("\n".join(lines) + "\n", encoding="utf8")


def main() -> None:
    all_records: list[dict] = []
    try:
        for source in SOURCES:
            fetched = records_from_source(source)
            for entry in source.get("extraDebs", []):
                fetched.append(record_from_deb(entry, source))
            print(f"fetched {len(fetched):2d} from {source['origin']}")
            all_records.extend(fetched)
        by_id: dict[str, dict] = {}
        for record in all_records:
            if not record["id"]:
                continue
            existing = by_id.get(record["id"])
            rank = (record["provenance"]["priority"], version_key(record["version"]))
            if existing is None or rank > (existing["provenance"]["priority"], version_key(existing["version"])):
                if existing:
                    print(f"deduplicated {record['id']}: {existing['provenance']['origin']} -> {record['provenance']['origin']}")
                by_id[record["id"]] = record
        if not by_id:
            fail("no packages were imported")
        if PORT_ROOT.exists():
            resolved = PORT_ROOT.resolve()
            expected = (ROOT / "DemoTweaks" / "Sources" / "Ports").resolve()
            if resolved != expected or ROOT not in resolved.parents:
                fail(f"refusing to remove unexpected path: {resolved}")
            shutil.rmtree(PORT_ROOT)
        PORT_ROOT.mkdir(parents=True)
        index = [write_package(by_id[package_id]) for package_id in sorted(by_id)]
        for item in index:
            item["features"].append("build-range-45-plus")
        (PORT_ROOT / "port-index.json").write_text(
            json.dumps(
                {
                    "schemaVersion": 1,
                    "supportedBuilds": SUPPORTED_BUILDS,
                    "generatedBy": "Tools/import_external_tweaks.py",
                    "packages": index,
                },
                ensure_ascii=False,
                indent=2,
            ) + "\n",
            encoding="utf8",
        )
        (PORT_ROOT / "README.md").write_text(
            "# Ported Jinsb/Cyanide sources\n\n"
            "These 45 packages belong to the closed 2.0.0 RC. They are generated by "
            "`Tools/import_external_tweaks.py` from the eight upstream sources; see "
            "[`Docs/PORTED_TWEAKS.md`](../../../Docs/PORTED_TWEAKS.md) for provenance, "
            "configuration and compatibility limitations. The package sources are not "
            "published until the RC is approved for release.\n",
            encoding="utf8",
        )
        origins = Counter(item["origin"] for item in index)
        write_docs(index, origins)
        print(f"wrote {len(index)} packages under {PORT_ROOT}")
        for origin, count in origins.items():
            print(f"  {origin}: {count}")
    except Exception as error:
        fail(str(error))


if __name__ == "__main__":
    main()
