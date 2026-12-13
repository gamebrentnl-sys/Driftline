--[[
	ShadowBudget (client)

	Shadow-casting local lights (PointLight / SpotLight / SurfaceLight with
	Shadows on) are the most expensive part of a lit interior. Builders on
	the server already keep shadows only where they matter; this keeps at
	most `limit` of those lights casting shadows at once on this screen,
	picking the ones nearest the camera, and gives shadows back when you move
	on. The light itself (color, brightness, range) never changes.

	The limit comes from the graphics preset (GraphicsQuality ShadowLights):
	Low 0, Medium 5, High 10, Ultra 12, Cinematic 12 (the engine flickers above ~16 shadowed lights). Changes are local to
	this client. Only lights that were built with shadows on are managed;
	effect lights (muzzle flashes etc.) are created without shadows.

	Cost: one pass over the managed lights every RefreshSeconds (sort by
	distance), plus a DescendantAdded listener on Workspace.
]]

local Workspace = game:GetService("Workspace")

local ShadowBudget = {}

ShadowBudget.RefreshSeconds = 0.5

type Entry = { light: Light, holder: BasePart }

local entries: { Entry } = {}
local known: { [Light]: boolean } = {}
local limit = math.huge
local elapsed = 0
local started = false

local function consider(item: Instance)
	if not item:IsA("Light") or known[item] or not item.Shadows then
		return
	end
	local holder = item.Parent
	if not (holder and holder:IsA("BasePart")) then
		return
	end
	known[item] = true
	table.insert(entries, { light = item, holder = holder })
end

function ShadowBudget.start()
	if started then
		return
	end
	started = true
	for _, item in Workspace:GetDescendants() do
		consider(item)
	end
	Workspace.DescendantAdded:Connect(consider)
end

function ShadowBudget.setLimit(count: number)
	limit = count
	elapsed = ShadowBudget.RefreshSeconds -- refresh on the next step
end

function ShadowBudget.refresh()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	-- Drop lights that were destroyed.
	local live = {}
	for _, entry in entries do
		if entry.light.Parent and entry.holder.Parent then
			table.insert(live, entry)
		else
			known[entry.light] = nil
		end
	end
	entries = live
	if limit >= #entries then
		for _, entry in entries do
			entry.light.Shadows = true
		end
		return
	end
	local distance: { [Entry]: number } = {}
	for _, entry in entries do
		distance[entry] = (entry.holder.Position - eye).Magnitude
	end
	table.sort(entries, function(a, b)
		return distance[a] < distance[b]
	end)
	for i, entry in entries do
		local on = i <= limit
		if entry.light.Shadows ~= on then
			entry.light.Shadows = on
		end
	end
end

function ShadowBudget.step(dt: number)
	elapsed += dt
	if elapsed < ShadowBudget.RefreshSeconds then
		return
	end
	elapsed = 0
	ShadowBudget.refresh()
end

-- For the performance overlay / report: managed lights and how many cast shadows now.
function ShadowBudget.stats(): (number, number)
	local on = 0
	for _, entry in entries do
		if entry.light.Shadows then
			on += 1
		end
	end
	return #entries, on
end

return ShadowBudget
