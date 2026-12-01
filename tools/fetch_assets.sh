#!/usr/bin/env bash
# Fetches the Synty models named in data/kit.json (or the manifest given as $1) from the
# owner's asset server into the git-ignored assets/synty/. They are licensed to the owner,
# not to the public, so they are never committed; without them the game draws plain boxes.
# Each glTF's buffers and textures come with it, and what the cooked files get wrong for
# Godot is patched. Afterwards run the import:
#   tools/fetch_assets.sh && godot --headless --import
# ASSET_SERVER overrides the server named in the manifest.
set -euo pipefail
cd "$(dirname "$0")/.."

MANIFEST="${1:-data/kit.json}" python3 -I - <<'PYEOF'
import json, os, sys, urllib.request, urllib.parse

MANIFEST = os.environ["MANIFEST"]
DEST = "assets/synty"
man = json.load(open(MANIFEST))
server = os.environ.get("ASSET_SERVER") or man["server"]

def paths_of(node):
    """Every string in the manifest that names a model on the server."""
    if isinstance(node, str):
        if node.startswith("assets/") and node.endswith((".gltf", ".glb")):
            yield node
    elif isinstance(node, list):
        for v in node:
            yield from paths_of(v)
    elif isinstance(node, dict):
        for v in node.values():
            yield from paths_of(v)

seen, missing, fetched = set(), [], 0

def local(server_path):
    # server: assets/<Pack>/...   local: assets/synty/<Pack>/...
    return os.path.normpath(os.path.join(DEST, server_path[len("assets/"):]))

def get(server_path):
    global fetched
    fs = local(server_path)
    if os.path.isfile(fs):
        return fs
    os.makedirs(os.path.dirname(fs), exist_ok=True)
    url = server + "/" + urllib.parse.quote(server_path)
    with urllib.request.urlopen(url, timeout=60) as r:
        data = r.read()
    with open(fs + ".part", "wb") as fh:
        fh.write(data)
    os.replace(fs + ".part", fs)
    fetched += 1
    return fs

def ensure(server_path):
    server_path = os.path.normpath(server_path)
    if server_path in seen:
        return
    seen.add(server_path)
    try:
        fs = get(server_path)
    except Exception as e:
        missing.append(server_path)
        print("  MISS %s (%s)" % (server_path, e), file=sys.stderr)
        return
    if fs.endswith(".gltf"):
        try:
            d = json.load(open(fs))
        except Exception:
            return
        base = os.path.dirname(server_path)
        for section in ("buffers", "images"):
            for item in d.get(section, []):
                uri = item.get("uri")
                if uri and not uri.startswith("data:"):
                    ensure(os.path.join(base, urllib.parse.unquote(uri)))

for p in paths_of(man):
    ensure(p)

# Patch what Godot reads wrongly: blended cut-outs become alpha-tested, texture indices out
# of range are clamped, and an emissive colour with no emissive texture is dropped (it
# washes a model out white).
patched = 0
for root, _, files in os.walk(DEST):
    for f in files:
        if not f.endswith(".gltf"):
            continue
        fs = os.path.join(root, f)
        g = json.load(open(fs))
        changed = False
        top = max(len(g.get("images", [])) - 1, 0)
        for mat in g.get("materials", []):
            if mat.get("alphaMode") == "BLEND":
                mat["alphaMode"] = "MASK"
                mat.setdefault("alphaCutoff", 0.5)
                changed = True
            bct = mat.get("pbrMetallicRoughness", {}).get("baseColorTexture")
            if bct is not None and bct.get("index", 0) > top:
                bct["index"] = top
                changed = True
            if "emissiveFactor" in mat and "emissiveTexture" not in mat:
                del mat["emissiveFactor"]
                changed = True
        if changed:
            json.dump(g, open(fs, "w"))
            imp = fs + ".import"
            if os.path.exists(imp):
                os.remove(imp)
            patched += 1

size = sum(os.path.getsize(os.path.join(r, f)) for r, _, fs in os.walk(DEST) for f in fs if not f.endswith(".import"))
print("%d files (%d fetched now, %d patched), %.1f MB in %s" % (len(seen), fetched, patched, size / 1048576.0, DEST))
if missing:
    print("%d files missing" % len(missing), file=sys.stderr)
    sys.exit(1)
print("now run: godot --headless --import")
PYEOF
