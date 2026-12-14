# Kestrel / Free Couriers · development study

Concept.png is an original generated reference. The mesh remains under development. The reference shows inconsistent glove coverage and a smaller packed hairstyle than the current test. Approval is open at every art gate.

## Legacy inspection

The lobby override from b6e0541 is a custom Python assembly in tools/courier/model.py. Its seven rigid surfaces have 31,012 triangles, no UV layer, no image textures, no skin weights and a shared SmoothPlastic response. Independent closed sweeps, caps and overlapping shells give the character ball-like hair, projecting eyes, tubular pants and rigid cuffs. Elbows pivot separately. Feet, fingers and expression are fixed. The Roblox avatar supplies the initial preview, then the assembly replaces it. The match fallback in assets/models/KestrelBody.fbx is a separate skinned, helmeted character. Its rig model remains useful.

## Sources and license

The MakeHuman community released its MPFB asset data under CC0. See [asset scope](https://github.com/makehumancommunity/mpfb2/blob/0bf1118c5918b60c6f86c7ad7f05fa3cf1012613/LICENSE.md) and LICENSE.ASSETS.md. No MPFB application code was incorporated. The study uses the adult young morph, an athletic build and the game-engine weight set. See inputs.json for upstream paths. The [system pack](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) provides the fitted male_casualsuit05 garment, young adult dark skin, ponytail01, eyebrow005, eyelashes01, low-poly eyes and brown iris. Short gloves and ankle boots by MRT / Toigo come from [gloves01](https://static.makehumancommunity.org/assets/assetpacks/gloves01.html) and [shoes01](https://static.makehumancommunity.org/assets/assetpacks/shoes01.html), both CC0. The boot and glove files also declare CC0 internally.

## Production record

Fetch the files in inputs.json into a flat input directory, respecting the supplied filenames. Use a separate output directory. With Blender 5.2 in background mode run tools/review/fit.py with the input and output directories after --. Generate the maps with Python, Pillow and numpy using tools/review/weave.py assets/models/review/maps. Open Fit.blend in Blender background and run tools/review/tailor.py with the output directory after --. From Study.blend run tools/review/export.py and tools/review/shots.py separately, giving shots.py the output directory. The old model uses tools/review/neutral.py with the JSON plus adjacent .pose from tools/courier/check.luau and an output path.

Origin is HumanoidRootPart. Scale is about 6.03 studs. The fitted clothing carries interpolated R15 weights. The pack, strap, guards and boot hardware use rigid attachments. The 21 skinned batches total 69,046 triangles. The Blender study uses 512-square tileable albedo, normal, roughness and metalness maps with separate textile, lining, webbing, hide, gasket, paint, metal and optical responses. Skin, eyes and hair use supplied image colors with scalar roughness. The Blender tint on hair and transparency on cards require material inspection after import. There is no facial rig or dedicated skin roughness bake. The wrist reinforcement, boot construction, shoulder transition, cloth tension, hairline, finger articulation and strap contact require further work. The seven posed stills are joint stress tests. Floor contact, root motion, full animation cycles and first-person gameplay were not validated.

## Studio review path

The optional art-review argument in tools/range/assemble.luau sets ReplicatedStorage.KestrelArtReview on a local review place only. This switches the lobby to the actual hangar with industrial flooring and bypasses the rejected Courier overlay. For an offline Studio test, import KestrelStudy.fbx with skinned custom rig and preserved bone names into a model named KestrelStudy directly under ReplicatedStorage. Keep all Body_ names, the 16 bones and SurfaceAppearance on each mesh. Check maps and alpha before starting Play. The imported asset is separate from the RBXL. The loader falls back to existing armor if the import is missing or incomplete. Only the local preview and Proving Yard use the candidate. A published client ignores the flag. Keep Studio-owned art separate. No publishing or asset upload is part of this test.

Studio import, lighting, material bindings, cost, in-game captures, first-person sleeves and final artistic approval are outstanding. No production replacement is authorized by this study.
