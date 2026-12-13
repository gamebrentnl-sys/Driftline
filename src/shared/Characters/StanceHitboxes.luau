--!strict
--[[
	StanceHitboxes

	Pure rules for the crouch and slide hitboxes (spec 10, Apex feel): while a
	character visibly crouches or slides, its head, torso and arm hitboxes drop
	by the same amount the visible body drops (PresentationConfig Crouch/Slide
	RootDrop), so what you see is what you can hit. Legs stay.

	The stance comes from the cosmetic pose attribute DLPose (reported by the
	client), so the server only believes it when the character's real speed fits:
	a crouch is only accepted at crouch-walk speed or slower, a slide only while
	the character is actually moving fast. Otherwise the hitboxes stay standing,
	so claiming "Crouch" while sprinting buys nothing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage.Shared.MovementConfig)
local Presentation = require(ReplicatedStorage.Shared.Characters.PresentationConfig)

local StanceHitboxes = {}

-- Limbs whose hitboxes follow the lowered upper body.
StanceHitboxes.LoweredLimbs = {
	Head = true,
	UpperTorso = true,
	LowerTorso = true,
	LeftUpperArm = true,
	LeftLowerArm = true,
	LeftHand = true,
	RightUpperArm = true,
	RightLowerArm = true,
	RightHand = true,
}

-- Speed limits (studs/s) for believing a stance, with slack for lag and slopes.
StanceHitboxes.CrouchMaxSpeed = MovementConfig.CrouchSpeed * 1.4
StanceHitboxes.SlideMinSpeed = MovementConfig.SlideEndSpeed * 0.6

StanceHitboxes.Enabled = true

-- How far (studs) the head/torso/arm hitboxes drop for a pose ("Crouch", "Slide",
-- anything else = 0) at a horizontal speed.
function StanceHitboxes.dropFor(pose: any, speed: number): number
	if not StanceHitboxes.Enabled or type(pose) ~= "string" or speed ~= speed then
		return 0
	end
	if pose == "Crouch" and speed <= StanceHitboxes.CrouchMaxSpeed then
		return Presentation.Crouch.RootDrop
	end
	if pose == "Slide" and speed >= StanceHitboxes.SlideMinSpeed then
		return Presentation.Slide.RootDrop
	end
	return 0
end

return StanceHitboxes
