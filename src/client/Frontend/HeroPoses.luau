--[[
	HeroPoses

	Procedural poses and short intro moves for the menu's hero preview. They
	drive an R15 rig's Motor6D.Transform directly, so they need no uploaded
	animation assets. When the hero roster ships real animations, the preview
	can play those instead and these stay as the fallback.

	A pose is a table of joint name -> rotation in degrees (X, Y, Z) in the
	joint's own space, plus RootOffset (studs) for the hips. Signs on an R15
	rig: arms/legs forward = +X, knees bend = -X, torso lean forward = -X,
	right arm out to the side = +Z, left arm out = -Z.

	An intro is a list of keyframes { t = seconds, pose = pose }; the last
	keyframe is the hero's resting pose. Keep intros short (about a second).
]]

export type Pose = { [string]: Vector3 }
export type Keyframe = { t: number, pose: Pose, event: string? }

local HeroPoses = {}

local V = Vector3.new

HeroPoses.Joints = {
	"Root",
	"Waist",
	"Neck",
	"LeftShoulder",
	"LeftElbow",
	"LeftWrist",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftHip",
	"LeftKnee",
	"LeftAnkle",
	"RightHip",
	"RightKnee",
	"RightAnkle",
}

HeroPoses.Poses = {
	Neutral = {
		LeftShoulder = V(0, 0, -6),
		RightShoulder = V(0, 0, 6),
		LeftElbow = V(8, 0, 0),
		RightElbow = V(8, 0, 0),
	},
	-- Kestrel: light on the feet, turned a little, lead hand up as if about to go.
	Poised = {
		Root = V(0, 14, 0),
		RootOffset = V(0, -0.12, 0),
		Waist = V(-4, -10, 0),
		Neck = V(2, -8, 0),
		LeftShoulder = V(34, 0, -12),
		LeftElbow = V(58, 0, 0),
		LeftWrist = V(-10, 0, 0),
		RightShoulder = V(-8, 0, 16),
		RightElbow = V(22, 0, 0),
		LeftHip = V(12, 0, -4),
		LeftKnee = V(-16, 0, 0),
		LeftAnkle = V(4, 0, 0),
		RightHip = V(-8, 0, 6),
		RightKnee = V(-6, 0, 0),
	},
	-- Lumen: both hands in front at a wrist display, head slightly down.
	Listening = {
		Root = V(0, -10, 0),
		Waist = V(-2, 8, 0),
		Neck = V(-12, 6, 6),
		LeftShoulder = V(40, 0, -8),
		LeftElbow = V(82, 0, 0),
		RightShoulder = V(26, 0, 8),
		RightElbow = V(64, 0, 0),
		LeftHip = V(2, 0, -3),
		RightHip = V(-2, 0, 4),
		RightKnee = V(-6, 0, 0),
	},
	-- Halden: wide planted stance, forearms folded across the chest.
	Braced = {
		RootOffset = V(0, -0.22, 0),
		Waist = V(4, 0, 0),
		Neck = V(4, 0, 0),
		LeftShoulder = V(42, 0, 12),
		LeftElbow = V(104, 0, 0),
		RightShoulder = V(42, 0, -12),
		RightElbow = V(104, 0, 0),
		LeftHip = V(0, 0, -10),
		LeftKnee = V(-8, 0, 0),
		RightHip = V(0, 0, 10),
		RightKnee = V(-8, 0, 0),
	},
	-- End-of-match winner: one arm raised.
	Victory = {
		Waist = V(4, 6, 0),
		Neck = V(8, 0, 0),
		RightShoulder = V(8, 0, 150),
		RightElbow = V(16, 0, 0),
		LeftShoulder = V(0, 0, -14),
		LeftElbow = V(20, 0, 0),
		LeftHip = V(0, 0, -6),
		RightHip = V(0, 0, 6),
	},
	-- End-of-match, squad eliminated: head down, shoulders dropped.
	Defeat = {
		Waist = V(-8, 0, 0),
		Neck = V(-18, 0, 0),
		LeftShoulder = V(4, 0, -3),
		RightShoulder = V(4, 0, 3),
		LeftElbow = V(4, 0, 0),
		RightElbow = V(4, 0, 0),
	},
} :: { [string]: Pose }

