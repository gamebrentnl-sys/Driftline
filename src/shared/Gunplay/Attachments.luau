--[[
	Attachments

	A data-driven attachment framework. Each attachment belongs to one slot and
	changes a weapon's stats through simple multipliers or overrides; each weapon
	lists which slots it has and which attachments fit. Attachments.resolve()
	turns a base weapon plus a selection into the effective stats that the
	client AND the server use, so balance is identical on both sides.

	Slots
	  Optic   sight: zoom and aim speed; `Reticle` names the sight for the viewmodel
	  Barrel  recoil and muzzle flash
	  Mag     magazine size (per magazine class) and reload speed
	  Stock   handling: aim, draw and reload speed, sway
	  Module  weapon-specific tech (e.g. a faster shotgun choke)

	Balance safety
	  Attachments are only selectable outside live matches (training range,
	  Studio) unless AllowInMatches is turned on after testing. Values are
	  approximate Apex-style tiers (white/blue/purple), not data from Apex.

	Visual attachment points: viewmodels should expose attachments named
	OpticMount, MuzzleMount, MagMount, StockMount and ModuleMount (see the
	AttachmentsChanged weapon event).
]]

local Attachments = {}

Attachments.Slots = { "Optic", "Barrel", "Mag", "Stock", "Module" }

Attachments.AllowInMatches = false -- turn on only after the values are play-tested

export type Attachment = {
	Slot: string,
	DisplayName: string,
	Tier: number, -- 1 white, 2 blue, 3 purple (0 = no tier)
	Fits: { string }?, -- weapon ids it fits; nil = every weapon with the slot
	Set: { [string]: any }?, -- stat overrides
	Multiply: { [string]: number }?, -- stat multipliers
	MagSizes: { [string]: number }?, -- magazine size by the weapon's MagClass
	Reticle: string?,
}

-- ─── Catalogue ──────────────────────────────────────────────────────────────
Attachments.Catalogue = {
	-- Optics. Zoom replaces the iron-sight zoom; heavier optics aim a bit slower.
	Optic_Halo1x = {
		Slot = "Optic",
		DisplayName = "Halo 1x",
		Tier = 1,
		Set = { AdsZoom = 1.1 },
		Reticle = "Ring",
	},
	Optic_Lens2x = {
		Slot = "Optic",
		DisplayName = "Lens 2x",
		Tier = 2,
		Set = { AdsZoom = 2 },
		Multiply = { AdsInTime = 1.08, AdsOutTime = 1.05 },
		Reticle = "Chevron",
	},
	Optic_Ranger3x = {
		Slot = "Optic",
		DisplayName = "Ranger 3x",
		Tier = 3,
		Fits = { "Kestrel" },
		Set = { AdsZoom = 3 },
		Multiply = { AdsInTime = 1.15, AdsOutTime = 1.1 },
		Reticle = "Post",
	},

	-- Barrels: less recoil (the pattern keeps its shape) and a smaller flash.
	Barrel_Damper1 = {
		Slot = "Barrel",
		DisplayName = "Damper I",
		Tier = 1,
		Multiply = { RecoilScale = 0.92, FlashScale = 0.85 },
	},
	Barrel_Damper2 = {
		Slot = "Barrel",
		DisplayName = "Damper II",
		Tier = 2,
		Multiply = { RecoilScale = 0.86, FlashScale = 0.7 },
	},
	Barrel_Damper3 = {
		Slot = "Barrel",
		DisplayName = "Damper III",
		Tier = 3,
		Multiply = { RecoilScale = 0.8, FlashScale = 0.55 },
	},

	-- Magazines: bigger mags by class, and higher tiers reload a little faster.
	Mag_Ext1 = {
		Slot = "Mag",
		DisplayName = "Extended Mag I",
		Tier = 1,
		MagSizes = { Rifle = 28, Light = 25, Shell = 7 },
	},
	Mag_Ext2 = {
		Slot = "Mag",
		DisplayName = "Extended Mag II",
		Tier = 2,
		MagSizes = { Rifle = 30, Light = 27, Shell = 7 },
		Multiply = { TacticalReload = 0.96, EmptyReload = 0.96 },
	},
	Mag_Ext3 = {
		Slot = "Mag",
		DisplayName = "Extended Mag III",
		Tier = 3,
		MagSizes = { Rifle = 32, Light = 30, Shell = 8 },
		Multiply = { TacticalReload = 0.92, EmptyReload = 0.92 },
	},

	-- Stocks: handling.
	Stock_Brace1 = {
		Slot = "Stock",
		DisplayName = "Brace I",
		Tier = 1,
		Multiply = { AdsInTime = 0.9, AdsOutTime = 0.9, DrawTime = 0.9, SwayScale = 0.85 },
	},
	Stock_Brace2 = {
		Slot = "Stock",
		DisplayName = "Brace II",
		Tier = 2,
		Multiply = {
			AdsInTime = 0.85,
			AdsOutTime = 0.85,
			DrawTime = 0.85,
			TacticalReload = 0.97,
			EmptyReload = 0.97,
			SwayScale = 0.7,
		},
	},
	Stock_Brace3 = {
		Slot = "Stock",
		DisplayName = "Brace III",
		Tier = 3,
		Multiply = {
			AdsInTime = 0.8,
			AdsOutTime = 0.8,
			DrawTime = 0.8,
			TacticalReload = 0.94,
			EmptyReload = 0.94,
			SwayScale = 0.55,
		},
	},

	-- Weapon-specific modules.
	Module_SnapChoke = {
		Slot = "Module",
		DisplayName = "Snap Choke",
		Tier = 3,
		Fits = { "Breaker" },
		Multiply = { ChokeTime = 0.5 },
	},
	Module_SteadyCoil = {
		Slot = "Module",
		DisplayName = "Steady Coil",
		Tier = 2,
		Fits = { "Wisp" },
		Multiply = { RecoilRandomScale = 0.5 },
	},
}

