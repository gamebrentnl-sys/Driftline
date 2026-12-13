--[[
	PingSlots

	Per-player buckets of pings. Adding a ping to a full bucket evicts that
	player's oldest ping of the same bucket ("only one at a time"). Pure logic:
	used by the server (authority) and the client (to mirror predictions).

	  local slots = PingSlots.new({ Location = 1, Enemy = 1, Item = 3 })
	  local evicted = slots:add(ownerId, "Location", pingId)  -- { ids removed }
	  slots:remove(pingId)
	  slots:ownerOf(pingId)
]]

local PingSlots = {}
PingSlots.__index = PingSlots

function PingSlots.new(limits: { [string]: number })
	return setmetatable({
		limits = limits,
		buckets = {} :: { [any]: { [string]: { any } } },
		index = {} :: { [any]: { owner: any, slot: string } },
	}, PingSlots)
end

function PingSlots.add(self: any, owner: any, slot: string, id: any): { any }
	local evicted = {}
	local perOwner = self.buckets[owner]
	if not perOwner then
		perOwner = {}
		self.buckets[owner] = perOwner
	end
	local list = perOwner[slot]
	if not list then
		list = {}
		perOwner[slot] = list
	end
	table.insert(list, id)
	self.index[id] = { owner = owner, slot = slot }
	local limit = self.limits[slot] or 1
	while #list > limit do
		local oldest = table.remove(list, 1)
		self.index[oldest] = nil
		table.insert(evicted, oldest)
	end
	return evicted
end

function PingSlots.remove(self: any, id: any)
	local info = self.index[id]
	if not info then
		return
	end
	self.index[id] = nil
	local list = self.buckets[info.owner] and self.buckets[info.owner][info.slot]
	if list then
		local at = table.find(list, id)
		if at then
			table.remove(list, at)
		end
	end
end

function PingSlots.ownerOf(self: any, id: any): any
	local info = self.index[id]
	return if info then info.owner else nil
end

-- All ids a player has placed.
function PingSlots.idsOf(self: any, owner: any): { any }
	local out = {}
	local perOwner = self.buckets[owner]
	if perOwner then
		for _, list in perOwner do
			for _, id in list do
				table.insert(out, id)
			end
		end
	end
	return out
end

function PingSlots.forgetOwner(self: any, owner: any)
	for _, id in self:idsOf(owner) do
		self.index[id] = nil
	end
	self.buckets[owner] = nil
end

function PingSlots.clear(self: any)
	table.clear(self.buckets)
	table.clear(self.index)
end

return PingSlots
