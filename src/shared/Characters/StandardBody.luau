--[[
	StandardBody

	The one body every player has in Driftline (decision D1, docs/specs/hands-and-characters.md
	7.3): default R15 proportions, every body scale fixed. Hitboxes and hero meshes therefore
	fit identically for everyone, whatever avatar a player owns. Pure data and math, no engine
	state, so Lune tests can use it.

	The server applies it (src/server/Characters/StandardBodyService.luau) and Hitboxes sizes
	its boxes from `hitboxSize` so a stretched avatar can never get a bigger box.
]]

local ReferenceRig = require(script.Parent.ReferenceRig)

local StandardBody = {}

-- Humanoid scale NumberValue names (Humanoid.AutomaticScalingEnabled rigs) and their fixed values.
-- Standard R15 avatar: height/width/depth/head 1, body type 0, proportion 0.
StandardBody.Scales = {
	BodyHeightScale = 1,
	BodyWidthScale = 1,
	BodyDepthScale = 1,
	HeadScale = 1,
	BodyTypeScale = 0,
	BodyProportionScale = 0,
}

-- Same fixed values by the HumanoidDescription property names (for rigs built from a description).
StandardBody.DescriptionScales = {
	HeightScale = 1,
	WidthScale = 1,
	DepthScale = 1,
	HeadScale = 1,
	BodyTypeScale = 0,
	ProportionScale = 0,
}

-- Standard size of an R15 limb (studs), or nil for a part that is not part of the standard rig.
function StandardBody.limbSize(limbName: string): Vector3?
	local ref = ReferenceRig[limbName]
	return if ref then ref.size else nil
end

--[[
	Size of the hitbox for a limb. Standard limbs ignore the live limb size, so a player whose
	avatar scales differ still gets the standard box; other parts (R6 names, accessories) keep
	their own size. `padding` is GunplayConfig.HitboxPadding.
]]
function StandardBody.hitboxSize(limbName: string, liveSize: Vector3, padding: number): Vector3
	local standard = StandardBody.limbSize(limbName) or liveSize
	return standard * (1 + padding)
end

-- True when every scale value present on the humanoid already equals the standard.
function StandardBody.isStandard(values: { [string]: number }): boolean
	for name, wanted in StandardBody.Scales do
		local have = values[name]
		if have ~= nil and math.abs(have - wanted) > 1e-4 then
			return false
		end
	end
	return true
end

return StandardBody