local P = HeroPoses.Poses

HeroPoses.Intros = {
	-- Kestrel: crouch, spring forward into a short dash lean, land in Poised.
	Dash = {
		{ t = 0, pose = P.Neutral },
		{
			t = 0.22,
			pose = {
				RootOffset = V(0, -0.8, 0.3),
				Waist = V(-26, 0, 0),
				Neck = V(16, 0, 0),
				LeftShoulder = V(-34, 0, -10),
				RightShoulder = V(-34, 0, 10),
				LeftHip = V(52, 0, 0),
				LeftKnee = V(-74, 0, 0),
				RightHip = V(48, 0, 0),
				RightKnee = V(-70, 0, 0),
			},
		},
		{
			t = 0.46,
			event = "Burst",
			pose = {
				RootOffset = V(0, 0.35, -0.9),
				Waist = V(-18, 0, 0),
				Neck = V(10, 0, 0),
				LeftShoulder = V(-40, 0, -24),
				RightShoulder = V(-40, 0, 24),
				LeftHip = V(-18, 0, 0),
				RightHip = V(30, 0, 0),
				RightKnee = V(-40, 0, 0),
			},
		},
		{ t = 1.05, pose = P.Poised },
	},
	-- Lumen: head down, then up as the sonar pulse goes out.
	Pulse = {
		{ t = 0, pose = P.Neutral },
		{
			t = 0.35,
			pose = {
				Waist = V(-6, 0, 0),
				Neck = V(-26, 0, 0),
				LeftShoulder = V(40, 0, -8),
				LeftElbow = V(86, 0, 0),
				RightShoulder = V(40, 0, 8),
				RightElbow = V(80, 0, 0),
			},
		},
		{ t = 0.5, event = "Sonar", pose = P.Listening },
		{ t = 1.0, pose = P.Listening },
	},
	-- Halden: lift a foot, stomp, settle into the brace.
	Stomp = {
		{ t = 0, pose = P.Neutral },
		{
			t = 0.32,
			pose = {
				RootOffset = V(0, 0.1, 0),
				Waist = V(4, 0, 0),
				LeftShoulder = V(10, 0, -24),
				RightShoulder = V(10, 0, 24),
				RightHip = V(56, 0, 6),
				RightKnee = V(-64, 0, 0),
			},
		},
		{
			t = 0.46,
			event = "Stomp",
			pose = {
				RootOffset = V(0, -0.36, 0),
				Waist = V(-10, 0, 0),
				LeftShoulder = V(24, 0, -10),
				RightShoulder = V(24, 0, 10),
				LeftHip = V(0, 0, -10),
				LeftKnee = V(-18, 0, 0),
				RightHip = V(6, 0, 10),
				RightKnee = V(-18, 0, 0),
			},
		},
		{ t = 1.0, pose = P.Braced },
	},
	None = {
		{ t = 0, pose = P.Neutral },
	},
} :: { [string]: { Keyframe } }

-- Lobby gestures: additive deltas on top of the base pose (spec 11, 6.4). Each starts and ends
-- with an empty pose so the rig returns to where it was.
HeroPoses.Gestures = {
	-- Member readies up: fist to the chest, chin up.
	ReadyOn = {
		{ t = 0, pose = {} },
		{
			t = 0.28,
			pose = {
				Waist = V(2, 0, 0),
				Neck = V(10, 0, 0),
				RightShoulder = V(48, 0, -24),
				RightElbow = V(105, 0, 0),
			},
		},
		{
			t = 0.55,
			pose = {
				Waist = V(2, 0, 0),
				Neck = V(10, 0, 0),
				RightShoulder = V(48, 0, -24),
				RightElbow = V(105, 0, 0),
			},
		},
		{ t = 0.8, pose = {} },
	},
	-- Member unreadies: drop the hand, a small shrug.
	ReadyOff = {
		{ t = 0, pose = {} },
		{
			t = 0.25,
			pose = {
				Waist = V(-3, 0, 0),
				Neck = V(-6, 0, 0),
				LeftShoulder = V(0, 0, -9),
				RightShoulder = V(0, 0, 9),
			},
		},
		{ t = 0.6, pose = {} },
	},
} :: { [string]: { Keyframe } }

