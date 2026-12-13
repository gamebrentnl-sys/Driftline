--[[
	MovementModifiers

	A tiny shared table that other systems (gunplay, later abilities) write to and
	the movement controller reads every frame. It keeps gunplay out of the movement
	code: gunplay never touches the controller, it only sets these fields.

	speedMultiplier  Multiplies walk, sprint and crouch speed (not slides or air).
	                 Gunplay sets it while aiming down sights, e.g. 0.5 for rifles.
	sprintBlocked    true while you can't sprint: aiming, firing, or the moment
	                 after you press fire while sprinting.

	lock          nil, or a table written by the knockdown client (DownedClient) while you are
	              downed, reviving or otherwise rooted:
	                speedMultiplier  multiplies walk speed (0.3 crawl, 0 = stuck in place)
	                jumpBlocked / slideBlocked / crouchBlocked / sprintBlocked  booleans
	              Gunplay overwrites speedMultiplier every frame, so the lock is separate.

	Only the client that owns the character uses this.
]]

export type Lock = {
	speedMultiplier: number,
	jumpBlocked: boolean,
	slideBlocked: boolean,
	crouchBlocked: boolean,
	sprintBlocked: boolean,
}

local MovementModifiers = {
	speedMultiplier = 1,
	sprintBlocked = false,
	lock = nil :: Lock?,
}

return MovementModifiers
