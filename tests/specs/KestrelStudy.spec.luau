local r = require("@lune/roblox")
return function(t, place)
	local Study = place.require(place.find("ReplicatedStorage.Shared.Characters.KestrelStudy"))
	t.test("Incomplete character studies cannot replace the skinned body", function()
		local source = r.Instance.new("Model")
		t.ok(not Study.complete(source))
		local last
		for key in
			string.gmatch(
				"Hair Skin FlightLining Glove Boot Eyes Brows Lashes Webbing Gasket Hide Shell Titanium Ceramic Yoke Optic RightGuard LeftGuard FlightRipstop FlightYoke FlightWebbing",
				"%w+"
			)
		do
			local mesh = r.Instance.new("MeshPart")
			mesh.Name = "Body_" .. key
			mesh.Parent = source
			last = r.Instance.new("SurfaceAppearance")
			last.Parent = mesh
		end
		t.ok(not Study.complete(source))
		for key in
			string.gmatch(
				"HumanoidRootPart LowerTorso UpperTorso Head LeftUpperArm LeftLowerArm LeftHand RightUpperArm RightLowerArm RightHand LeftUpperLeg LeftLowerLeg LeftFoot RightUpperLeg RightLowerLeg RightFoot",
				"%w+"
			)
		do
			local bone = r.Instance.new("Bone")
			bone.Name = key
			bone.Parent = source.Body_Skin
		end
		t.ok(Study.complete(source))
		last:Destroy()
		t.ok(not Study.complete(source))
	end)
end
