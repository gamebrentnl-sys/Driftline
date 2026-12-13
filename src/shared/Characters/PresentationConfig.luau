--[[
	PresentationConfig

	Tuning for the third-person procedural animation layers
	(src/client/Characters/CharacterPresentation.luau). All angles in degrees,
	distances in studs, spring frequencies in Hz (damping 1 = no overshoot).

	These layers sit on top of the default R15 animations and are purely
	visual. They run on every client for other players' characters (and your
	own when the camera is outside your head).
]]

return {
	Enabled = true,
	MaxDistance = 250, -- studs; characters further away skip the procedural layers

	-- Upper body follows the aim pitch (split between waist and neck).
	Aim = { Waist = 0.45, Neck = 0.55, Frequency = 6, Damping = 1 },

	-- Lean forward with speed and into turns (from acceleration).
	Lean = {
		ForwardPerSpeed = 0.28, -- degrees per stud/s of forward speed
		MaxForward = 9,
		SidePerAccel = 0.12, -- degrees per stud/s^2 of sideways acceleration
		MaxSide = 10,
		Frequency = 3.5,
		Damping = 0.9,
	},

	-- Body dips when landing; size scales with fall speed.
	Landing = { MinFallSpeed = 18, DipPerSpeed = 0.006, MaxDip = 0.28, Frequency = 5, Damping = 0.55 },

	-- Legs tuck a little while airborne; arms reach up while mantling.
	Air = { HipTuck = 14, KneeTuck = 22, Frequency = 4, Damping = 1 },
	Mantle = { ShoulderReach = 150, Frequency = 7, Damping = 1 },

	--[[
		Crouch and slide body poses. ON: the visible body lowers and the server lowers the
		head, torso and arm hitboxes with it (Shared.Characters.StanceHitboxes, server
		Characters.StanceService), so what you see is what you can hit. Set to false to go
		back to a standing visible body (the hitbox side then also needs StanceHitboxes.Enabled).
	]]
	FullBodyStances = true,
	Slide = {
		RootDrop = 1.7,
		RootLeanBack = 24,
		RootYaw = 18,
		LeadHip = 64,
		LeadKnee = -8,
		TuckHip = 28,
		TuckKnee = -100,
	},
	Crouch = { RootDrop = 0.9, Hip = 55, Knee = -95, Waist = 18 },
	StanceFrequency = 6,
}
