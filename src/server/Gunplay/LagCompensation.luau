--[[
	LagCompensation

	Keeps a short history of where every character's root was, on the server's
	clock (workspace:GetServerTimeNow(), which clients share). When a shooter
	reports a hit, the server asks: "was the hit point inside that zone at any
	moment the shooter could have been seeing?" That window runs from the hit
	time back by the shooter's ping, half the target's ping and Roblox's
	interpolation delay, capped so laggy shooters can't hit people who are long
	gone behind cover.

	Root CFrames are recorded every frame. Zone shapes come from the hitboxes'
	current pose relative to the root (limb animation changes them only a little,
	and the check has a tolerance).
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Hitboxes = require(script.Parent.Hitboxes)

type Sample = { t: number, cf: CFrame }

local LagCompensation = {}

local histories: { [Model]: { Sample } } = {}
local historySeconds = 1

function LagCompensation.start(config)
	historySeconds = config.LagCompensation.HistorySeconds
	RunService.Heartbeat:Connect(function()
		local now = Workspace:GetServerTimeNow()
		for character, history in histories do
			if not character.Parent then
				histories[character] = nil
				continue
			end
			local root = character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				table.insert(history, { t = now, cf = root.CFrame })
			end
			-- Drop samples older than the history length.
			local cut = 0
			for i, sample in history do
				if now - sample.t > historySeconds then
					cut = i
				else
					break
				end
			end
			if cut > 0 then
				local count = #history
				table.move(history, cut + 1, count, 1)
				for i = count - cut + 1, count do
					history[i] = nil
				end
			end
		end
	end)
end

function LagCompensation.track(character: Model)
	histories[character] = {}
	character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			histories[character] = nil
		end
	end)
end

local function insideBox(localPoint: Vector3, center: Vector3, half: Vector3, tolerance: number): boolean
	local d = localPoint - center
	return math.abs(d.X) <= half.X + tolerance
		and math.abs(d.Y) <= half.Y + tolerance
		and math.abs(d.Z) <= half.Z + tolerance
end

--[[
	Was `point` inside `zone` of `character` at some time in [fromTime, toTime]?
	Also interpolates between samples so fast movers don't slip between frames.
]]
function LagCompensation.wasInside(
	character: Model,
	zone: string,
	point: Vector3,
	fromTime: number,
	toTime: number,
	tolerance: number
): boolean
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local center, half = Hitboxes.zoneBounds(character, zone, root)
	if not center or not half then
		return false
	end

	local history = histories[character]
	if not history or #history == 0 then
		-- No history yet (just spawned): fall back to where it is now.
		return insideBox(root.CFrame:PointToObjectSpace(point), center, half, tolerance)
	end

	local previous: Sample? = nil
	for _, sample in history do
		if sample.t >= fromTime and sample.t <= toTime then
			if insideBox(sample.cf:PointToObjectSpace(point), center, half, tolerance) then
				return true
			end
			-- Halfway between this sample and the one before it.
			if previous then
				local mid = previous.cf:Lerp(sample.cf, 0.5)
				if insideBox(mid:PointToObjectSpace(point), center, half, tolerance) then
					return true
				end
			end
		end
		previous = sample
	end

	-- The window may fall between two samples (very short window, frame hitch).
	local newest = history[#history]
	if newest.t < fromTime then
		return insideBox(newest.cf:PointToObjectSpace(point), center, half, tolerance)
	end
	return false
end

return LagCompensation
