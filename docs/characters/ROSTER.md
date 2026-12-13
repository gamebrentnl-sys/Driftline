# Driftline hero roster

Nine original heroes. **Only Kestrel, Lumen and Halden are in the game** (they exist in
`Shared.Abilities.Legends`). The other six are concept designs: they have palettes in
`Shared.Characters.HeroVisuals` with `playable = false`, and they must not be added to live
legend select until their kits are built, tested and balanced.

Read with `ART_BIBLE.md` (shared rules), `GLOVES_AND_SLEEVES.md` (first person),
`PORTRAITS_AND_ICONS.md` (UI) and `KESTREL.md` (the fully specified hero).

| Hero | Callsign | Role (class) | Status |
| --- | --- | --- | --- |
| Kestrel | Crosswind | Mobility (Skirmisher) | Playable; armor model built, awaiting Studio import |
| Lumen | Fathom | Recon (Recon) | Playable; visual design only |
| Halden | Drydock | Controller (Controller) | Playable; visual design only |
| Corvane | Breachline | Assault (Assault) | Concept |
| Tamsin | Suture | Support (Support) | Concept |
| Garrow | Pavise | Defensive specialist (Controller) | Concept |
| Juno | Patchwork | Technological specialist (Recon) | Concept |
| Wren | Hollow | Infiltration specialist (Assault) | Concept |
| Ottoline | Lodestar | Mobility specialist (Skirmisher) | Concept |

The brief's provisional names (Bastion, Vesper, Meridian, Rift, Forge, Cipher, Tempest, Warden,
Spectra) were checked against the project: Lumen and Halden already fill the Recon and Controller
roles, and "Meridian" is Kestrel's faction. Several of those names are also common names in other
shooters, so the roster uses its own names.

Shared requirements for every hero (not repeated below):
- **Third-person model**: R15-compatible; visible body segments + rigid armor per R15 part, named
  `<R15Part>_<Look>`, built in `tools/blender/build_<hero>_character.py`; 15-25k tris; hitboxes
  unchanged (standard R15 limbs). Same pipeline as Kestrel.
- **Animation**: the R15 set listed in `KESTREL.md` (idle to victory) plus each hero's two
  ability casts; code layers (aim, lean, landing, air, mantle) apply automatically.
- **Portrait/icons**: per `PORTRAITS_AND_ICONS.md`.

---

## 1. Kestrel "Crosswind" - Mobility (Skirmisher) - PLAYABLE

Full sheet: `KESTREL.md`. Passive **Slipstream**, tactical **Tailwind**, ultimate **Crosswind
Gate** (unchanged). Navy `#1B2A4A`, graphite `#2E3238`, gold `#F0B03C`, cyan `#3FD8FF`.

---

## 2. Lumen "Fathom" - Recon - PLAYABLE

- **Personality**: calm, patient, a little eerie; speaks softly and counts pings under her breath.
- **Background**: sonar technician on deep survey subs of the Thalassic Survey Corps, mapping
  drowned cities by echo. A collapse left her crew trapped for nine days, guided out only by her
  pings. She hears the world before she sees it.
- **Faction**: Thalassic Survey Corps.
- **Visual identity**: a diver's silhouette: rounded brass-rimmed helmet with a single wide
  porthole visor, a **sonar dish fan on the back** (three folded petals), wetsuit with taped seams.
- **Proportions**: medium, long-limbed, slightly narrow shoulders.
- **Silhouette**: round head + fan-shaped back; small fins at the calves.
- **Armor**: light composite plates only on chest and shins; brass collar ring; everything else
  is wetsuit.
- **Clothing**: black neoprene wetsuit (`#121619`), teal (`#0E3B45`) over-vest with pockets.
- **Helmet**: rounded helmet, brass rim `#B98A4B`, porthole visor with a soft biolume
  `#6FFFE0` ring; hair not visible.
- **Palette**: Abyss `#0E3B45`, Wetsuit `#121619`, Sonar `#50AAE6`, Brass `#B98A4B`, Biolume
  `#6FFFE0`, Coral `#E9A38C` (small accents).
- **Materials**: rubber/neoprene (rough 0.8), aged brass (metal 1, rough 0.45), teal coated
  fabric, glass.
- **Equipment**: dart quiver on the right thigh (Sonar Dart), back sonar fan (Tideline),
  wrist sonar puck.
