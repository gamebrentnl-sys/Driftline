# Kestrel art direction study

`KestrelArtBible.blend` and `KestrelArtBible.fbx` are a rigged, original
development candidate based on the CC0 MakeHuman source listed in
`../review/inputs.json`. The six official visual references remain in the
owner's `C:/Users/Zeldr/Driftline/ArtDirection/` directory; they are not
included here. `tools/review/art_bible.py` authors the additional scarf, hair,
goggles and PBR maps. The 16 R15 bones and skin weights pass an FBX roundtrip
check. This candidate is not the shipped avatar.

## Art gate

The current front, side and face renders are in `review/`. They show clear
differences from the supplied Kestrel sheets: the hair is a sparse cap and
small knot, goggles lack a convincing padded housing, the scarf has little
volume, clothing lacks tailored seams and layered equipment, and the face and
material response need a stronger likeness. A Blender still is not evidence
of Studio material fidelity or animation quality. Do not replace the live
character until these are resolved and a Studio import is reviewed.

## Rebuild

1. Use the CC0 MakeHuman files from `../review/inputs.json` to run
   `tools/review/fit.py` and `tools/review/tailor.py` as described in
   `../review/README.md`.
2. Open the resulting `Study.blend` in Blender 5.2 background mode and run
   `tools/review/art_bible.py` to regenerate the `.blend`, `.fbx`, maps and
   `weights.txt` here.
3. Open `KestrelArtBible.blend` and run `tools/review/shots.py` with an output
   directory after `--` for the neutral, face and joint review renders.

The imported FBX would need material map verification, a pose and motion
review, first person sleeve and hand review, and a performance check in
Roblox Studio. No live or published asset uses this candidate yet.
