--[[
	ReferenceRig

	The reference R15 rig (block body, scale 1) that character meshes are built
	against in tools/blender/build_<hero>_character.py. Positions are part
	centres relative to the HumanoidRootPart centre, in studs, in rest pose
	(X right, Y up, -Z forward). Keep in sync with REF in the Blender scripts.

	At runtime each mesh is welded to the matching body part and scaled per axis
	by actualPart.Size / reference size, so the look follows the player's real
	body proportions while the body parts themselves (and therefore hitboxes,
	collisions and animations) stay exactly as they are.
]]

export type PartRef = { center: Vector3, size: Vector3 }

local ReferenceRig: { [string]: PartRef } = {
	LowerTorso = { center = Vector3.new(0, -0.4, 0), size = Vector3.new(2, 0.4, 1) },
	UpperTorso = { center = Vector3.new(0, 0.6, 0), size = Vector3.new(2, 1.6, 1) },
	Head = { center = Vector3.new(0, 2.0, 0), size = Vector3.new(1.2, 1.2, 1.2) },
	RightUpperArm = { center = Vector3.new(1.5, 0.815, 0), size = Vector3.new(1, 1.17, 1) },
	RightLowerArm = { center = Vector3.new(1.5, -0.295, 0), size = Vector3.new(1, 1.05, 1) },
	RightHand = { center = Vector3.new(1.5, -0.97, 0), size = Vector3.new(1, 0.3, 1) },
	LeftUpperArm = { center = Vector3.new(-1.5, 0.815, 0), size = Vector3.new(1, 1.17, 1) },
	LeftLowerArm = { center = Vector3.new(-1.5, -0.295, 0), size = Vector3.new(1, 1.05, 1) },
	LeftHand = { center = Vector3.new(-1.5, -0.97, 0), size = Vector3.new(1, 0.3, 1) },
	RightUpperLeg = { center = Vector3.new(0.5, -1.21, 0), size = Vector3.new(1, 1.22, 1) },
	RightLowerLeg = { center = Vector3.new(0.5, -2.415, 0), size = Vector3.new(1, 1.19, 1) },
	RightFoot = { center = Vector3.new(0.5, -3.16, 0), size = Vector3.new(1, 0.3, 1) },
	LeftUpperLeg = { center = Vector3.new(-0.5, -1.21, 0), size = Vector3.new(1, 1.22, 1) },
	LeftLowerLeg = { center = Vector3.new(-0.5, -2.415, 0), size = Vector3.new(1, 1.19, 1) },
	LeftFoot = { center = Vector3.new(-0.5, -3.16, 0), size = Vector3.new(1, 0.3, 1) },
}

return ReferenceRig