- **Gloves/sleeves**: see `GLOVES_AND_SLEEVES.md` (black neoprene, brass wrist seal, wrist puck).
- **Passive - Lateral Line** (existing): enemies moving fast within 25 m show as direction marks.
- **Tactical - Sonar Dart** (existing): sticky dart, 3 pings reveal enemies within 25 m.
- **Ultimate - Tideline** (existing): 75 m sonar wave reveals enemies for 6 s.
- **VFX**: biolume rings (thin, expanding, see-through), soft caustic shimmer on revealed
  enemies, no solid walls of color; the dart blinks before each ping so enemies can find it.
- **Animation**: relaxed swimmer's idle; Sonar Dart = underarm flick; Tideline = back fan opens,
  hands pressed to helmet sides, wave leaves with a low hum. Intro: surfaces from a crouch,
  wiping visor.
- **Portrait**: profile three-quarter, porthole visor reflecting a ring of light.
- **Icons**: Lateral Line = three short curved ticks; Sonar Dart = dart with two arcs;
  Tideline = concentric arcs breaking over a horizon line.
- **Skins**: "Trench" (black and red bioluminescence), "Survey Orange" (high-vis classic diver),
  "Brass Bell" (antique diving suit, legendary).

---

## 3. Halden "Drydock" - Controller - PLAYABLE

- **Personality**: blunt, practical, funny in a deadpan way; respects good tools and good work.
- **Background**: crane and lock engineer at the Brine Docks; organised the dockworkers'
  strike that held the harbour for 40 days by bolting every gate shut. The Compact sponsors her
  to show the Circuit that workers can hold ground.
- **Faction**: Brine Dockworkers' Compact.
- **Visual identity**: wide, grounded silhouette; **asymmetric right arm winch gauntlet**, hard
  hat-style helmet with a short brim, hazard-striped back plate carrying spare Anchor Posts.
- **Proportions**: heavy, broad shoulders and hips; armor adds bulk, limbs standard.
- **Silhouette**: brimmed helmet + big right arm + square back.
- **Armor**: diamond-plate plum pauldron (right only), steel chest plate with bolts, knee
  guards; canvas everywhere else.
- **Clothing**: canvas work jacket `#8C7B62`, sleeves rolled once, heavy work trousers.
- **Helmet**: hard-shell helmet with short visor brim, amber `#F2A93B` reflective band, ear
  defenders; braided hair tucked under.
- **Palette**: Plum `#4A3A5C`, Violet `#AA78DC` (energy), Steel `#6B7178`, Canvas `#8C7B62`,
  Hazard `#F2A93B`, Soot `#1E1C21`.
- **Materials**: diamond plate (metal 0.9, rough 0.5), canvas (rough 0.9), leather gloves,
  painted steel with chips.
- **Equipment**: back rack of two Anchor Posts, winch gauntlet, tool belt, wall emitter disc on
  the hip (Breakwall).
- **Passive - Ballast** (existing): Fortified, 15% less damage, can't be slowed.
- **Tactical - Anchor Post** (existing): post that slows enemies within 10 m.
- **Ultimate - Breakwall** (existing): 7 m wall rising from the ground for 25 s.
- **VFX**: violet hum rings around posts, chain-link pattern on the slow field edge, Breakwall
  rises as interlocking steel slats with violet seams, sparks when it takes hits.
- **Animation**: weighty idle, thumbs in belt; Anchor Post = overarm throw with grunt;
  Breakwall = slams winch fist into the ground. Intro: drops a post that clangs, leans on it.
- **Portrait**: front three-quarter, helmet brim casting a shadow, winch arm across chest.
- **Icons**: Ballast = anchor over a horizontal bar; Anchor Post = post with two rings;
  Breakwall = three vertical slats rising from a line.
- **Skins**: "Night Shift" (navy and sodium orange), "Rustbelt" (weathered red oxide),
  "Union Gold" (polished brass plate, legendary).

---

## 4. Corvane "Breachline" - Assault - CONCEPT

- **Personality**: loud, confident, protective of rookies; a veteran who treats fights as
  engineering problems ("doors are suggestions").
- **Background**: sapper sergeant in the Ninth Breach Battalion, the unit that cut paths
  through flooded sea walls. When the battalion was disbanded, Corvane kept the charges and went
  where breaching still pays.
- **Faction**: Ninth Breach Battalion (disbanded).
- **Visual identity**: heavy, forward-leaning; **charge bandolier across the chest**, oxide-red
  shoulder plate with stencilled "9", breathing mask, launcher rail on the right forearm.
- **Proportions**: heavy, thick neck, broad chest.
- **Silhouette**: hunched mask profile + boxy right shoulder + bandolier diagonal.
- **Armor**: layered gunmetal plates on chest and right shoulder, blast collar, segmented
  thigh guards.
