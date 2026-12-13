--[[
	SoundLibrary

	Every sound cue in the game. A cue is what code asks for ("Kestrel.Fire");
	it picks one of its asset files at random, with a little pitch and volume
	variation so repeats don't sound identical.

	  assets     file names (without .ogg) from assets/audio/manifest.json
	  category   AudioConfig category (volume slider)
	  volume     base gain (files are already loudness-matched per category)
	  pitch      { min, max } playback speed range
	  vary       random volume variation (0.1 = up to -10%)
	  range      AudioConfig.Ranges profile -> 3D in the world; nil = flat (2D)
	  priority   0..100: who survives when the voice pool is full
	  maxVoices  how many of this cue may play at once
	  cooldown   minimum seconds between two plays of this cue (per source)
	  loop       loops until stopped

	All sounds are our own procedural designs (tools/audio). Until they are
	uploaded and imported (docs/AUDIO.md) cues are silent; nothing errors.
]]

export type Cue = {
	assets: { string },
	category: string,
	volume: number,
	pitch: { number }?,
	vary: number?,
	range: string?,
	priority: number,
	maxVoices: number?,
	cooldown: number?,
	loop: boolean?,
}

local SoundLibrary = {}

local cues: { [string]: Cue } = {}
SoundLibrary.Cues = cues

local function numbered(prefix: string, count: number): { string }
	local list = {}
	for i = 1, count do
		table.insert(list, string.format("%s_%02d", prefix, i))
	end
	return list
end

-- ─── Weapons ────────────────────────────────────────────────────────────────
-- Per weapon: Fire (close), Far (distant layer), reload parts and the reload
-- timeline (fractions of the reload duration; empty-only steps marked).
SoundLibrary.Weapons = {
	Kestrel = {
		fire = "wpn_kestrel_fire",
		far = "wpn_kestrel_far_01",
		pitch = { 0.97, 1.03 },
		reload = {
			{ at = 0.12, cue = "Kestrel.MagOut" },
			{ at = 0.62, cue = "Kestrel.MagIn" },
			{ at = 0.84, cue = "Kestrel.Charge", emptyOnly = true },
		},
	},
	Wisp = {
		fire = "wpn_wisp_fire",
		far = "wpn_wisp_far_01",
		pitch = { 0.98, 1.04 },
		reload = {
			{ at = 0.12, cue = "Wisp.MagOut" },
			{ at = 0.6, cue = "Wisp.MagIn" },
			{ at = 0.84, cue = "Wisp.Charge", emptyOnly = true },
		},
	},
	Breaker = {
		fire = "wpn_breaker_fire",
		far = "wpn_breaker_far_01",
		pitch = { 0.96, 1.02 },
		-- Pump comes right after each shot (the pump is part of its fire rate).
		pumpAfterShot = 0.32,
		reload = {
			{ at = 0.18, cue = "Breaker.ShellInsert" },
			{ at = 0.36, cue = "Breaker.ShellInsert" },
			{ at = 0.54, cue = "Breaker.ShellInsert" },
			{ at = 0.7, cue = "Breaker.ShellInsert" },
			{ at = 0.86, cue = "Breaker.Pump", emptyOnly = true },
		},
	},
}

for weaponId, spec in SoundLibrary.Weapons do
	local lower = string.lower(weaponId)
	cues[weaponId .. ".Fire"] = {
		assets = numbered(spec.fire, 3),
		category = "Weapons",
		volume = 1,
		pitch = spec.pitch,
		vary = 0.08,
		range = "Gunfire",
		priority = 90,
		maxVoices = 6,
	}
	cues[weaponId .. ".FireLocal"] = {
		assets = numbered(spec.fire, 3),
		category = "Weapons",
		volume = 0.85,
		pitch = spec.pitch,
		vary = 0.06,
		priority = 95,
		maxVoices = 4,
	}
	cues[weaponId .. ".Far"] = {
		assets = { spec.far },
		category = "Weapons",
		volume = 1,
		pitch = { 0.92, 1.05 },
		vary = 0.1,
		range = "GunfireFar",
		priority = 60,
		maxVoices = 4,
	}
	local parts = if weaponId == "Breaker" then { "ShellInsert", "Pump" } else { "MagOut", "MagIn", "Charge" }
	for _, part in parts do
		local asset = "wpn_" .. lower .. "_" .. string.lower(part)
		cues[weaponId .. "." .. part] = {
			assets = { asset },
			category = "Weapons",
			volume = 0.8,
			pitch = { 0.97, 1.03 },
			vary = 0.05,
			priority = 50,
			maxVoices = 2,
		}
		-- Third-person version of the same mechanism, quiet and short range.
		cues[weaponId .. "." .. part .. "3D"] = {
			assets = { asset },
			category = "Weapons",
			volume = 0.6,
			pitch = { 0.97, 1.03 },
			range = "Foley",
			priority = 35,
			maxVoices = 3,
		}
	end
