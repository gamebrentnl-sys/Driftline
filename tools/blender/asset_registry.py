"""
asset_registry.py - the asset registry (assets/registry.json).

Every produced asset gets one entry:
    id            unique, e.g. "env.kit.reactor" or "wpn.kestrel.viewmodel"
    version       integer, bump when the export changes
    category      weapon | environment | material | character | vfx | ui
    source        script or .blend that builds it
    export        file the person imports (or "" for code-built assets)
    integration   generated | exported | imported | in-game   (only the person can
                  confirm "imported"; scripts never set it)
    dependencies  list of other asset ids
    stats         free-form numbers: tris, materials, textureSize, dimensions
    notes         known issues

Use from a build script:
    import asset_registry
    asset_registry.register("env.kit.reactor", category="environment",
        source="tools/blender/build_reactor.py", export="assets/models/Reactor.fbx",
        stats={"tris": 9000})
"""

import json
import os

REGISTRY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "registry.json")

_ALLOWED_FROM_SCRIPTS = {"generated", "exported"}


def load():
    if not os.path.exists(REGISTRY):
        return {"assets": {}}
    with open(REGISTRY) as f:
        return json.load(f)


def register(asset_id, category, source, export="", integration="exported", dependencies=None, stats=None, notes=""):
    data = load()
    old = data["assets"].get(asset_id, {})
    if integration not in _ALLOWED_FROM_SCRIPTS:
        raise ValueError("scripts may only record 'generated' or 'exported'")
    # Never downgrade a status the person confirmed.
    if old.get("integration") in ("imported", "in-game"):
        integration = old["integration"]
    changed = old.get("export") != export or old.get("stats") != (stats or {})
    data["assets"][asset_id] = {
        "version": old.get("version", 0) + (1 if changed or not old else 0),
        "category": category,
        "source": source,
        "export": export,
        "integration": integration,
        "dependencies": dependencies or [],
        "stats": stats or {},
        "notes": notes,
    }
    os.makedirs(os.path.dirname(REGISTRY), exist_ok=True)
    with open(REGISTRY, "w") as f:
        json.dump(data, f, indent=2, sort_keys=True)
        f.write("\n")
