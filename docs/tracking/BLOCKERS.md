# Blockers

Things that cannot be finished without something Claude doesn't have. Each lists what was done
anyway and exactly what is needed to continue. Updated by the integration thread on each re-scan.

| ID | Blocks | Blocker | Done so far | Needed to continue |
|---|---|---|---|---|
| X-01 | Custom sky (R-07), loading art, UI icons as images, decals, painted textures | Images must be uploaded to Roblox to get an asset ID. Claude can't upload and must not invent IDs | Built-in sky + `Clouds`; procedural textures saved in the repo | The person uploads the files (Studio → Asset Manager → Bulk Import) and pastes the IDs, or provides an Open Cloud API key (not authorized overnight) |
| X-02 | Imported meshes and materials (M-08, A-01..A-03, C-04, kit meshes) | Meshes/textures enter the game only through Studio's Import 3D / Asset Manager | FBX and texture files committed under `assets/`; step-by-step list in `docs/ASSET_IMPORT.md`; code falls back to placeholders when an asset is missing | The person runs the import list in the morning and saves the place |
| X-03 | Authored animations (A-09 reload/inspect clips, C-06 third-person set) | `Animation` assets need uploading to Roblox; Claude can't run Studio's animation editor | Procedural (code-driven) viewmodel animation; animation specs written by weapon/character threads | Person uploads exported animations (or approves an animator), then pastes IDs |
| X-04 | Real audio (S-02..S-06) | Sounds need uploading; no licensed sound library or audio-generation service is available | Audio architecture in code; synthesized placeholder sounds where the audio thread makes them | Person uploads the generated `.ogg` files or chooses licensed sounds from the Creator Store (free ones only; no purchases) |
| X-05 | Every "Tested" status, performance numbers (Q-01), multiplayer test (Q-05) | No Roblox Studio in Claude's environment; the person is asleep | CI checks format, lint and build only; pure-module unit tests being added (F-07) | The person plays the slice and runs Performance Stats + a 2-player local server test |
| X-06 | Server Authority movement (N-05) | Deliberately postponed until movement feel is final | — | Person's decision after more movement testing |

## Rules followed while blocked

- No asset IDs are invented; nothing is called "imported" until the person confirms it.
- No purchases, paid services, publishing or production changes.
- Work moves on to the next independent backlog item instead of waiting.