end

-- Tails restart on every shot (maxVoices 1 steals the previous one), so a
-- burst ends with exactly one full tail.
cues["Weapon.TailOutdoor"] = {
	assets = { "wpn_tail_outdoor" },
	category = "Weapons",
	volume = 0.7,
	pitch = { 0.95, 1.05 },
	priority = 40,
	maxVoices = 1,
}
cues["Weapon.TailIndoor"] = {
	assets = { "wpn_tail_indoor" },
	category = "Weapons",
	volume = 0.6,
	pitch = { 0.95, 1.05 },
	priority = 40,
	maxVoices = 1,
}
cues["Weapon.Equip"] = {
	assets = { "wpn_equip" },
	category = "Weapons",
	volume = 0.7,
	pitch = { 0.95, 1.05 },
	priority = 45,
	maxVoices = 1,
}
cues["Weapon.Equip3D"] = {
	assets = { "wpn_equip" },
	category = "Weapons",
	volume = 0.5,
	range = "Foley",
	priority = 30,
	maxVoices = 2,
}
cues["Weapon.Inspect"] = {
	assets = { "wpn_equip" },
	category = "Weapons",
	volume = 0.5,
	pitch = { 0.85, 0.9 },
	priority = 30,
	maxVoices = 1,
}
cues["Weapon.DryFire"] = {
	assets = { "wpn_dryfire" },
	category = "Weapons",
	volume = 0.8,
	priority = 60,
	maxVoices = 1,
	cooldown = 0.15,
}
cues["Weapon.FireMode"] = {
	assets = { "wpn_firemode" },
	category = "Weapons",
	volume = 0.7,
	priority = 40,
	maxVoices = 1,
}

-- ─── Footsteps and movement ─────────────────────────────────────────────────
SoundLibrary.Surfaces = {
	concrete = 3,
	metal = 3,
	grating = 3,
	dirt = 3,
	rock = 2,
	grass = 2,
	wood = 2,
	glass = 2,
	water = 2,
	rubber = 2,
}

for surface, count in SoundLibrary.Surfaces do
	cues["Step." .. surface] = {
		assets = numbered("fs_" .. surface, count),
		category = "Footsteps",
		volume = 1,
		pitch = { 0.93, 1.07 },
		vary = 0.15,
		range = "Footsteps",
		priority = 75, -- footsteps are gameplay information
		maxVoices = 10,
	}
	cues["StepLocal." .. surface] = {
		assets = numbered("fs_" .. surface, count),
		category = "Footsteps",
		volume = 0.55, -- your own steps sit under everyone else's
		pitch = { 0.93, 1.07 },
		vary = 0.15,
		priority = 55,
		maxVoices = 2,
	}
end

cues["Move.Jump"] = {
	assets = { "mv_jump" },
	category = "Footsteps",
	volume = 0.8,
	pitch = { 0.95, 1.05 },
	range = "Foley",
	priority = 60,
	maxVoices = 4,
}
cues["Move.LandSoft"] = {
	assets = { "mv_land_soft" },
	category = "Footsteps",
	volume = 0.9,
	pitch = { 0.95, 1.05 },
	range = "Footsteps",
	priority = 70,
	maxVoices = 4,
}
cues["Move.LandHard"] = {
	assets = { "mv_land_hard" },
	category = "Footsteps",
	volume = 1,
	pitch = { 0.95, 1.05 },
	range = "Footsteps",
	priority = 72,
	maxVoices = 4,
}
cues["Move.Slide"] = {
	assets = { "mv_slide_loop" },
	category = "Footsteps",
	volume = 0.9,
	range = "Footsteps",
	priority = 70,
	maxVoices = 6,
	loop = true,
}
cues["Move.Mantle"] = {
	assets = { "mv_mantle" },
	category = "Footsteps",
	volume = 0.8,
	pitch = { 0.95, 1.05 },
	range = "Foley",
	priority = 55,
	maxVoices = 3,
}