- **Clothing**: olive ripstop fatigues `#4B4F3A`, blast apron at the hips.
- **Helmet**: none; shaved head with burn scar, half-face respirator, ear protection.
- **Palette**: Oxide `#7A2E24`, Gunmetal `#3A3D42`, Signal `#E05646`, Olive `#4B4F3A`, Ember
  `#FF7A3D`, Ash `#BFB8AE`.
- **Materials**: corroded painted metal, ripstop fabric, leather straps, brass charge caps.
- **Equipment**: 6-slot charge bandolier, forearm launcher rail, detonator on the belt.
- **Passive - Breacher's Eye**: for 2 s after a door or enemy deployable is destroyed within
  15 m, enemies behind it within 10 m are outlined for Corvane only.
- **Tactical - Shatter Charge**: throw a sticky charge (2 charges, 20 s): after 1.2 s it
  destroys doors and deployables and deals 25 damage with a short 30% slow. Enemies hear the
  beep and see the ember light.
- **Ultimate - Overpressure** (150 s): for 8 s Corvane can't be slowed or knocked back,
  reloads 25% faster, and each knock during it refunds 20% ult. Clear ember steam from vents.
- **VFX**: ember sparks, orange pressure ring on charge detonation, vents steam during
  Overpressure; no screen-filling explosions.
- **Animation**: aggressive forward idle, charge throw is a side-arm skip throw, ult = slams
  chest plate and vents hiss.
- **Portrait**: low angle, mask on, ember light from below.
- **Icons**: eye inside a broken frame; charge with a starburst; pressure gauge needle in red.
- **Skins**: "Demolition White", "Rust Bucket", "Ninth Parade" (dress uniform, legendary).

---

## 5. Tamsin "Suture" - Support - CONCEPT

- **Personality**: warm, brisk, unshockable; dark humour as a coping tool; refuses to leave
  anyone behind.
- **Background**: field surgeon of the Ashgrove Clinic Collective, a volunteer hospital barge.
  Joined the Circuit because the prize money funds the barge for a year.
- **Faction**: Ashgrove Clinic Collective.
- **Visual identity**: clean, light-colored; **injector carousel on the left forearm**, long
  surgical coat split for movement, medical satchel on the back with a fold-out canister rack.
- **Proportions**: medium, upright posture.
- **Silhouette**: coat tails + tall satchel + short cropped hair.
- **Armor**: light linen-white ceramic chest plate, shin guards; coat over everything.
- **Clothing**: linen coat `#E6E1D6`, slate scrubs-cut undersuit `#2F3A40`, copper buttons.
- **Helmet/hair**: no helmet, cropped natural hair with a copper headset and clear eye shield.
- **Palette**: Linen `#E6E1D6`, Sage `#6EC878`, Slate `#2F3A40`, Copper `#B5653A`, Mint
  `#9CFFC0`, Ink `#14191C`.
- **Materials**: coated linen (rough 0.75), ceramic plate, copper hardware, glass vials.
- **Equipment**: injector carousel, satchel with tether reel, Second Wind canisters.
- **Passive - Triage**: revives allies 25% faster; revived allies start with 25 shield.
- **Tactical - Suture Line** (18 s): link a mint tether to an ally within 15 m for 6 s; they
  heal 5 HP/s while in line of sight. Visible line, breaks on LOS loss.
- **Ultimate - Second Wind** (180 s): throw a canister making a 6 m zone for 10 s: knocked
  allies inside can revive themselves (slow hold), everyone inside regains 3 shield/s.
- **VFX**: thin mint threads, leaf-shaped particles, soft ground ring; heals never flash white.
- **Animation**: quick kneel checks, tether = fires reel from wrist; ult = rolls canister
  underhand.
- **Portrait**: three-quarter, eye shield up on the forehead, mint light on the face.
- **Icons**: plus-free leaf + stitch; curved line with stitch marks; canister with wind arc.
- **Skins**: "Night Ward" (dark blue), "Field Kit" (khaki), "Porcelain" (legendary).

---

## 6. Garrow "Pavise" - Defensive specialist (Controller) - CONCEPT

- **Personality**: quiet, formal, immovable; a bodyguard who speaks in short status reports.
- **Background**: senior protection officer for Castellan Security, guarding salvage barons.
  Left after a client sacrificed his team; now protects only people he chooses.
- **Faction**: Castellan Security.
- **Visual identity**: tall rectangular silhouette; **tower-shaped back pylon** (the ult
  spire, folded), heavy bracer on the left arm, concrete-grey layered armor with amber stripe.
