# Kestrel AR v3 sheet (Vanta Arms KR-7)

Reference sheet of spec 09 section 8.1, written before the HIGH detail. The blockout render
`assets/renders/weapons/Kestrel_sheet.png` is LOW only with flat colours: left, fp, 3/4, inspect,
top, front, rear and the 64 px silhouette. `python tools/blender/build_kestrel.py --blockout`
(about 20 s) rebuilds it.

## Gate

- **Silhouette distinctness (spec 4.6, IoU <= 0.65 between the three guns):** not measurable yet,
  because Wisp and Breaker are still v1 builds that W2 and W3 replace. The Kestrel keeps the
  proportions of v2 (3.28 stud long, 5 primary masses), so its silhouette against the old Wisp and
  Breaker is as distinct as before. W2/W3 must run the check against this sheet.
- **Markers:** all v2 markers are within 0.0000 stud of the old values (table in
  `assets/models/Kestrel_report.md`). `Marker_LeftHandFwd`/`Marker_LeftHandUp` are new.

## Design

Original design: a gas-piston rifle with a "flux" assist coil in a ventilated shroud.

| Mass | Shape | Material |
|---|---|---|
| Upper receiver | two-view (rear narrows 0.112 to 0.13 wide, front step down), chamfered top edges, bolted left plate, ejection port right | GunmetalAnodised, plates VantaNavy |
| Lower receiver + magwell | flared lip, mag release, selector (gold lever) | BlackPolymer, DarkSteel lip |
| Handguard | octagonal shroud, 0.356 wide at the support hand narrowing 8 % to the muzzle, navy side panels with 4 angled slits each, one cyan coil band behind them | GunmetalAnodised, VantaNavy |
| Stock | skeleton frame, cheek riser, ribbed rubber pad, sling loop | BlackPolymer, Rubber |
| Magazine | slight forward curve, ribbed lower third, gold floor plate and witness stripe, cyan round window | BlackPolymer, VantaGold |

Tertiary clusters: receiver left (6 hex screws, stencils `KR-7`, `KESTREL`, `VANTA ARMS · DL-0427`,
chevron, charging slot with gold-tipped handle, 2 pins), top and sight (T-rail teeth, aperture ring
with wings, post with a cyan insert, elevation dial with knurl), magwell and mag (lip, release,
witness stripe, rivets), handguard (stencil `FLUX COIL 5.7`, 8 screws, gold chevron).

Hands contract: grip shape and root unchanged; handguard 0.356 wide where `Marker_LeftHand` sits.