-- Which slots each weapon has, and its magazine class.
Attachments.WeaponSlots = {
	Kestrel = { Slots = { Optic = true, Barrel = true, Mag = true, Stock = true }, MagClass = "Rifle" },
	Wisp = {
		Slots = { Optic = true, Barrel = true, Mag = true, Stock = true, Module = true },
		MagClass = "Light",
	},
	Breaker = { Slots = { Optic = true, Mag = true, Stock = true, Module = true }, MagClass = "Shell" },
}

-- ─── Rules ──────────────────────────────────────────────────────────────────
-- Does `attachmentId` fit `weaponId`? Returns ok and a reason when it doesn't.
function Attachments.fits(weaponId: string, attachmentId: string): (boolean, string?)
	local attachment = Attachments.Catalogue[attachmentId]
	if not attachment then
		return false, "unknown attachment"
	end
	local weaponInfo = Attachments.WeaponSlots[weaponId]
	if not weaponInfo or not weaponInfo.Slots[attachment.Slot] then
		return false, "weapon has no " .. attachment.Slot .. " slot"
	end
	if attachment.Fits and not table.find(attachment.Fits, weaponId) then
		return false, "does not fit this weapon"
	end
	if attachment.MagSizes and not attachment.MagSizes[weaponInfo.MagClass] then
		return false, "no magazine for this weapon class"
	end
	return true, nil
end

-- Every attachment that fits a weapon's slot, best tier last.
function Attachments.optionsFor(weaponId: string, slot: string): { string }
	local list = {}
	for id, attachment in Attachments.Catalogue do
		if attachment.Slot == slot and Attachments.fits(weaponId, id) then
			table.insert(list, id)
		end
	end
	table.sort(list, function(a, b)
		local ta, tb = Attachments.Catalogue[a].Tier, Attachments.Catalogue[b].Tier
		if ta ~= tb then
			return ta < tb
		end
		return a < b
	end)
	return list
end

-- Cleans a selection: drops unknown or ill-fitting entries and wrong slots.
function Attachments.sanitize(weaponId: string, selection: any): { [string]: string }
	local clean = {}
	if type(selection) ~= "table" then
		return clean
	end
	for _, slot in Attachments.Slots do
		local id = selection[slot]
		if
			type(id) == "string"
			and Attachments.fits(weaponId, id)
			and Attachments.Catalogue[id].Slot == slot
		then
			clean[slot] = id
		end
	end
	return clean
end

--[[
	Effective weapon stats: a copy of `base` with every selected attachment
	applied. Fields added: Attachments (the selection), SwayScale,
	RecoilRandomScale, Reticle. Never changes `base`.
]]
function Attachments.resolve(weaponId: string, base, selection: { [string]: string }?)
	local weapon = table.clone(base)
	weapon.SwayScale = base.SwayScale or 1
	weapon.RecoilRandomScale = base.RecoilRandomScale or 1
	weapon.FlashScale = base.FlashScale or 1
	weapon.Attachments = {}
	local clean = Attachments.sanitize(weaponId, selection)
	local magClass = Attachments.WeaponSlots[weaponId] and Attachments.WeaponSlots[weaponId].MagClass
	for _, slot in Attachments.Slots do
		local id = clean[slot]
		if id then
			local attachment = Attachments.Catalogue[id]
			weapon.Attachments[slot] = id
			if attachment.Set then
				for key, value in attachment.Set do
					weapon[key] = value
				end
			end
			if attachment.Multiply then
				for key, factor in attachment.Multiply do
					if type(weapon[key]) == "number" then
						weapon[key] *= factor
					end
				end
			end
			if attachment.MagSizes and magClass and attachment.MagSizes[magClass] then
				weapon.MagSize = attachment.MagSizes[magClass]
			end
			if attachment.Reticle then
				weapon.Reticle = attachment.Reticle
			end
		end
	end
	return weapon
end

return Attachments
