# Combat test matrix

What was tested for the combat systems (PR 21), how, and what actually came
out. **Headless** = automated Lune/Luau tests on pure modules, no Roblox
engine. **Studio** = needs a person in Roblox Studio; none of these have been
run yet (this work was done in a cloud container without Studio).

Status: ✅ passed, ❌ failed, ⏳ not run yet.

## Headless (tests/specs/GunplayCore.spec.luau)

| Test | Status |
|---|---|
| equip draws, then becomes Idle after DrawTime | ✅ |
| each shot uses exactly one round and empty mag refuses | ✅ |
| duplicate reload is refused | ✅ |
| reload with a full mag is refused | ✅ |
| tactical reload grants ammo once, at MagIn, with markers in order | ✅ |
| empty reload is slower and has a Charge marker | ✅ |
| swap during reload before MagIn gives no ammo | ✅ |
| swap after MagIn keeps the ammo | ✅ |
| death during reload cancels it and blocks firing | ✅ |
| disable then enable re-draws the same weapon | ✅ |
| equip while disabled is remembered | ✅ |
| inspect only from Idle; firing cancels it | ✅ |
| inspect ends on its own | ✅ |
| reload cancels inspect | ✅ |
| setAmmo clamps to the magazine | ✅ |
| ledger: fire during draw is refused | ✅ |
| ledger: unequipped weapon can't fire | ✅ |
| ledger: magazine can't be overdrawn | ✅ |
| ledger: fire rate cap | ✅ |
| ledger: honest automatic fire is never refused | ✅ |
| ledger: no fire mid-reload, ammo after MagIn | ✅ |
| ledger: reload spam and full-mag reload do nothing | ✅ |
| ledger: swap cancels a reload before MagIn | ✅ |
| ledger: reloading a weapon you don't hold is refused | ✅ |
| attachments: resolve applies set, multiply and mag size | ✅ |
| attachments: never change damage or fire rate | ✅ |
| attachments: base table is not modified | ✅ |
| attachments: incompatible and bogus entries are dropped | ✅ |
| attachments: options sorted by tier | ✅ |
| attachments: shotgun mag sizes | ✅ |
| hit validation: NaN and infinity are not numbers | ✅ |
| hit validation: fire args reject NaN shot id and fire time (G2, G3) | ✅ |
| hit validation: old fire times are clamped, so rewind stays within MaxRewind (B5) | ✅ |
| hit validation: hit args refuse NaN flight time and reused pellets (G1) | ✅ |
| hit validation: path error follows the bullet drop | ✅ |
| hit validation: rewind window is capped and muzzle speed clamped | ✅ |

Result recorded locally before the port to the Lune suite: **36 passed, 0
failed** (custom headless Luau runner). The CI Lune run on PR 21 is the
authoritative result for the ported spec.

## Studio (⏳ not run)

Start Play in Studio (Rojo serving `main`).

| # | Steps | Expected |
|---|---|---|
| S1 | Hold fire with Kestrel until empty, release, pull again | Fires 25; the next pull starts a reload; no extra rounds |
| S2 | Press R twice quickly | One reload, one sound/animation |
| S3 | Start a reload, press 2 before half way, back to 1 | Mag unchanged (reload cancelled) |
| S4 | Start a reload, swap after ~3/4 | Mag full (MagIn passed) |
| S5 | Reset character while firing | Firing stops at death; full mags on respawn |
| S6 | Hold right mouse, then sprint | ADS stays, no sprint; release → sprint works |
| S7 | Press T, then fire | Inspect stops, shot fires |
| S8 | Shoot range dummy with a blue shield | Tinted hitmarker on shield hits, "SHIELD BROKEN" on break, white on health, red + "ELIMINATED" on knock |
| S9 | Knock a dummy | Time to kill appears in the range stats strip (top right); no text over the dummy |
| S10 | Press N, change Kestrel optic and mag | Values change only after the server answers; mag clamps |
| S11 | Set MatchAlive = true on your Player (Properties → Attributes), press N | Bench doesn't open; attachments were cleared |
| S12 | Studio output after shooting a dummy behind a wall | "server refused … wall" note under the crosshair; no damage number |
| S13 | Go to the Coil Station pad | 5 dummies (tiers 0/1/2/3/5, one on the catwalk) + 1 strafer, none inside props |
| S14 | Moving dummies in the tracking yard (15/30/60 m pens) | Strafe left/right randomly at walk/sprint speed |
| S15 | Shoot a steel plate at 50 m | Head gold, body red, damage number, no server confirm (stats count a shot, not a hit) |
| S16 | Watch a carriage on two clients | Same position and reversals on both |
| S17 | Console K: Lane shield = Red, Lane movement = Strafe | Dummies change for everyone in the range; only the leader can change it |
| S18 | Infinite ammo On, then Off, reload with no ammo items | On: reload always completes, no reserve shown; Off: reload refused with no reserve |
| S19 | Pick up Kestrel and Light ammo from the rack | Gun usable, reserve counts up, slot restocks within 3 s |
| S20 | Start the F6 debug match from the range | Fresh match inventory, no range items on the floor |
| S21 | Two players, A holds Kestrel (aims at B's head, B stands still); then A sprints, then A ADS | B sees the gun in A's hands with both hands on it; sprint lowers and turns the gun. In every state A's shots on B's head/body register the same damage zones as before the held gun (the gun and arm poses are cosmetic; hitboxes follow the limbs) |
| S22 | A downs B, B is revived | B's hands are empty while downed; the gun returns after the revive |
| S23 | A crouches (C held) in front of B at 20 m; B aims where A's head was standing, then at A's visible head | The shot over the crouched head misses (no hit marker); a shot at the visible head scores a headshot |
| S24 | A slides past B, B tracks the visible head | Head/body zones follow the lowered body; A sprints and holds C: nothing lowers beyond the real pose |

## Known limits

- No Studio verification of any of the above yet.
- G4 (server-observed speed in the muzzle check) and G6 (tracer distance
  filter) wait for PR 19.
- Attachment values are tiered estimates, not play-tested; they stay out of
  live matches until someone tests and flips `Attachments.AllowInMatches`.
