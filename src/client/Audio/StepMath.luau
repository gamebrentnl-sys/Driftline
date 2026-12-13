--[[
	StepMath

	Pure footstep maths (unit tested in tests/audio).

	stride(speed, config) -> (strideStuds, volume)
	  Stride length and loudness for a horizontal speed: crouch-walk, walk,
	  run, sprint bands, with stride lengths interpolated between bands.

	landCue(fallStuds, soft, hard) -> cue name or nil

	inferState(grounded, speed, verticalSpeed, sprintSpeed) -> state
	  For characters whose movement controller we can't read (other players).
]]

local StepMath = {}

function StepMath.stride(speed: number, config: { [string]: number }): (number, number)
	if speed < config.CrouchSpeed then
		return config.StrideWalk * 0.85, config.CrouchVolume
	elseif speed < config.WalkSpeed then
		local t = (speed - config.CrouchSpeed) / (config.WalkSpeed - config.CrouchSpeed)
		return config.StrideWalk, config.WalkVolume + (config.RunVolume - config.WalkVolume) * t * 0.5
	elseif speed < config.SprintSpeed then
		local t = (speed - config.WalkSpeed) / (config.SprintSpeed - config.WalkSpeed)
		return config.StrideWalk + (config.StrideRun - config.StrideWalk) * t,
			config.WalkVolume + (config.RunVolume - config.WalkVolume) * (0.5 + t * 0.5)
	end
	local t = math.clamp((speed - config.SprintSpeed) / 6, 0, 1)
	return config.StrideRun + (config.StrideSprint - config.StrideRun) * t,
		config.RunVolume + (config.SprintVolume - config.RunVolume) * t
end

function StepMath.landCue(fall: number, soft: number, hard: number): string?
	if fall >= hard then
		return "Move.LandHard"
	elseif fall >= soft then
		return "Move.LandSoft"
	end
	return nil
end

function StepMath.inferState(
	grounded: boolean,
	speed: number,
	verticalSpeed: number,
	sprintSpeed: number
): string
	if not grounded or math.abs(verticalSpeed) > 14 then
		return "Air"
	end
	-- Slides carry more speed than any run.
	if speed > sprintSpeed * 1.2 then
		return "Slide"
	end
	return "Ground"
end

return StepMath
