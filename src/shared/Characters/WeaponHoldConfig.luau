--[[
	WeaponHoldConfig

	Tuning for the third-person weapon hold (spec 10 task C4): the gun every
	other player (and you, when the camera is outside) carries, and the upper-body
	pose that holds it. Hold points are in the UpperTorso's frame (X right, Y up,
	-Z forward), angles in degrees, distances in studs.

	The numbers below are a first guess from the R15 proportions (full arm reach
	is about 2.2 studs); they must be tuned by eye in Studio. Visual only.
]]

return {
	Enabled = true,

	-- Which characters get a gun: within this distance, nearest N only.
	Range = 150,
	MaxHeld = 24,
	RefreshInterval = 0.5, -- seconds between "who is near enough" updates

	-- The viewmodel's Gun/Guard/Mag parts are used until the world LOD
	-- (DriftlineAssets.WorldWeapons.<Weapon>, weapon-models W5) is imported.
	GunScale = 0.85,
	-- Gun-space point under the right hand (the viewmodel puts the grip here).
	GripPoint = Vector3.new(0, -0.34, 0.16),

	-- Ready pose: where the right hand's centre sits in torso space.
	RightHand = Vector3.new(0.12, 0.05, -0.5),
	-- Left hand: the gun's own left-hand point (gun space) is used when the
	-- weapon has one, else this offset from the right hand.
	LeftHandFallback = Vector3.new(0, 0.16, -1.2),
	-- Elbows bend toward these directions (torso space).
	RightPole = Vector3.new(0.6, -1, 0.4),
	LeftPole = Vector3.new(-0.6, -1, 0.4),
	MaxStretch = 0.999,

	-- Sprint: gun lowered and turned across the chest, around the right hand.
	Sprint = { Pitch = -35, Yaw = 25, Roll = 0 },

	BlendTime = 0.15, -- seconds to blend the hold in and out (equip, holster, downed)
	ChestDrop = 0.0, -- extra drop of the ready pose when crouching (reserved)
}
