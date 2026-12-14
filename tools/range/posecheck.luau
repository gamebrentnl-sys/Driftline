-- Run separately with Lune against the assembled place. No renderer or user input.
local r = require("@lune/roblox")
local env = require("../../tests/lib/Env")
local place = env.loadPlace(require("@lune/process").args[1])
local function module(name)
	return place.require(place.find("StarterPlayer.StarterPlayerScripts.Client.Gunplay." .. name))
end
local config = place.require(place.find("ReplicatedStorage.Shared.Gunplay.GunplayConfig"))

local player = r.Instance.new("Player")
player:SetAttribute("Legend", "Kestrel")
player:SetAttribute("DL_InPractice", true)
local withArt = require("@lune/process").args[2] == "art"
local withFinish = require("@lune/process").args[3] == "finish"
local finishes
local snapshot = require("@lune/process").args[4]
local frames = 0
local defaultTrack = config.Viewmodel.Fov.TrackKick
r.implementMethod("Workspace", "BulkMoveTo", function(_, parts, poses)
	assert(#parts == #poses, "stale poses on swap")
	for i, part in parts do
		assert(not part.CanQuery and not part.CanTouch and not part.CanCollide, "interactive cosmetic part")
		assert(poses[i].Position.Magnitude < 15, "invalid pose")
	end
	frames += 1
end)
local camera = r.Instance.new("Camera")
camera.CFrame = r.CFrame.identity
place.game:GetService("Workspace").CurrentCamera = camera
for _, tracking in { defaultTrack, true } do
	if tracking ~= defaultTrack then
		-- Lune module handles can be distinct across requires. Change the test copy
		-- before loading Viewmodel and assert that three real scale changes occurred.
		place = env.loadPlace(require("@lune/process").args[1])
		place.game:GetService("Workspace").CurrentCamera = camera
		local settings = place.find("ReplicatedStorage.Shared.Gunplay.GunplayConfig")
		settings.Source = settings.Source:gsub("TrackKick = false", "TrackKick = true")
		config = place.require(settings)
	end
	local view = module("Viewmodel")
	local meshes = module("YardMeshes")
	local collection = module("YardCollection")
	if withFinish and not finishes then
		finishes = require("../finish/fixture")(collection)
	end
	local library = if withArt then require("./meshfixture")(place, meshes) else nil
	view._connectEvents = function() end
	local vm = view.new()
	vm._player = player
	player:SetAttribute("DL_InPractice", true)
	print("TrackKick", tracking)
	if library then
		local probe = view.new()
		probe._player = player
		probe:setWeapon("Kestrel", config.Weapons.Kestrel)
		local built = probe._built
		local count = #built.parts
		built.waitForHands = true
		assert(
			not meshes.install(built, { Left = library.Left }) and #built.parts == count,
			"partial hand install"
		)
		assert(
			meshes.install(built, { Left = library.Left, Right = library.Right })
				and #built.parts == count + 2,
			"simple hand fallback"
		)
		local sleeves = 0
		for _, part in built.parts do
			if part.Name:find("Forearm_Sleeve") and part.Transparency < 1 then
				sleeves += 1
			end
		end
		assert(sleeves == 2, "missing original sleeves in fallback")
		built.model:Destroy()
		print("Fallback install passed")
	end
	for _, id in { "Kestrel", "Breaker", "Wisp", "Kestrel" } do
		local data = config.Weapons[id]
		vm:setWeapon(id, data)
		local built = vm._built
		assert(built.imported and built.yard and built.bounce and built.dial, "missing yard presentation")
		assert(
			built.joints.Left and built.joints.Right and built.heroArms == "Kestrel",
			"missing wrist joints"
		)
		if withArt then
			built.waitForHands, built.waitForTrim = true, id
			assert(meshes.install(built, library) and built.fingers, "hand replacement missing")
		end
		if withFinish then
			built.pendingFinish = id
			local oldCount = #built.parts
			assert(not collection.install(built, {}) and #built.parts == oldCount, "not ready")
			assert(collection.install(built, finishes), "missing finish")
			assert(#built.parts == oldCount + #finishes[id], "missing display surfaces")
			for i, part in built.parts do
				if part.Name == "Gun_Body" then
					assert(part.Transparency == 1, "old exterior still visible")
				end
				if built.looks[i] == "Screen" then
					assert(part.Transparency ~= 1, "display hidden")
				end
			end
		end
		local pairsBySide = {}
		for side, joint in built.joints do
			local item = { joint = joint }
			for i, part in built.parts do
				if part.Name == (if withArt then "Yard_" .. side else side .. "Hand_Glove") then
					item.hand = i
				elseif withArt and part.Name == side .. "Forearm_Sleeve" then
					assert(part.Transparency == 1, "old sleeve still visible")
				elseif part.Name == (if withArt then "Yard_Sleeve" .. side else side .. "Forearm_Sleeve") then
					item.arm = i
				end
			end
			pairsBySide[side] = item
		end
		local peak = 0
		local scales = {}
		for _, fov in { 65, 85, 105 } do
			camera.FieldOfView = fov
			for i = 0, 255 do
				local previous = vm._rootCFrame
				vm:update(1 / 60, camera, {
					worldFov = fov,
					grounded = true,
					ads = 0,
					moveSpeed = 0,
					ammo = 8,
					magSize = 12,
					velocity = r.Vector3.zero,
					drawProgress = math.min(i / 24, 1),
					inspectProgress = if i >= 30 and i <= 150
						then (i - 30) / 120
						elseif i >= 165 and i <= 201 then (i - 165) / 120
						else nil,
				})
				if snapshot and withArt and not tracking and fov == 85 and (i == 27 or i == 66) then
					require("../finish/sample")(vm, library, snapshot .. "/" .. id .. tostring(i) .. ".json")
				end
				for _, pair in pairsBySide do
					local function world(index)
						local wrist = vm:_map(pair.joint.wrist)
						return vm._cframes[index] * vm._mapped[index]:PointToObjectSpace(wrist)
					end
					peak = math.max(peak, (world(pair.hand) - world(pair.arm)).Magnitude)
				end
				scales[vm._scale] = true
				if i == 202 then
					local _, angle = previous:ToObjectSpace(vm._rootCFrame):ToAxisAngle()
					assert(math.abs(angle) < math.rad(6), "abrupt interruption")
				end
				if i == 215 then
					assert(not vm._actionBlend.fromAction, "blend did not finish")
				end
			end
		end
		if withArt then
			for _, item in built.fingers do
				assert(item.mesh.writes > 0, "static glove")
				print(item.part.Name, "max vertex travel", item.mesh.peak)
			end
		end
		assert(built.counterLabel.Text == "08" and built.dial.total.Text == "12", "incorrect display")
		local n = 0
		for _ in scales do
			n += 1
		end
		assert(n == (if config.Viewmodel.Fov.TrackKick then 3 else 1), "unexpected projection scale")
		assert(peak < 0.0001, "wrist seam drifted")
		print(id, #built.parts, "parts", frames, "frames, max wrist error", peak)
	end
	player:SetAttribute("DL_InPractice", false)
	vm:setWeapon("Kestrel", config.Weapons.Kestrel)
	assert(not vm._built.yard and not vm._built.bounce and not vm._built.dial, "yard art outside practice")
	print("Outside practice uses the original presentation")
end
