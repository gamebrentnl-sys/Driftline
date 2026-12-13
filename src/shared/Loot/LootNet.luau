--[[
	LootNet

	Remote names and the wire format of the inventory (spec 02, section 6.8).
	Pure: no engine calls. The server sends a full snapshot on join/respawn/resync
	and diffs in between; the client rebuilds its mirror with applyDiff.

	A snapshot is just the InventoryMath inventory table (plain data).
	A diff is a list of ops:
	  { "bag", tier }
	  { "slot", index, id, count }      -- set slot (id nil = remove it)
	  { "slots", n }                   -- slot list length after the ops (truncate)
	  { "weapon", index, id|false, mag }
	  { "active", index }
	  { "armor", tier, fraction }
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local InventoryMath = require(script.Parent.InventoryMath)
local LootConfig = require(script.Parent.LootConfig)

local LootNet = {}

LootNet.Folder = "DriftlineLoot"
LootNet.Remotes = {
	-- client -> server
	Pickup = "Pickup",
	Drop = "Drop",
	Use = "Use",
	EquipSlot = "EquipSlot",
	BoxTake = "BoxTake",
	-- server -> client
	InventorySnapshot = "InventorySnapshot",
	InventoryDiff = "InventoryDiff",
	LootNear = "LootNear",
	Feedback = "Feedback", -- { kind = "Pickup"|"Full"|..., id, count }
}

-- Reasons the server may send back in Feedback.
LootNet.Reasons = {
	"InventoryFull",
	"BetterArmorEquipped",
	"BetterBackpackEquipped",
	"TooFar",
	"Gone",
	"Busy",
	"NotAllowed",
}

-- Returns the remotes table (name -> RemoteEvent). The server creates them, clients wait.
function LootNet.get(): { [string]: RemoteEvent }
	local folder
	if RunService:IsServer() then
		folder = ReplicatedStorage:FindFirstChild(LootNet.Folder)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = LootNet.Folder
			folder.Parent = ReplicatedStorage
		end
		for _, name in LootNet.Remotes do
			if not folder:FindFirstChild(name) then
				local remote = Instance.new("RemoteEvent")
				remote.Name = name
				remote.Parent = folder
			end
		end
	else
		folder = ReplicatedStorage:WaitForChild(LootNet.Folder)
	end
	local remotes = {}
	for _, name in LootNet.Remotes do
		remotes[name] = folder:WaitForChild(name) :: RemoteEvent
	end
	return remotes
end

function LootNet.snapshot(inv: InventoryMath.Inventory): InventoryMath.Inventory
	return InventoryMath.clone(inv)
end

-- Ops that turn `old` into `new`. Empty list = nothing changed.
function LootNet.diff(old: InventoryMath.Inventory, new: InventoryMath.Inventory): { { any } }
	local ops = {}
	if old.backpack ~= new.backpack then
		table.insert(ops, { "bag", new.backpack })
	end
	local count = math.max(#old.slots, #new.slots)
	for i = 1, count do
		local a, b = old.slots[i], new.slots[i]
		if (a and a.id) ~= (b and b.id) or (a and a.count) ~= (b and b.count) then
			table.insert(ops, { "slot", i, b and b.id, b and b.count })
		end
	end
	if #old.slots ~= #new.slots then
		table.insert(ops, { "slots", #new.slots })
	end
	for i = 1, LootConfig.Inventory.WeaponSlots do
		local a, b = old.weapons[i], new.weapons[i]
		if (a and a.id) ~= (b and b.id) or (a and a.mag) ~= (b and b.mag) then
			table.insert(ops, { "weapon", i, if b then b.id else false, b and b.mag })
		end
	end
	if old.activeWeapon ~= new.activeWeapon then
		table.insert(ops, { "active", new.activeWeapon })
	end
	if old.armorTier ~= new.armorTier or old.armorFraction ~= new.armorFraction then
		table.insert(ops, { "armor", new.armorTier, new.armorFraction })
	end
	return ops
end

-- Applies a diff to a client mirror (mutates `inv`). Ignores malformed ops.
function LootNet.applyDiff(inv: InventoryMath.Inventory, ops: { { any } })
	for _, op in ops do
		local kind = op[1]
		if kind == "bag" and type(op[2]) == "number" then
			inv.backpack = op[2]
		elseif kind == "slot" and type(op[2]) == "number" then
			if type(op[3]) == "string" and type(op[4]) == "number" then
				inv.slots[op[2]] = { id = op[3], count = op[4] }
			else
				inv.slots[op[2]] = nil
			end
		elseif kind == "slots" and type(op[2]) == "number" then
			for i = #inv.slots, op[2] + 1, -1 do
				inv.slots[i] = nil
			end
		elseif kind == "weapon" and type(op[2]) == "number" then
			inv.weapons[op[2]] = if type(op[3]) == "string" then { id = op[3], mag = op[4] } else false
		elseif kind == "active" and type(op[2]) == "number" then
			inv.activeWeapon = op[2]
		elseif kind == "armor" and type(op[2]) == "number" then
			inv.armorTier = op[2]
			inv.armorFraction = if type(op[3]) == "number" then op[3] else 1
		end
	end
end

return LootNet
