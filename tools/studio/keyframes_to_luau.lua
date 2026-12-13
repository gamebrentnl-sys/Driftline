--[[
	keyframes_to_luau.lua - Studio command-bar converter (spec 10, task H4, section 6.5).

	Turns a KeyframeSequence made in Studio's Animation Editor (on the imported arms rig, see
	docs/ASSET_IMPORT.md step J) into the clip data format of src/shared/Gunplay/ClipPlayer.luau,
	so a clip can be hand-animated later instead of scripted in Blender.

	Use: select the KeyframeSequence in the Explorer, paste this whole script into the command bar
	(View > Command Bar) and press Enter. Copy the printed table from the Output window into
	src/shared/Gunplay/Clips/<Weapon>.luau as  <ClipName> = { ... }  (the exported files hold one
	table per clip). Pose names must be the bone names (upperarm_l, hand_l, index_01_l, ...) or
	Root / Mag / Charge for the gun root and its groups (positions in studs of the weapon space).

	NOT TESTED in Studio yet (written without a Studio to run it in). Pose.CFrame is the bone's
	Transform relative to its bind pose, exactly what the runtime writes to Bone.Transform.
]]

local selection = game:GetService("Selection"):Get()
local sequence = selection[1]
assert(sequence and sequence:IsA("KeyframeSequence"), "select one KeyframeSequence first")

local FPS = 30
local tracks, order = {}, {}
local length = 0

local function visit(pose: Pose, time: number)
	if pose.Weight > 0 then
		local track = tracks[pose.Name]
		if not track then
			track = { times = {}, positions = {}, rotations = {} }
			tracks[pose.Name] = track
			table.insert(order, pose.Name)
		end
		local cf = pose.CFrame
		local x, y, z, qx, qy, qz, qw = (cf :: any):GetComponents()
		-- GetComponents gives the rotation matrix; build the quaternion through axis-angle.
		local axis, angle = cf.Rotation:ToAxisAngle()
		local s = math.sin(angle / 2)
		qx, qy, qz, qw = axis.X * s, axis.Y * s, axis.Z * s, math.cos(angle / 2)
		if qw < 0 then
			qx, qy, qz, qw = -qx, -qy, -qz, -qw
		end
		table.insert(track.times, time)
		table.insert(track.positions, { x, y, z })
		table.insert(track.rotations, { qx, qy, qz, qw })
	end
	for _, child in pose:GetSubPoses() do
		visit(child, time)
	end
end

local keyframes = sequence:GetKeyframes()
table.sort(keyframes, function(a, b)
	return a.Time < b.Time
end)
for _, keyframe in keyframes do
	length = math.max(length, keyframe.Time)
	for _, pose in keyframe:GetPoses() do
		visit(pose, keyframe.Time)
	end
end

local function num(n: number): string
	local text = string.format("%.4f", n):gsub("0+$", ""):gsub("%.$", "")
	return if text == "" or text == "-0" then "0" else text
end

local lines = { `{sequence.Name} = \{`, `\tfps = {FPS},`, `\tlength = {num(length)},`, "\ttracks = {" }
for _, name in order do
	local track = tracks[name]
	local moves = false
	for _, p in track.positions do
		if math.abs(p[1]) + math.abs(p[2]) + math.abs(p[3]) > 1e-4 then
			moves = true
		end
	end
	local times, positions, rotations = {}, {}, {}
	for i, t in track.times do
		table.insert(times, num(t))
		for _, c in track.positions[i] do
			table.insert(positions, num(c))
		end
		for _, c in track.rotations[i] do
			table.insert(rotations, num(c))
		end
	end
	table.insert(lines, `\t\t{name} = \{`)
	table.insert(lines, `\t\t\ttimes = \{ {table.concat(times, ", ")} \},`)
	if moves then
		table.insert(lines, `\t\t\tpositions = \{ {table.concat(positions, ", ")} \},`)
	end
	table.insert(lines, `\t\t\trotations = \{ {table.concat(rotations, ", ")} \},`)
	table.insert(lines, "\t\t},")
end
table.insert(lines, "\t},")
table.insert(lines, "\tevents = {}, -- add { t = seconds, name = \"MagSeat\" } entries by hand")
table.insert(lines, "},")
print(table.concat(lines, "\n"))
