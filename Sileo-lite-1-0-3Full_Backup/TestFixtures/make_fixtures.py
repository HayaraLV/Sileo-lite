#!/usr/bin/env python3
"""Build deterministic Sileo-lite test .deb artifacts and a signed test index.
Only test material: the Ed25519 key is fresh and never trusted by production.
Requires macOS `swift` for CryptoKit signing; packages are never installed to system paths."""
import io, json, os, subprocess, sys, tarfile, hashlib, base64
from pathlib import Path

ROOT = Path(__file__).resolve().parent
REPO = ROOT / "repo"
DEBS = REPO / "debs"
DEBS.mkdir(parents=True, exist_ok=True)

def tar_bytes(files, modes=None):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w", format=tarfile.USTAR_FORMAT) as tar:
        for name, data in files:
            info = tarfile.TarInfo(name)
            info.size = len(data); info.mode = (modes or {}).get(name, 0o644); info.mtime = 0
            info.uid = 0; info.gid = 0; info.uname = "root"; info.gname = "wheel"
            tar.addfile(info, io.BytesIO(data))
    return buf.getvalue()

def ar_bytes(members):
    out = bytearray(b"!<arch>\n")
    for name, data in members:
        header = f"{name:<16}{0:<12}{0:<6}{0:<6}{'100644':<8}{len(data):<10}`\n".encode()
        assert len(header) == 60
        out += header + data
        if len(data) % 2: out += b"\n"
    return bytes(out)

def build_deb(spec):
    manifest = {
      "schemaVersion": 1, "id": spec["id"], "name": spec["name"], "version": spec["version"],
      "author": spec["author"], "summary": spec["summary"], "runtime": spec["runtime"],
      "architectures": ["iphoneos-arm64", "all"], "permissions": spec.get("permissions", []),
      "minIOS": spec.get("minIOS", "27.0"), "config": spec.get("config", [])
    }
    if spec["runtime"] == "javascript": manifest["entryPoint"] = "SileoLite/main.js"
    files = [("SileoLite/manifest.json", json.dumps(manifest, sort_keys=True).encode())]
    if spec["runtime"] == "javascript":
        files.append(("SileoLite/main.js", spec["script"].encode()))
    for name, data in spec.get("files", {}).items(): files.append((name, data))
    control_dependencies = [f"firmware (>= {spec.get('minIOS', '27.0')})"]
    control_dependencies += [f"{pkg} ({constraint})" for pkg, constraint in spec.get("depends", [])]
    control = f"Package: {spec['id']}\nVersion: {spec['version']}\nArchitecture: iphoneos-arm64\nName: {spec['name']}\nAuthor: {spec['author']}\nDescription: {spec['summary']}\nMaintainer: {spec['author']}\nDepends: {', '.join(control_dependencies)}\n"
    postinst = b"#!/bin/sh\necho 'fixture postinst must never run' > /tmp/sileo-lite-postinst-ran\n"
    ctrl = tar_bytes([("control", control.encode()), ("postinst", postinst)], {"postinst": 0o755})
    data = tar_bytes(files)
    return ar_bytes([("debian-binary", b"2.0\n"), ("control.tar", ctrl), ("data.tar", data)])

SAFE = """log('fixture loaded');
function apply() {
  var enabled = r_pref_bool('enabled');
  var label = r_pref_str('label');
  if (enabled) {
    var cls = r_class('SpringBoard');
    var board = r_msg2(cls, 'sharedInstance', '0x0', '0x0', '0x0', '0x0');
    log(label + ' ' + board);
  }
}
apply();
"""
specs = [
 {"id":"com.sileolite.fixtures.library","name":"Lumen Core","version":"1.3.0","author":"Sileo-lite Labs","summary":"Shared safe JavaScript fixture with live configuration.","runtime":"javascript","script":SAFE,"permissions":["remote-call","configuration"],"changelog":"Initial fixture release with safe bridge calls.","popularity":92,"config":[{"key":"enabled","title":"Enable Lumen","type":"toggle","defaultValue":"true"},{"key":"label","title":"Scene label","type":"text","defaultValue":"Aurora"}]},
 {"id":"com.sileolite.fixtures.aurora","name":"Aurora Accent","version":"2.1.0","author":"Sileo-lite Labs","summary":"Dependency-bearing fixture that demonstrates validated configuration and RemoteCall inspection.","runtime":"javascript","script":SAFE,"permissions":["remote-call","configuration"],"depends":[["com.sileolite.fixtures.library", ">= 1.3.0"]],"populate":[("accent","#72A7FF")],"changelog":"Adds a colour selector and exercises dependency resolution.","popularity":88,"config":[{"key":"accent","title":"Accent colour","type":"color","defaultValue":"#72A7FF"},{"key":"intensity","title":"Intensity","type":"slider","defaultValue":"0.6","minimum":0.0,"maximum":1.0,"step":0.05},{"key":"style","title":"Style","type":"picker","defaultValue":"Soft","options":["Soft","Crisp","Glass"]}]},
 {"id":"com.sileolite.fixtures.quietnotes","name":"Quiet Notes","version":"1.0.0","author":"Sileo-lite Labs","summary":"App-local configuration fixture; no system preference domain is modified.","runtime":"configuration","popularity":32,"changelog":"Configuration-only package.","config":[{"key":"message","title":"Startup note","type":"text","defaultValue":"Take a breath."}]},
 {"id":"com.sileolite.fixtures.palette","name":"Night Palette","version":"1.2.0","author":"Sileo-lite Labs","summary":"Resource-only fixture stored inside the managed app container.","runtime":"resource","files":{"SileoLite/Resources/palette.json":b'{"background":"#070A11","accent":"#72A7FF"}'},"popularity":28,"changelog":"Example resource-only package."},
 {"id":"com.sileolite.fixtures.unstable","name":"Unstable Selector","version":"0.9.0","author":"Security Fixture","summary":"High-risk research fixture with a computed Objective-C selector.","runtime":"javascript","script":"var parts=['res','pring']; var selectorName=parts.join(''); r_msg2(1, selectorName, 0, 0, 0, 0);\n","permissions":["remote-call"],"popularity":12,"changelog":"Intentionally Suspicious; never use on a real device."},
 {"id":"com.sileolite.fixtures.danger","name":"Dynamic Eval Fixture","version":"0.1.0","author":"Security Fixture","summary":"Critical fixture that must be blocked by static analysis.","runtime":"javascript","script":"eval('1 + 1');\n","permissions":["remote-call"],"popularity":4,"changelog":"Intentionally Blocked test input."},
 {"id":"com.sileolite.fixtures.native","name":"Native Injection Fixture","version":"1.0.0","author":"Runtime Fixture","summary":"Must be rejected because no native injection runtime exists.","runtime":"native-library","files":{"SileoLite/payload.dylib":b'\xcf\xfa\xed\xfe' + b'\x00'*60},"popularity":2,"changelog":"Intentionally unsupported native type."},
 {"id":"com.sileolite.fixtures.future","name":"Future OS Fixture","version":"9.0.0","author":"Compatibility Fixture","summary":"Requires an unavailable future iOS version and must fail compatibility.","runtime":"javascript","script":"log('future');\n","minIOS":"99.0","config":[],"popularity":1,"changelog":"Intentionally incompatible OS requirement."},
]