- **Proportions**: heavy, tall posture, armor bulk on torso and forearms.
- **Silhouette**: square shoulders + tall back pylon above the head line.
- **Armor**: stacked plates on chest and shoulders, armored collar, heavy boots.
- **Clothing**: tan tactical trousers, bastion-blue shell jacket.
- **Helmet**: angular closed helmet with a vertical visor slit in lavender `#B79CF0`.
- **Palette**: Bastion `#3C4A5A`, Concrete `#9A9C96`, Amber `#FFB547`, Lavender `#B79CF0`,
  Iron `#24272B`, Tan `#A88B64`.
- **Materials**: painted steel, concrete-like ceramic, padded fabric, glass slit.
- **Equipment**: shield drone docked on the right shoulder, spire pylon on the back.
- **Passive - Steady Ground**: while crouched and still, Garrow takes 10% less damage from
  the front.
- **Tactical - Bulwark Drone** (25 s): send a small hovering drone to an ally (or self); it
  floats in front of them for 10 s and absorbs up to 75 frontal damage.
- **Ultimate - Last Stand Spire** (180 s): plant a spire; for 15 s, allies within 10 m who
  would be knocked are held at 1 HP for 3 s instead (once per ally).
- **VFX**: lavender hexless "lattice" shimmer on the drone face, amber warning stripes on the
  spire, a vertical light column while active.
- **Animation**: parade-rest idle, drone flick from shoulder, spire = planted with both hands.
- **Portrait**: front-on, visor slit glowing, spire behind.
- **Icons**: boot on a line; small drone with a shield arc; spire with a held heart-line.
- **Skins**: "Ceremonial" (white and gold), "Riot" (black), "Monolith" (legendary, stone).

---

## 7. Juno "Patchwork" - Technological specialist (Recon) - CONCEPT

- **Personality**: chatty, irreverent, brilliant, allergic to authority; narrates hacks like
  sports commentary.
- **Background**: grew up fixing pirated broadcast relays for Free Signal, the network that
  airs the Circuit uncensored. Joined to prove the league's tech can be beaten from inside.
- **Faction**: Free Signal.
- **Visual identity**: mismatched, hand-made; **antenna bundle on the back** with taped
  flags, patched denim jacket, wrist deck with fold-out screen, big headphones.
- **Proportions**: medium, slight build, fidgety posture.
- **Silhouette**: headphones + antenna spikes + oversized jacket.
- **Armor**: scavenged plates zip-tied over the jacket (chest, one knee).
- **Clothing**: denim jacket `#2C3E66` with orange patches, cargo trousers, hi-vis cuffs.
- **Hair**: asymmetric undercut, magenta streak, headphones with a mic boom.
- **Palette**: Denim `#2C3E66`, Hi-vis `#D8F23A`, Magenta `#E4409B`, Charcoal `#202226`,
  Solder `#C0C4C8`, Patch `#C75B2A`.
- **Materials**: denim, stickers and tape, bare circuit boards, scuffed plastic.
- **Equipment**: wrist deck, antenna backpack, patch-launcher clipped to the belt.
- **Passive - Backdoor**: sees enemy deployables (posts, darts, gates, drones) through walls
  within 30 m.
- **Tactical - Splice** (20 s): throw a patch onto an enemy deployable; it switches to Juno's
  team for 10 s, then breaks.
- **Ultimate - Static Field** (180 s): 30 m area for 12 s where enemies' minimap and pings are
  scrambled and enemy recon reveals don't work inside.
- **VFX**: magenta glitch blocks, scan-line flicker on spliced objects, field edge drawn as a
  wavering dotted line; keep flicker below 3 Hz (photosensitivity).
- **Animation**: types on wrist deck in idle; Splice = flicks patch like a playing card;
  ult = rips an antenna off the back and plants it.
- **Portrait**: grinning three-quarter, screen glow on the face, headphones half on.
- **Icons**: open lock with a wire; patch with a plug; antenna with broken waves.
- **Skins**: "Pirate Radio" (black and gold), "Bootleg" (camo), "Test Pattern" (legendary).

---

## 8. Wren "Hollow" - Infiltration specialist (Assault) - CONCEPT

- **Personality**: cold, observant, few words; precise and polite, which is worse.
- **Background**: an operative of the Quiet Office, a corporate intelligence service that
  doesn't officially exist. Officially Wren is a logistics clerk. Nobody knows who sponsors
  Wren's Circuit seat.
- **Faction**: The Quiet Office (no insignia).
- **Visual identity**: narrow, vertical, very dark; **long split coat** that flares when
  moving, slim mirrored cuffs, high collar hiding the lower face, crimson lining.
