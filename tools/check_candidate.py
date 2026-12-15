import base64
import hashlib
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from zipfile import ZipFile


def contents(path):
    with ZipFile(path) as archive:
        names = archive.namelist()
        assert len(names) == len(set(names)), path
        assert all(re.fullmatch(r"(?:parts/)?[^/\\:]+\.(?:tex|json)", name) for name in names), path
        return {name: archive.read(name) for name in names}


def version(entry):
    assert re.fullmatch(r"\d+\.\d+\.\d+", entry["version"]), entry
    return tuple(map(int, entry["version"].split(".")))


candidate = Path(sys.argv[1])
published = Path(sys.argv[2]) if len(sys.argv) > 2 else None
with tempfile.TemporaryDirectory() as temporary:
    signature = Path(temporary) / "signature.bin"
    signature.write_bytes(base64.b64decode((candidate / "catalog.json.sig").read_bytes(), validate=True))
    subprocess.run(["openssl", "dgst", "-sha256", "-verify", str(candidate / "bundle-trusted-public.pem"),
                    "-signature", str(signature), str(candidate / "catalog.json")], check=True, stdout=sys.stderr)
index = json.loads((candidate / "catalog.json").read_bytes())
assert index["schemaVersion"] == 1
assert {entry["id"] for entry in index["entries"]} == {"ams-core", "zh-hant-math"}
old = {}
if published and (published / "catalog.json").exists():
    old = {entry["id"]: entry for entry in json.loads((published / "catalog.json").read_bytes())["entries"]}
changed = False
for entry in index["entries"]:
    assert entry["asset"] == f"texnova-{entry['id']}-{entry['version']}.zip"
    assert entry["resourceAbi"] == 1
    path = candidate / entry["asset"]
    data = path.read_bytes()
    assert len(data) == entry["bytes"] and hashlib.sha256(data).hexdigest() == entry["sha256"]
    files = contents(path)
    manifest = json.loads(files["manifest.json"])
    assert all(manifest[field] == entry[field] for field in ("id", "version", "packages"))
    assert manifest["sample"] == "main.tex" and "main.tex" in files
    for child in re.findall(rb"\\input\{([^}]+)\}", files["main.tex"]):
        name = child.decode("utf-8")
        assert name in files or name + ".tex" in files
    previous = old.get(entry["id"])
    if previous and files == contents(published / previous["asset"]):
        continue
    assert not previous or version(entry) > version(previous), f"Bump bundle version for {entry['id']}"
    changed = True
print(f"changed={str(changed).lower()}")