-- ─── Combat feedback (all flat: they are about you) ─────────────────────────
local function feedback(
	name: string,
	asset: string,
	volume: number,
	priority: number,
	extra: { [string]: any }?
)
	local cue: any = {
		assets = { asset },
		category = "Combat",
		volume = volume,
		priority = priority,
		maxVoices = 2,
	}
	if extra then
		for key, value in extra do
			cue[key] = value
		end
	end
	cues[name] = cue
end
feedback("Hit.Body", "cb_hit_body", 0.9, 85, { pitch = { 0.98, 1.02 }, maxVoices = 3 })
feedback("Hit.Head", "cb_hit_head", 0.9, 88, { pitch = { 0.99, 1.01 } })
feedback("Hit.Shield", "cb_hit_shield", 0.85, 85, { pitch = { 0.97, 1.03 }, maxVoices = 3 })
feedback("Hit.ShieldBreak", "cb_shield_break", 1, 92)
feedback("Hit.Kill", "cb_kill", 1, 95, { maxVoices = 1 })
feedback("Self.Damage", "cb_damage_taken", 0.8, 90, { pitch = { 0.95, 1.05 }, cooldown = 0.12 })
feedback("Self.ShieldBreak", "cb_shield_break_self", 1, 93, { maxVoices = 1 })
feedback("Self.LowHealth", "cb_low_health_loop", 0.7, 80, { loop = true, maxVoices = 1 })
feedback("Action.Denied", "cb_denied", 0.7, 70, { maxVoices = 1, cooldown = 0.25 })

-- ─── Abilities ──────────────────────────────────────────────────────────────
local function ability(name: string, asset: string, volume: number, extra: { [string]: any }?)
	local cue: any = {
		assets = { asset },
		category = "Abilities",
		volume = volume,
		pitch = { 0.98, 1.02 },
		range = "Abilities",
		priority = 80,
		maxVoices = 3,
	}
	if extra then
		for key, value in extra do
			cue[key] = value
		end
	end
	cues[name] = cue
end
ability("Tailwind.Cast", "ab_tailwind", 1)
ability("CrosswindGate.Deploy", "ab_crosswind_deploy", 1)
ability(
	"CrosswindGate.Loop",
	"ab_crosswind_loop",
	0.7,
	{ range = "Device", loop = true, priority = 50, maxVoices = 4 }
)
ability("CrosswindGate.Pass", "ab_crosswind_pass", 1, { priority = 82 })
ability("SonarDart.Throw", "ab_sonar_throw", 0.9)
ability("SonarDart.Ping", "ab_sonar_ping", 1, { priority = 85 })
ability("Tideline.Cast", "ab_tideline", 1, { priority = 88 })
ability("AnchorPost.Deploy", "ab_anchor_deploy", 1)
ability(
	"AnchorPost.Loop",
	"ab_anchor_loop",
	0.6,
	{ range = "Device", loop = true, priority = 45, maxVoices = 6 }
)
ability("Breakwall.Deploy", "ab_breakwall_deploy", 1, { priority = 85 })
ability("Deployable.Destroyed", "ab_deployable_destroyed", 1, { priority = 78 })
-- Fallback for abilities without their own sound yet (new kits).
ability("Ability.Generic", "ab_tailwind", 0.6, { pitch = { 1.2, 1.3 } })
cues["Ability.Ready"] = {
	assets = { "ab_ready" },
	category = "Abilities",
	volume = 0.7,
	priority = 60,
	maxVoices = 1,
	cooldown = 0.5,
}
cues["Ability.UltReady"] = {
	assets = { "ab_ult_ready" },
	category = "Abilities",
	volume = 0.8,
	priority = 65,
	maxVoices = 1,
	cooldown = 1,
}

-- ─── Interface ──────────────────────────────────────────────────────────────
local function ui(name: string, asset: string, volume: number, extra: { [string]: any }?)
	local cue: any = {
		assets = { asset },
		category = "Interface",
		volume = volume,
		priority = 30,
		maxVoices = 2,
		cooldown = 0.03,
	}
	if extra then
		for key, value in extra do
			cue[key] = value
		end
	end
	cues["Ui." .. name] = cue