- **Proportions**: light, tall, narrow shoulders.
- **Silhouette**: tall collar + coat tails; no backpack at all (unique in the roster).
- **Armor**: thin smoke-grey plates inside the coat (visible only at chest and shins).
- **Clothing**: pitch-black coat `#111317` with crimson `#B3243A` lining, bruise-violet
  undersuit `#3B2A44`.
- **Hair/head**: slicked dark hair, high collar, single-lens monocular over the left eye.
- **Palette**: Pitch `#111317`, Smoke `#4A4F57`, Crimson `#B3243A`, Pewter `#8A8F96`,
  Shimmer `#C9D6FF`, Bruise `#3B2A44`.
- **Materials**: matte leather-look coat (rough 0.6), satin lining, pewter metal, glass lens.
- **Equipment**: beacon discs in a coat pocket, monocular, mirrored cuffs (mask emitters).
- **Passive - Soft Step**: footsteps 40% quieter while crouch-walking or walking.
- **Tactical - Signal Mask** (25 s): for 8 s Wren can't be revealed by recon abilities or
  pinged; enemies still see Wren normally (no invisibility).
- **Ultimate - Dead Drop** (150 s): place a beacon; within 45 s, reactivate to teleport to it
  after a 1 s visible channel (pale shimmer at both ends).
- **VFX**: pale blue-white shimmer `#C9D6FF`, thin vertical lines, very little particle mass.
- **Animation**: still, upright idle; Signal Mask = adjusts cuffs; Dead Drop = flicks a disc
  that sticks to the floor.
- **Portrait**: half in shadow, monocular lit.
- **Icons**: footprint with a mute line; broken radar arc; disc with a downward arrow.
- **Skins**: "Ivory" (white coat), "Mourning" (all black), "Masquerade" (legendary).

---

## 9. Ottoline "Lodestar" - Mobility specialist (Skirmisher) - CONCEPT

- **Personality**: cheerful, reckless, old-money manners; races anything that moves.
- **Background**: heir of Haas Magnetics, the firm that built the coast's maglev lines. Ran
  away from the boardroom to race maglev sleds, now tests the company's prototype tether rig
  in the Circuit, to her family's horror.
- **Faction**: Haas Magnetics.
- **Visual identity**: retro racing; **cobalt coil gauntlet on the right arm**, cream racing
  suit, goggles, chrome tank on the back, scarf.
- **Proportions**: light, wiry, long arms.
- **Silhouette**: goggles + scarf tail + coil arm + back tank.
- **Armor**: cobalt helmet shell, chest racing plate, chrome knee guards.
- **Clothing**: cream racing suit `#EFE6D2` with cobalt stripes, walnut leather gloves.
- **Helmet**: open-face racing helmet with big goggles (field blue `#7FA8FF` lenses).
- **Palette**: Cobalt `#2450B8`, Cream `#EFE6D2`, Chrome `#B8C0C8`, Coil `#FF5A2E`, Field
  `#7FA8FF`, Walnut `#5A3B26`.
- **Materials**: lacquered cobalt (glossy, rough 0.25), cream canvas, chrome, leather.
- **Equipment**: coil gauntlet with copper-orange windings, anchor reel, lane pylons on the hip.
- **Passive - Momentum Bank**: landing from a fall over 6 m keeps 50% of the fall speed as
  forward speed for 1 s.
- **Tactical - Mag Tether** (14 s): fire an anchor up to 25 m at a surface and get pulled in a
  straight line to it (no swinging).
- **Ultimate - Polarity Lane** (150 s): create a 40 m lane to a target point for 20 s; allies
  moving along it gain 30% speed and take no fall damage.
- **VFX**: blue field lines, orange coil glow, lane drawn as floating chevrons; tether is a
  thin blue line with a chrome anchor.
- **Animation**: bouncy on toes idle; tether = punches forward, coil spins; ult = slams two
  pylons into the ground.
- **Portrait**: goggles up, grin, scarf crossing the frame.
- **Icons**: arrow landing on a line; anchor with a straight line; two pylons with chevrons.
- **Skins**: "Pit Crew" (red and white), "Chrome Plate" (legendary, mirror finish), "Heritage"
  (1950s racing livery).

---

## Before a concept hero can ship

1. Kit built server-authoritatively in `src/server/Abilities/Kits/` with counters and tells.
2. Balancing pass in the test range against all three playable heroes.
3. Model built through the same pipeline as Kestrel and imported.
4. Added to `Legends` and `ORDER`; `HeroVisuals.playable` set to true.
