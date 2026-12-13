# Weapon pipeline v2 (spec 09 task W0)

The Blender pipeline every rebuilt gun (W1 Kestrel, W2 Wisp, W3 Breaker) uses. Spec:
[docs/specs/weapon-models.md](../specs/weapon-models.md) sections 6 and 9. It does what a AAA
hard-surface artist does in Maya + Marmoset + Substance, scripted in `bpy` + `numpy`:

```
recipes (hardsurface.Part)  ->  HIGH (soft 4-seg bevels, floaters, material IDs)
                            ->  LOW  (chamfers, weighted normals, hard edges = UV borders)
LOW  -> one UV sheet (equal density, x1.25 camera side/top, 16 px padding at 4K)
HIGH -> LOW Cycles bakes: normal, AO, material ID, position, world normal  (bake_maps.py)
maps -> numpy composer: base, breakup, scratches, chips, grime, dust, polish, stencils, emissive
     -> <Name>_Gun_{Color,Normal}.png (4K) + {Roughness,Metalness,Emissive}.png (2K)
LOW + textures -> FBX with custom normals (weapon_kit.export_weapon_v2) + report v2
review renders (3 rigs, config-driven framing) -> weapon_metrics.py
```

The v1 helpers (`weapon_kit.export_weapon`, `driftline_pbr`) stay until W3 has landed;
`build_kestrel.py`, `build_wisp.py`, `build_breaker.py` still build with them unchanged.

## Files

| File | What |
|---|---|
| `tools/blender/hardsurface.py` | Shape recipes (`two_view`, `revolve`, `rounded_rect_prism`, `chamfer_box`, `slot_row`, `hex_pocket`, `rail`, `inset_panel`, `chamfer_top`), floaters (`screw_hex`, `screw_torx_like`, `pin`, `rivet`, `spring`, `cable`, `knurl_patch`, `vent_grille`, `label_plate`, `stencil_text`, `chevron_mark`, `bolt_face`), HIGH/LOW build, buried-face removal, UVs + density report |
| `tools/blender/bake_maps.py` | HIGH -> LOW bakes (exploded per group, one selected-to-active pass), coverage/weight raster, miss check + `bake_debug.png` |
| `tools/blender/texture_composer.py` | Pure numpy composer, 3D value noise, curvature from the normal map, stats |
| `tools/blender/weapon_materials.py` | Material library (section 7.1), palettes (7.2), wear profiles, limits (4.5). Pure Python |
| `tools/blender/weapon_kit.py` | `export_weapon_v2`, `report_v2` (v1 functions untouched) |
| `tools/blender/weapon_preview.py` | `render_v2` (rigs `neutral`, `roblox_day`, `interior`; shots `fp`, `ads`, `inspect_left`, `side`, `top`, `front`, `3q`, `detail_receiver`, `detail_sight`), `contact_sheet`, `read_config` (v1 `render` untouched) |
| `tools/art/weapon_metrics.py` | Render metrics of section 4.6 (+ silhouette strip / IoU) |
| `tools/blender/build_calibration.py` | The W0 calibration receiver (v2 and v1 for comparison) |
| `tools/blender/selftest.py`, `tests/blender/test_texture_composer.py` | Composer unit tests (numpy + Pillow only; run in CI) |

## Running

```
uv venv -p 3.11 && uv pip install bpy numpy pillow      # bpy 5.0.1, Cycles CPU
python tools/blender/selftest.py                         # 8 composer tests, ~1 s
python tools/blender/build_calibration.py --render       # v2 build + bakes + renders + report
python tools/blender/build_calibration.py --pipeline v1 --render && python tools/blender/build_calibration.py --compare
python tools/blender/build_calibration.py --renders-only # re-render from build/calibration/Calibration.blend
```

Outputs that get committed: `assets/renders/weapons/Calibration_*.jpg` (+ contact sheet, silhouette
strip, `Calibration_v1_vs_v2.jpg`) and `assets/models/Calibration_report.md`. Everything else
(FBX, textures, bake maps as `.npz`, RGBA renders) goes to `build/` (git-ignored): the calibration
block is a test piece, not a game asset.

## How a gun build uses it (W1-W3)

```python
import driftline_kit as kit, hardsurface as hs, weapon_kit, weapon_preview as wp
kit.reset_scene(); hs.reset()
rec = hs.Part("upper", group="Gun", material="GunmetalAnodised")       # look defaults to "Body"
rec.two_view(side=[(z, y), ...], top=[(z, x), ...]).chamfer_top(0.018)
rec.inset_panel("-x", (z0, y0, z1, y1), depth=0.012, lip=0.004, material="VantaNavy", surface=x)
rec.cut(hs.slot_row(...)).edges(radius=0.014, small=0.006)
hs.floater(rec, hs.screw_hex(0.016), at=(x, y, z), normal=(-1, 0, 0), material="DarkSteel")
glow = hs.Part("coil", group="Gun", material="Emit", look="Glow")       # untextured Neon part
lows, highs = hs.build_all()                                            # {"Gun_Body": obj, ...}
result = weapon_kit.export_weapon_v2("Kestrel", lows, highs, MARKERS, "assets/models", "Kestrel",
                                     compose_options=dict(contacts=[...], exposure_points=[...]))
weapon_kit.report_v2(result, "assets/models/Kestrel_report.md", previous_markers=OLD_MARKERS)
```

- Mesh names stay `<Group>_<Look>`; every `Part` with the same group + look is joined into one
  MeshPart (custom normals survive the join). Looks `Glow`/`Glass`/`Lens` stay untextured.
- Keep each MeshPart at most 19,500 triangles: split big groups over looks (`Gun_Body`,
  `Gun_Furniture`, ...). All textured looks share the one `<Name>_Gun` sheet.
