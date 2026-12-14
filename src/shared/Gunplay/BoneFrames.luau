--[[
	BoneFrames

	Pure maths for writing authored bone rotations to an imported skinned mesh.

	Hand poses and clips store each rotation `q` in the bone's rest frame as Blender has it
	(E, in weapon design axes: Shared.Characters.ArmRest). The Studio importer gives the same
	bone other local axes (A, measured from the Bone.CFrame chain). Both describe the same
	turn of the limb when

	    Bone.Transform = C * q * C^-1      with  C = A^-1 * E

	because the limb's design-space turn is E * q * E^-1 on the Blender side and
	A * Transform * A^-1 on the Roblox side (the parent's turn multiplies both from the left).
	With equal frames C is the identity and the rotation is used as it is.
]]

local BoneFrames = {}

function BoneFrames.quat(q: { number }): CFrame
	return CFrame.new(0, 0, 0, q[1], q[2], q[3], q[4])
end

-- C for one bone: `bind` is the imported bone's rest rotation, `rest` the authored one (design axes).
function BoneFrames.conj(bind: CFrame, rest: CFrame): CFrame
	return bind:Inverse() * rest
end

function BoneFrames.remap(conj: CFrame?, rotation: CFrame): CFrame
	if conj then
		return conj * rotation * conj:Inverse()
	end
	return rotation
end

return BoneFrames
