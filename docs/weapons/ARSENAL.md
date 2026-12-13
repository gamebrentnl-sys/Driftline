# Driftline arsenal

The long-term weapon backlog: 24 original weapons from six fictional manufacturers.
Three are built (meshes, baked PBR textures, viewmodel, gunplay). The other 21 are
**concepts only**: spec sheets for future production, with no models, sounds or stats yet.

| Status | Meaning |
|---|---|
| **Built** | Blender build script + FBX with baked textures in `assets/models/`, review renders in `assets/renders/weapons/`, playable with stats in `GunplayConfig`. Needs the Studio import in `docs/ASSET_IMPORT.md` to show the mesh (block placeholder until then). |
| **Concept** | Design spec below. No mesh, no sound, no stats. |

Gameplay rule for every future weapon: stats, recoil and fire modes are designed and tuned in
the gunplay thread first; this sheet only fixes looks, animation and audio needs.

## Shared rules

**Scale and ergonomics.** Studs, gun points -Z, Y up. Every long gun uses the same pistol grip
(`weapon_kit.pistol_grip`) with its top at the origin, so the right hand pose fits every weapon;
the support hand position is the `LeftHand` marker. Receiver width 0.24–0.32 studs, length
1.6–3.4 studs including stock. Iron sight aim point between 0.3 and 0.4 studs above the root.

**Mesh groups the viewmodel animates.** `Gun`, `Guard` (rigid), `Mag` (reload), `Bolt` (cycles
per shot, locks back on empty), `Charge` (charging handle on empty reloads), `Trigger`
(pivot at `Marker_Trigger`), `Pump` (pump action, carries the support hand), `LeftArm`,
`RightArm`. Markers: `Root`, `Front`, `Top` (required), `Aim`, `Muzzle`, `Eject`, `MagGrab`,
`LeftHand`, `Charge`, `Trigger`, `Counter`.