- Material per face comes from the part (`material=`), from a cutter/union (`material=` on the
  shape: the recess floor of an inset panel) or from a floater. Floaters are HIGH only.
- Cuts narrower than 0.02 stud or shallower than 0.012 stud are HIGH only (they come from the
  bake); pass `low=True/False` on a shape to force it.
- `contacts` (handling polish) and `exposure_points` (extra wear) are design-space points with a
  radius; use the grip sides, support-hand area, mag base, charging handle, muzzle, stock heel.

## Numbers measured in W0 (container, 4 CPU)

| Run | UV | Bake (5 maps) | Compose | Total |
|---|---|---|---|---|
| Calibration, 2048 sheet | 12 s | 89 s | 23 s | 124 s (+ ~5 min renders) |
| Calibration, 4096 sheet | 37 s | 421 s (75-100 s per map) | 68 s | 528 s |

Bake time scales with the sheet size much more than with the HIGH triangle count; a rifle at 4K
should stay well inside the 25-minute budget.

## Decisions and deviations from spec 09 (W0)

1. **Calibration sheet is 2048, not 4096.** The block has 1.96 stud² of surface (a rifle ~11.5),
   so 4K gave 2000+ px/stud (2x the target). At 2048 with the same relative padding (8 px) it is
   1061 px/stud, which is the density a rifle gets at 4K. The 4K path was run as well (timings
   above). Guns use 4096 (the default of `export_weapon_v2`).
2. **UV islands = smart project (66 deg) + split at hard edges**, no re-unwrap. An angle-based
   re-unwrap with seams = hard edges + island borders packed at only 43-50 %. Hard edges between two
   pieces larger than `HARD_SPLIT_MIN_AREA` (0.02 stud²) are split into separate islands; smaller
   pieces (slot walls, caps, short steps) stay attached because splitting all of them drops the
   sheet use below the 65 % hard limit. The report lists how many hard edges stay inside islands.
   UV use on the calibration block is 67 % (hard limit 65 % passes, target 70 % missed); a gun's
   larger panels pack better, W1 must check its own number.
3. **Padding** = the gap between islands (16 px at 4K, scaled with the sheet size), so each island
   owns at least 8 px of bake margin.
4. **ID map**: R = material ID / 31, G = ID of the surface under a floater, B = coverage, decoded
   by rounding to the nearest valid ID (an exact nearest-colour decode). The G channel lets worn
   stencil paint show the paint it was sprayed on.
5. **Grime** uses `(1 - AO) x (0.4 + 1.6 x concave)` instead of a plain product, which was almost
   zero everywhere (AO and concavity rarely peak on the same texel).
6. **"Raw metal 150-215"** is checked on BareSteel and chip cores only. DarkSteel (parkerised,
   88 sRGB in section 7.1) is a finish, not raw metal; the two sections of the spec conflict there.
7. **LOW chamfers** are chosen by bevel radius (>= 0.009) and straight edge-chain length
   (>= `small_below`), not by silhouette/camera visibility.
8. **Buried faces**: LOW faces completely inside another part (barrel end in the receiver) are
   deleted before UVs; they cannot be seen and only caused projection misses (0.9 % -> 0.33 %).
9. **Scratches** run along the three design axes weighted by how much the axis lies in the
   surface (a single fixed orientation made cell-like blobs on side faces). Chips are despeckled
   with a 1 px blur before the threshold search (single-texel chips read as jagged dashes).
10. **`roblox_day` rig**: sun height from `LightingPresets.Frontier` ClockTime/GeographicLatitude
    (equinox), azimuth fixed front-left of the camera (the player turns, so only the height is
    meaningful); sky dome from OutdoorAmbient + EnvironmentDiffuseScale x Atmosphere colour;
    exposure from ExposureCompensation. An approximation until it is checked against a Studio
    screenshot.
11. **Highlight continuity** counts only silhouette edges that face the light hemisphere (up or
    left on screen); underside silhouettes in a top-lit scene cannot carry a highlight.
12. **Calibration misses some render targets** (see the report): neutral L* p50 23.9 (target
    24-40), roblox_day L* p95 44.7 (hard fail < 45) and highlight continuity 21 % (hard fail
    < 40 %). The material values come straight from section 7.1: `GunmetalAnodised` is base 46 sRGB
    with metalness 0.85, which gives a specular reflectance of only ~3 %, so the large metal faces
    cannot catch the bright highlights the targets ask for. Open question for W1 (judge it on the
    real Kestrel first): either lower its metalness so it behaves like a dark coating (dielectric
    Fresnel highlights) or raise its base colour; or relax the daylight targets.
13. Signal colour on the calibration block is 0.93 % (target 1-3 %, not a hard fail).

## bpy 5.0 notes (things that silently go wrong)

- `mesh.shade_smooth()` after the bevel/weighted-normal steps wipes the custom normals: call it
  before.
- Bevel `face_strength_mode` values are `FSTR_NONE/NEW/AFFECTED/ALL`; with `FSTR_ALL` plus a
  WeightedNormal modifier with `use_face_influence=True` the big flat faces keep their exact face
  normal. Without it, large booleaned n-gons get 4-15 degree shading gradients that the normal bake
  then "fixes" with diagonal streaks.
- Corner normals: `mesh.corner_normals[i].vector`.
- `import bpy` must come before `import bmesh` (bake_maps.py only imports bpy).
- `bpy.data.meshes.new_from_object(..., preserve_all_data_layers=True, depsgraph=dg)` keeps the
  `mat_id` face attributes through modifier application; EXACT booleans carry the cutter's face
  attributes onto the faces it creates.
- FBX: `mesh_smooth_type="OFF"` writes the custom normals as-is. Studio check S2 (edges smooth,
  not facetted) is still open; fallback per spec section 11.
