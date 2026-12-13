# Legends and abilities

Driftline uses the Apex hero structure: every legend has a **class** (with class
perks), a **passive**, a **tactical** (short cooldown, sometimes several charges) and
an **ultimate** (a meter that fills over time). All names, kits and art are our own.

## Controls

| Key | Gamepad | Does |
| --- | --- | --- |
| Q | LB | Tactical |
| Z | LB + RB together | Ultimate |
| E | | Controller perk: pick up your own deployable you're aiming at |
| L | D-pad up | Legend menu (debug): pick a legend, Ult Accelerant +35%, reset cooldowns |

## The three example legends

| Legend | Class | Passive | Tactical | Ultimate |
| --- | --- | --- | --- | --- |
| **Kestrel** | Skirmisher | *Slipstream*: Tailwind recharges 2x as fast while you're faster than a sprint | *Tailwind*: hop-dash in your move direction, works in the air. 2 charges, 9 s each | *Crosswind Gate* (120 s): a gate that flings anyone running through it forward. Enemies can use it or shoot it (150 HP) |
| **Lumen** | Recon | *Lateral Line*: enemies sprinting/sliding within 25 m show as marks around your crosshair | *Sonar Dart* (22 s): thrown dart that pings 3 times, revealing enemies within 25 m. Enemies see the pings and can shoot it (50 HP) | *Tideline* (180 s, 0.6 s wind-up): a 75 m sonar wave; enemies it passes are revealed for 6 s |
| **Halden** | Controller | *Ballast*: Fortified, 15% less damage, can't be slowed | *Anchor Post*: thrown post, enemies within 10 m move at 70% for 12 s (150 HP). 2 charges, 16 s each | *Breakwall* (150 s, 0.5 s wind-up): a 7 m wall rises from the ground for 25 s (500 HP) |

Each covers a different ability type: movement through the movement controller
(Tailwind, gate), deployables with health and owner (gate, dart, post, wall), and
scans/reveals (dart, Tideline, Lateral Line).

## How it works

- **Data** lives in `src/shared/Abilities/Legends.luau` (one entry per legend, every
  tuning number in `params`) and `Classes.luau` (five classes and their perks).
- **Behaviour** lives in kits with the same name as the ability id:
  `src/server/Abilities/Kits/<Id>.luau` (the real effect) and
  `src/client/Abilities/Kits/<Id>.luau` (instant predicted visuals).
- **Server authority.** Charges and the ultimate meter are Player attributes owned by
  the server (`TacCharges`, `TacNextAt`, `UltBase`, `UltStamp`, `TacUses`, `UltUses`,
  `CastUntil`). The maths is in `AbilityState.luau` and is shared, so client
  prediction, server checks and the HUD always agree. Nothing ticks on the server: the
  current value is computed from a timestamp.
- **Client prediction.** Pressing a key checks locally, runs the client kit right away
  (dash, see-through copy of the gate/wall, flying dart, wind-up ring) and sends the
  request. If the server refuses, the visuals are undone and the reason is shown.
- **Apex rules copied:** charges come back one at a time; a wind-up interrupted by
  death refunds the charge; placing more than the limit removes your oldest one;
  Ultimate Accelerant adds 35%.

## Hooks for other systems

- **Movement** (`src/shared/MovementLink.luau`): abilities call
  `MovementLink.applyImpulse` and `getSpeedMultiplier`; the movement controller binds
  to it and launches you into its air state, and multiplies ground speed by ability
  slows.
- **Gunplay**: deployables are Models tagged `DriftlineDeployable` with a `Health`
  attribute. To let bullets break them, call `Deployables.damage(model, amount)` (or
  lower `Health`) when a shot hits a part inside one. Halden's passive sets
  `DamageTakenMultiplier = 0.85` on the character; `Combat.applyDamage` should
  multiply incoming damage by it.
- **Match loop**: squads come from the `SquadId` player attribute (number, 0 = not in a
  match, then everyone is their own squad). Ability state resets when the legend is
  set (`AbilityService.setLegend`), which the real lobby legend select should call.
