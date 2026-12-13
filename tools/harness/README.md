# Offline world checks (Lune)

These scripts run the world-building code outside Roblox, using
[Lune](https://github.com/lune-org/lune)'s Roblox emulation (Instances and datatypes,
no physics or rendering). They catch runtime errors (bad enum names, nil values),
count parts/lights, and sweep the validation routes with a box-overlap test.

```
lune run tools/harness/world_check.luau <repo root> Tidewall
lune run tools/harness/arena_dump.luau <repo root> x out.txt   # positions of greybox parts
```

`arena_dump` writes the position of every greybox building, hill, rock and landmark.
Run it on two checkouts and diff the files to prove a change kept the rest of the
arena where it was. Studio still has the final say: `World/Validator.luau` runs the same
routes with real physics queries when you press Play.