**Materials (one family).** Looks: `Body` (painted steel in the weapon's main color), `Accent`
(painted plates), `Dark` (anodised gunmetal), `Polymer` (dark tactical polymer), `Metal`
(brushed steel), `Rubber` (knurled grip rubber), `Brass`, `Shell`, `Glow` (Neon, untextured,
driven by the game), `Glass` (untextured, transparent). All non-glow parts of a weapon are baked
into one 2048² texture set (`<Weapon>_Gun_Color/Normal/Roughness/Metalness.png`), arms into a
1024² neutral set tinted per hero.

**Wear language.** Paint chips on exposed edges revealing bare steel, grime in cavities, polished
contact points, fine paint grain. Wear amount per manufacturer (below).

**Energy.** Driftline guns are chemically fired with an energy-assisted "flux" chamber. Glow is
controlled: a coil or strip, a sight dot and a mag window, never whole panels. Coil heat goes
cyan to white under sustained fire. Low ammo turns indicators amber.

**Attachment mounts** (gunplay names): `OpticMount`, `MuzzleMount`, `MagMount`, `StockMount`,
`ModuleMount`. Each concept lists which it has.

**Budgets.** First-person weapon 8–20k triangles total (arms extra, ~6k), no mesh over 20k.
Third-person/world model: 2–4k triangles, one 512² texture set, no arms, no moving parts except
the mag.

## Manufacturers

| Manufacturer | Personality | Palette | Wear | Shape language |
|---|---|---|---|---|
| **Vanta Arms** | Precision military, the "hero" brand | deep blue, signal yellow, cyan energy | medium | chamfered slab receivers, layered side plates, chevron notches |
| **Halcyon Dynamics** | Compact urban energy tech | graphite, cyan paint, white trim | low | hexagonal motifs, tight rounded bevels, vented shrouds |
| **Brask Heavy Industries** | Over-built frontier hardware | burnt bronze, yellow plates, red shells | heavy | thick walls, exposed fasteners, ribbed polymer, heat shields |
| **Korrin Fieldworks** | Rugged, cheap, repairable | olive drab, safety orange, bare steel | heavy | tube frames, welded brackets, straps, drums |
| **Solace Arc Systems** | Clean energy research spin-off | off-white ceramic, teal, black glass | very low | smooth monocoque shells, recessed light lines, floating rings |
| **Meridian Ordnance** | Long-range specialists | slate grey, oxide red, brass | low | long straight lines, skeletonised stocks, big optics |

## Built weapons

### Kestrel AR — Vanta Arms KR-7 · assault rifle · **Built**
- **Silhouette:** mid-length rifle with a deep magwell, octagonal handguard with three coil
  windows, short skeleton stock, tall front sight tower.
- **Mechanical language:** two-layer yellow side plates with a chevron notch, recessed hex screws,
  vent row above the plates, flared magwell, fluted barrel, three-port brake.
- **Palette / materials:** deep blue painted steel (Body), signal yellow (Accent), gunmetal
  (Dark), polymer lower and stock, brushed barrel and heat-sink fins, knurled rubber grip, cyan
  coil rings.
- **First person:** left side faces the camera: engraving `KESTREL KR-7 / VANTA ARMS DL-0427`,
  charging handle, live ammo screen at the rear of the receiver, glowing mag window.
- **Sights:** original flip aperture with protective wings + hooded front post with a cyan dot;
  thin cyan ring around the peep for fast acquisition.
- **Attachments:** OpticMount (top rail), MuzzleMount, MagMount, StockMount.
- **Animations:** reload tilts the gun toward the support hand, mag drops with a small rotation,
  new mag seats with a knock; empty reload adds a charging-handle pull and the bolt is locked back
  until then. Equip rises with overshoot. Inspect shows the left side, flips to the right, taps
  the mag. Fire: bolt cycles, trigger pulls, coil heats.
- **Muzzle flash / tracer:** short cyan-white star flash, thin cyan tracer.
- **Audio needs:** punchy mid transient with an electric "zip" layer, bolt clack, mag out/in,
  charging handle, coil whine on sustained fire, empty click. 1P, 3P and distant variants.
- **Skins:** paint (Body/Accent swap), wear level, coil color, engraving text.
- **Files:** `tools/blender/build_kestrel.py`, `assets/models/Kestrel.fbx`,
  `assets/models/textures/Kestrel_*`, `assets/models/Kestrel_report.md`.

### Wisp SMG — Halcyon Dynamics SM-3 · submachine gun · **Built**
- **Silhouette:** short boxy receiver, straight vertical mag, round vented barrel shroud, folding
  wire stock, hexagonal reflex sight on top.
- **Mechanical language:** cyan hand-stop panels with ribs, hex heat-sink shroud vents,
  compensator with top ports, front hand stop under the shroud.
- **Palette / materials:** graphite anodised receiver, cyan paint, gunmetal, polymer mag,
  brushed wire stock, glass lens, cyan holo dot.
- **Sights:** original hex-frame reflex sight with glass lens and holo dot at the aim point.
- **Attachments:** OpticMount (sight is removable), MuzzleMount, MagMount, StockMount.
- **Animations:** fast reload (mag straight down, palm slap), charging knob on empty, quick equip
  with a wrist flick, inspect rotates to show the sight. Very fast bolt cycle.
- **Muzzle flash / tracer:** small pale-blue flash, short faint tracer.
- **Audio needs:** high, fast "brrrt" with a light electric tick, high-pitched mechanism.
- **Files:** `tools/blender/build_wisp.py`, `assets/models/Wisp.fbx`, textures `Wisp_*`.

### Breaker SG — Brask Heavy Industries SG-12 · pump shotgun · **Built**
- **Silhouette:** heavy receiver, thick barrel under a vented heat shield, magazine tube with a
  yellow cap, ribbed pump with yellow bands, solid stock with a cheek riser.
- **Mechanical language:** exposed fasteners, side-saddle with four red shells, yellow armour plate
  with vent slots, barrel/tube clamp, ghost-ring rear sight.
- **Palette / materials:** burnt bronze painted steel, signal yellow, gunmetal, polymer, red
  shell hulls with brass bases, cyan charge strip.
- **Sights:** ghost ring with protective ears + glowing cyan bead.
- **Attachments:** OpticMount (rail-less, clamp), MuzzleMount (choke), StockMount.
- **Animations:** pump after each shot (support hand rides the pump), shell-by-shell style reload
  (hand brings a shell to the loading port), heavy equip with a pump rack, inspect shows the
  side-saddle.
- **Muzzle flash / tracer:** wide orange-white bloom, eight short pellet tracers.
- **Audio needs:** deep boom with low tail, pump rack (two parts), shell insert, empty click.
- **Files:** `tools/blender/build_breaker.py`, `assets/models/Breaker.fbx`, textures `Breaker_*`.

## Concepts

Each line gives: silhouette · design notes · palette · sight · mounts · animation notes ·
flash/tracer · audio · skin ideas. Mesh requirement for all: Blender build script with the shared
kit, groups/markers above, one baked 2048² set, 8–20k tris in first person, 2–4k world model.

### Assault rifles
1. **Harrow BR** — Korrin Fieldworks, three-round burst rifle. Long tube-frame receiver with a
   welded carry bracket, side-mounted curved mag, strap-wrapped handguard. Olive/orange/bare
   steel. Folding notch-and-post sights. Mounts: Optic, Muzzle, Mag, Stock. Burst: bolt cycles
   three times with one trigger pull; reload rocks the gun forward to strip the side mag.
   Orange-white flash, three tight tracers. Audio: hard "tak-tak-tak" with a rattle tail. Skins:
   hand-painted unit markings.
2. **Tessera AR** — Solace Arc Systems, energy-assisted rifle with heat instead of a classic mag.
   Smooth ceramic monocoque, recessed teal light line that empties as heat builds, floating
   ring muzzle. Built-in holo sight. Mounts: Optic, Module. "Reload" = vent: side panels open,
   heat sink slides out glowing and back in. Teal flash, teal ribbon tracer. Audio: soft
   electric thump, venting hiss. Skins: light-line colour.

### Submachine guns
3. **Riptide SMG** — Korrin Fieldworks, high-capacity drum SMG. Stamped receiver, big round drum
   under the gun, wire stock, exposed recoil spring. Olive/orange. Folding rear notch.
   Mounts: Muzzle, Mag (drum size), Stock. Reload: drum twisted off and on, spring winding.
   Orange flash, short tracers. Audio: low-mid rattle, drum ratchet.
4. **Mote PDW** — Halcyon Dynamics, top-loaded PDW. Flat translucent mag lying on top of the
   receiver (rounds visible through smoked glass), forward grip, very short. Graphite/cyan/white.
   Built-in hex reflex. Mounts: Optic, Muzzle, Stock. Reload: mag slides back off the top.
   Pale-blue flash, faint tracer. Audio: suppressed-feeling "fff" with high mechanical ticks.

### Light machine guns
5. **Bastion LMG** — Brask Heavy Industries, belt-fed LMG. Huge receiver with feed tray cover,
   box mag hanging left, bipod folded under a ribbed handguard, carry handle. Bronze/yellow.
   Tall leaf sight. Mounts: Optic, Muzzle, Mag, Stock. Reload: tray cover opens, belt laid in,
   box swapped; long and heavy. Belt links visibly move per shot (Bolt group). Orange flash,
   every third round a bright tracer. Audio: heavy chug, link clatter.
6. **Cinder LMG** — Solace Arc Systems, spin-up energy LMG. Three-barrel rotating cluster inside a
   ceramic shroud, teal coils that brighten as it spins. Off-white/teal/black glass. Built-in
   sight. Mounts: Optic, Module. Fire: barrels spin (new `Spin` group), coil glow ramps. Reload:
   cell cartridge swapped from the rear. Teal flash, continuous dashed tracer. Audio: rising
   whine then steady hum with pops.

### Shotguns
7. **Gale Auto Shotgun** — Korrin Fieldworks, semi-auto drum shotgun. Boxy receiver, side drum,
   long heat shield, angled foregrip. Olive/orange/red shells. Ghost ring. Mounts: Muzzle (choke),
   Mag, Stock. Reload: drum swap with a slap. Orange bloom, pellet tracers. Audio: punchy
   repeated booms, drum clunk.
8. **Hollow DB** — Brask Heavy Industries, break-action double barrel. Two stacked barrels,
   engraved receiver, wooden-look polymer stock with brass inlays. Bronze/brass/oxide red.
   Bead sight. Mounts: Muzzle, Stock. Reload: barrels break open, shells eject (two casings),
   two shells thumbed in, snap shut. Big orange flash. Audio: massive double boom, hinge clack.
9. **Breaker variants** — Built (above); skin family "Brask Rust", "Foundry".

### Marksman rifles
10. **Plumb DMR** — Meridian Ordnance, semi-auto marksman. Long straight receiver, skeleton stock
    with an adjustable cheek riser, long fluted barrel, magnified scope with brass rings.
    Slate/oxide red/brass. Default 3x scope. Mounts: Optic, Muzzle, Mag, Stock. Reload: precise,
    mag inserted at an angle and rocked in. Thin red-orange flash, long faint tracer. Audio: crisp
    crack, echoing tail.
11. **Lantern Marksman** — Solace Arc Systems, charge-shot marksman. Teal lantern-like core in the
    stock glows brighter while you hold the trigger, releases on fire. Built-in 2.5x holo. Mounts:
    Optic, Module. Fire: charge ring fills on the core (Glow parts driven by charge), shot vents.
    Teal flash, bright beam tracer. Audio: charging hum rising, glassy crack.

### Sniper rifles
12. **Spire** — Meridian Ordnance, bolt-action sniper. Very long barrel with a muzzle brake, thumbhole
    skeleton stock, big variable scope, straight-pull bolt with a brass knob (Bolt group,
    animated every shot). Slate/oxide red/brass. Mounts: Optic, Muzzle, Mag, Stock. Fire: recoil
    then hand works the bolt, casing ejects. Reload: five-round stripper or box mag. Narrow
    long flash, bright tracer. Audio: huge crack, bolt "clack-clack".
13. **Halberd AMR** — Brask Heavy Industries, anti-materiel rifle. Massive receiver, two-chamber
    muzzle brake, monopod, carry handle, single-shot loading gate. Bronze/yellow. Iron + 6x scope.
    Mounts: Optic, Stock. Reload: one huge round loaded by hand each shot. Giant flash and dust
    kick. Audio: concussive boom, metal ringing.

### Pistols
14. **Tick** — Vanta Arms, semi-auto sidearm. Slab-sided slide with chevron cuts, yellow grip plates,
    tiny ammo screen on the back of the slide. Blue/yellow/cyan. Three-dot sights (cyan front).
    Mounts: Optic (small), Muzzle, Mag. Fire: slide cycles (Bolt group), locks back on empty.
    Small cyan flash. Audio: sharp pop.
15. **Bramble Revolver** — Korrin Fieldworks, six-shot revolver. Long top strap, swing-out cylinder
    (new `Cylinder` group, rotates one chamber per shot), wrapped grip. Olive/orange/steel.
    Notch and blade. Mounts: Optic, Stock (none). Reload: cylinder swings out, ejector rod, speed
    loader. Orange flash. Audio: heavy bang, cylinder clicks.
16. **Flicker Machine Pistol** — Halcyon Dynamics, full-auto pistol. Extended mag through the grip,
    folding front grip, hex vents on the slide. Graphite/cyan. Tiny reflex. Mounts: Optic, Muzzle,
    Mag. Very fast slide cycling. Small pale flash. Audio: fast high clatter.

### Energy weapons
17. **Arcwire** — Solace Arc Systems, continuous beam rifle. Two prongs at the front with an arc
    between them while firing, cell in the stock. Off-white/teal. Built-in sight. Mounts: Module.
    Fire: arc flickers (Glow), heat bar fills. Reload: cell swap. Beam effect instead of
    tracers. Audio: crackling buzz, cell clunk.
18. **Prism Lance** — Solace Arc Systems, charged precision beam. Long faceted glass barrel that
    lights up segment by segment while charging. Built-in 4x. Mounts: Optic, Module. Fire:
    charge segments, release, glass cools. Audio: rising tone, sharp zap.
19. **Ember Pulse Carbine** — Halcyon Dynamics, pulse carbine firing slow, visible energy bolts.
    Short body with a round emitter muzzle and exposed capacitor rings. Graphite/cyan/white.
    Mounts: Optic, Mag (cell), Stock. Fire: capacitor rings dim and recharge. Visible projectile
    instead of tracer. Audio: soft "thoom", recharge chirp.

### Specialized
20. **Tether Launcher** — Korrin Fieldworks, single-shot grapple dart launcher (utility weapon; a
    gameplay mechanic must be designed and approved first). Spool drum on the side, dart visible
    in the barrel. Olive/orange.
21. **Shard Launcher** — Meridian Ordnance, flechette launcher firing crystal shards that stick
    and shatter. Rotating four-tube cluster, glass shard cartridges. Slate/red/teal glass.
22. **Undertow** — Brask Heavy Industries, drum grenade launcher. Huge revolving drum, short barrel,
    folding leaf sight. Bronze/yellow. Reload: drum indexes, grenades loaded one by one.
23. **Hearth Arc Thrower** — Solace Arc Systems, short-range arc projector. Tank on the side,
    nozzle cage, ceramic heat shields. Needs a VFX-heavy beam; keep it last.
24. **Kestrel Marksman variant** — Vanta Arms KR-7M: Kestrel receiver with a long barrel, solid
    stock and 2x optic. Reuses the Kestrel build script with options; the cheapest next weapon to
    build.

## Production order (recommendation)

1. Import and test the three built weapons in Studio (person, see `docs/ASSET_IMPORT.md`).
2. Tick pistol (needs a sidearm slot in gunplay) and Kestrel KR-7M (reuses the Kestrel script).
3. Plumb DMR and Spire sniper (need scopes: an optic/scope rendering system first).
4. Bastion LMG, Riptide SMG, Hollow DB.
5. Energy family (Tessera, Lantern, Arcwire, Prism, Ember) once a heat/charge mechanic exists.
6. Specialized weapons only with approved gameplay designs.