entries = []
for spec in specs:
    data = build_deb(spec)
    name = spec["id"] + ".deb"
    (DEBS / name).write_bytes(data)
    entries.append({
      "package": spec["id"], "name": spec["name"], "version": spec["version"], "architecture": "iphoneos-arm64",
      "filename": "debs/"+name, "sha256": hashlib.sha256(data).hexdigest(), "size": len(data),
      "author": spec["author"], "maintainer": spec["author"], "description": spec["summary"], "section": "Tweaks" if spec["runtime"]=="javascript" else "Utilities",
      "sileolite-runtime": spec["runtime"], "sileolite-minios": spec.get("minIOS", "27.0"),
      "sileolite-popularity": spec["popularity"], "sileolite-updated": "2026-12-28T12:00:00Z",
      "sileolite-permissions": ", ".join(spec.get("permissions", [])), "sileolite-changelog": spec["changelog"],
      "depends": ", ".join(f"firmware (>= 27.0)" + "".join(f", {pkg} ({constraint})" for pkg, constraint in spec.get("depends", [])) for _ in [0])
    })
# A deliberately corrupt checksum fixture: real artifact, wrong expected hash.
data = build_deb(dict(specs[0], id="com.sileolite.fixtures.corrupt", name="Corrupt Checksum Fixture", summary="Hash mismatch must reject before installation.", config=[]))
(DEBS/"corrupt.deb").write_bytes(data)
entries.append({"package":"com.sileolite.fixtures.corrupt","name":"Corrupt Checksum Fixture","version":"1.0.0","architecture":"iphoneos-arm64","filename":"debs/corrupt.deb","sha256":"0"*64,"size":len(data),"author":"Integrity Fixture","description":"Intentional SHA-256 mismatch.","section":"Tweaks","sileolite-runtime":"javascript","sileolite-minios":"27.0","sileolite-popularity":0,"sileolite-updated":"2026-12-28T12:00:00Z","depends":"firmware (>= 27.0)"})
index = json.dumps({"schemaVersion":1,"name":"Sileo-lite Local Test Repository","packages":entries},sort_keys=True,separators=(",",":")).encode()
sig = json.loads(subprocess.check_output(["swift", str(ROOT/"sign_ed25519.swift")], input=index))
(REPO/"index.json").write_bytes(index)
(REPO/"index.json.sig").write_text(sig["signature"])
(REPO/"publickey.txt").write_text(sig["publicKey"]+"\n")
(ROOT/"README.md").write_text(f"""# Sileo-lite test fixtures\n\nGenerated by `python3 make_fixtures.py` (macOS: uses `swift` + CryptoKit). Files in `repo/` are real ar/tar .deb data containers and a detached-Ed25519 signed JSON index. No maintainer scripts are executed: the fixture postinst is deliberately present but must never run.\n\n- Public key: `{sig['publicKey']}`\n- Signed index: `repo/index.json` + `repo/index.json.sig`\n- Serve over HTTPS for a device (HTTP is permitted only for localhost), enter the `index.json` URL and public key in Add repository.\n- Built-in scenarios: safe JS, dependencies, configuration, resource-only, Suspicious, Blocked, native runtime rejected, incompatible iOS, corrupt SHA-256, isolated postinst, unreachable URL (`/offline`).\n- Local import: copy the `.deb` into the app's Documents folder (Files → On My iPhone → Sileo-lite) or choose it with Settings → Sileo-lite → Import Local .deb…. The same `Depends` metadata is present in each `.deb` control file. Import `library` (Lumen Core) before `aurora` (Aurora Accent) when the dependency is not installed yet.\n\nInteractive smoke server for localhost only: `python3 -m http.server 8787 --directory repo` (then use `http://127.0.0.1:8787/index.json` from a local-host client; do not expose HTTP to the internet).\n""")
print("wrote", len(entries), "records; public key", sig["publicKey"])