-- One fidget per legend (original moves): the delta is scaled by the fidget envelope (0..1..0).
HeroPoses.Fidgets = {
	-- Kestrel checks the left wrist emitter.
	Kestrel = {
		LeftShoulder = V(38, 0, 6),
		LeftElbow = V(62, 0, 0),
		LeftWrist = V(-24, 0, 0),
		Neck = V(-10, 8, 0),
	},
	-- Lumen taps the wrist display (the tap wobble is added by HeroPreview).
	Lumen = {
		LeftElbow = V(14, 0, 0),
		LeftWrist = V(-8, 0, 0),
		Neck = V(-8, 0, 0),
	},
	-- Halden rolls the right shoulder.
	Halden = {
		RightShoulder = V(-22, 0, 14),
		Waist = V(0, -4, 0),
	},
} :: { [string]: Pose }

-- Adds a delta pose (scaled) onto a base pose. Returns a new pose.
function HeroPoses.add(base: Pose, delta: Pose, scale: number): Pose
	local out = table.clone(base)
	if scale == 0 then
		return out
	end
	for key, value in delta do
		out[key] = (out[key] or Vector3.zero) + value * scale
	end
	return out
end

local function smooth(x: number): number
	return x * x * (3 - 2 * x)
end

-- Blends two poses (missing joints count as zero).
function HeroPoses.blend(a: Pose, b: Pose, alpha: number): Pose
	local out: Pose = {}
	for key, value in a do
		out[key] = value:Lerp(b[key] or Vector3.zero, alpha)
	end
	for key, value in b do
		if out[key] == nil then
			out[key] = value * alpha
		end
	end
	return out
end

-- Samples an intro at time t. Returns the pose, and whether the intro is over.
function HeroPoses.sample(frames: { Keyframe }, t: number): (Pose, boolean)
	local last = frames[#frames]
	if t >= last.t then
		return last.pose, true
	end
	for i = 1, #frames - 1 do
		local a, b = frames[i], frames[i + 1]
		if t >= a.t and t < b.t then
			return HeroPoses.blend(a.pose, b.pose, smooth((t - a.t) / (b.t - a.t))), false
		end
	end
	return frames[1].pose, false
end

-- Small idle motion layered on any pose: breathing, a slow weight shift and
-- a glance. amount = 0 turns it off (reduced motion).
function HeroPoses.idle(pose: Pose, t: number, amount: number): Pose
	if amount <= 0 then
		return pose
	end
	local out = table.clone(pose)
	local breathe = math.sin(t * 1.6) * 1.6 * amount
	local shift = math.sin(t * 0.45) * 1.4 * amount
	local glance = math.sin(t * 0.23) * 5 * amount
	out.Waist = (out.Waist or Vector3.zero) + V(breathe, 0, 0)
	out.Neck = (out.Neck or Vector3.zero) + V(-breathe * 0.5, glance, 0)
	out.Root = (out.Root or Vector3.zero) + V(0, 0, shift)
	out.LeftShoulder = (out.LeftShoulder or Vector3.zero) + V(0, 0, -breathe * 0.6)
	out.RightShoulder = (out.RightShoulder or Vector3.zero) + V(0, 0, breathe * 0.6)
	return out
end

-- Returns the events whose time falls in (from, to].
function HeroPoses.events(frames: { Keyframe }, from: number, to: number): { string }
	local list = {}
	for _, frame in frames do
		if frame.event and frame.t > from and frame.t <= to then
			table.insert(list, frame.event)
		end
	end
	return list
end

return HeroPoses
