-- Opt-in, local Studio art review only. Never resolve a review import in a released place.
local storage = game:GetService("ReplicatedStorage")
local Study = {}
local parts = {
	"Hair",
	"Skin",
	"FlightLining",
	"Glove",
	"Boot",
	"Eyes",
	"Brows",
	"Lashes",
	"Webbing",
	"Gasket",
	"Hide",
	"Shell",
	"Titanium",
	"Ceramic",
	"Yoke",
	"Optic",
	"RightGuard",
	"LeftGuard",
	"FlightRipstop",
	"FlightYoke",
	"FlightWebbing",
}
local joints = {
	"HumanoidRootPart",
	"LowerTorso",
	"UpperTorso",
	"Head",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}
function Study.complete(source)
	if not source or not source:IsA("Model") then
		return false
	end
	local names, bones = {}, {}
	for _, obj in source:GetDescendants() do
		if obj:IsA("MeshPart") and string.sub(obj.Name, 1, 5) == "Body_" then
			if names[obj.Name] or not obj:FindFirstChildOfClass("SurfaceAppearance") then
				return false
			end
			names[obj.Name] = true
		elseif obj:IsA("Bone") then
			bones[obj.Name] = true
		end
	end
	for _, name in parts do
		if not names["Body_" .. name] then
			return false
		end
	end
	for _, name in joints do
		if not bones[name] then
			return false
		end
	end
	return true
end
function Study.enabled()
	return storage:GetAttribute("KestrelArtReview") == true and game:GetService("RunService"):IsStudio()
end
function Study.source()
	if not Study.enabled() then
		return nil
	end
	local model = storage:FindFirstChild("KestrelStudy")
	if Study.complete(model) then
		return model
	end
	return nil
end
return Study