end
ui("Hover", "ui_hover", 0.6, { pitch = { 0.98, 1.02 }, cooldown = 0.05 })
ui("Select", "ui_select", 0.8)
ui("Confirm", "ui_confirm", 0.8)
ui("Back", "ui_back", 0.8)
ui("Tab", "ui_tab", 0.7)
ui("Slider", "ui_slider", 0.5, { cooldown = 0.06, pitch = { 0.97, 1.03 } })
ui("LegendSelect", "ui_legend_select", 0.9, { maxVoices = 1 })
ui("WeaponSelect", "ui_weapon_select", 0.8)
ui("Notify", "ui_notify", 0.8, { cooldown = 0.2 })
ui("MatchStart", "ui_match_start", 1, { maxVoices = 1, priority = 60 })
ui("Countdown", "ui_countdown", 0.8)
ui("Error", "ui_error", 0.7, { cooldown = 0.2 })

-- ─── Environment ────────────────────────────────────────────────────────────
local function ambience(name: string, asset: string, volume: number, extra: { [string]: any }?)
	local cue: any = {
		assets = { asset },
		category = "Environment",
		volume = volume,
		priority = 10,
		maxVoices = 2,
		loop = true,
	}
	if extra then
		for key, value in extra do
			cue[key] = value
		end
	end
	cues[name] = cue
end
ambience("Bed.Tidewall", "amb_tidewall_bed", 1)
ambience("Bed.Observatory", "amb_observatory_bed", 1)
ambience("Bed.Glasshouse", "amb_glasshouse_bed", 1)
ambience("Bed.Outdoor", "amb_outdoor_bed", 1)
ambience("Bed.Interior", "amb_interior_bed", 1)
-- Positional machines (tag a part DriftlineAudioSource, attribute Cue = name).
ambience("Machine.Pump", "amb_pump_loop", 1, { range = "Machine", maxVoices = 4, priority = 15 })
ambience("Machine.Turbine", "amb_turbine_loop", 1, { range = "Machine", maxVoices = 4, priority = 15 })
ambience("Machine.Vent", "amb_vent_loop", 0.8, { range = "Device", maxVoices = 6, priority = 12 })
ambience("Machine.WaterFlow", "amb_waterflow_loop", 0.8, { range = "Device", maxVoices = 4, priority = 12 })
ambience("Machine.ClimateUnit", "amb_climate_loop", 0.8, { range = "Device", maxVoices = 4, priority = 12 })
ambience("Machine.Generator", "amb_generator_loop", 0.9, { range = "Machine", maxVoices = 4, priority = 15 })
-- Sweeteners: one-shots placed around the listener now and then.
ambience("Sweetener.Creak", "amb_creak_01", 0.8, {
	assets = { "amb_creak_01", "amb_creak_02" },
	loop = false,
	range = "Machine",
	pitch = { 0.85, 1.15 },
})
ambience("Sweetener.Clank", "amb_clank_01", 0.7, {
	assets = { "amb_clank_01", "amb_clank_02" },
	loop = false,
	range = "Machine",
	pitch = { 0.8, 1.1 },
})
ambience("Sweetener.Wave", "amb_wave_crash", 0.8, { loop = false, range = "Machine", pitch = { 0.9, 1.1 } })

-- ─── Music ──────────────────────────────────────────────────────────────────
local function music(name: string, asset: string, volume: number, loop: boolean)
	cues["Music." .. name] = {
		assets = { asset },
		category = "Music",
		volume = volume,
		priority = 20,
		maxVoices = 2,
		loop = loop,
	}
end
music("MainMenu", "mus_main_menu", 1, true)
music("Lobby", "mus_lobby", 1, true)
music("Training", "mus_lobby", 0.7, true)
music("MatchIntro", "mus_match_intro", 1, false)
music("Victory", "mus_victory", 1, false)
music("Defeat", "mus_defeat", 1, false)

function SoundLibrary.get(name: string): Cue?
	return cues[name]
end

-- Every asset file name any cue uses (for the import checker).
function SoundLibrary.allAssets(): { string }
	local seen, list = {}, {}
	for _, cue in cues do
		for _, asset in cue.assets do
			if not seen[asset] then
				seen[asset] = true
				table.insert(list, asset)
			end
		end
	end
	table.sort(list)
	return list
end

return SoundLibrary
