--[[
	HangarLayout

	Where the main menu's operations hangar sits and the named points inside
	it, shared by the server (which builds it) and the client (which films it).

	The hangar is far from everything else (no other area is built near
	(-6000, 400, -6000)). Local space: the hero platform's top centre is the
	origin, +Y up, the camera side is +Z and the big window looks out to -Z
	over the research and defence facility below.
]]

local HangarLayout = {}

HangarLayout.FolderName = "DriftlineMenuHangar"
HangarLayout.Origin = CFrame.new(-6000, 400, -6000)

-- Hall size: x from -W/2 to W/2, z from Back to Front, floor at y = 0.
HangarLayout.Width = 96
HangarLayout.Back = -42
HangarLayout.Front = 34
HangarLayout.Height = 36
HangarLayout.PlatformHeight = 1.2 -- the hero platform's top is at y = 0; the hall floor is below it
HangarLayout.Floor = -1.2

-- Points in local space.
HangarLayout.Points = {
	Hero = Vector3.new(0, 0, 0), -- feet of the presented hero
	HeroFocus = Vector3.new(0, 2.9, 0), -- roughly chest height of a default avatar
	Weapon = Vector3.new(15, 3.6, 4), -- centre of the inspected weapon
	Lineup = { Vector3.new(-4.2, 0, 0.8), Vector3.new(0, 0, 0), Vector3.new(4.2, 0, 0.8) },
	-- The main lobby's squad lineup (spec 11): you stand centre, mates left and right and a
	-- little further back, turned slightly toward the camera.
	LobbySlots = {
		Centre = Vector3.new(0, 0, 1.2),
		Left = Vector3.new(-4.6, 0, -1.4),
		Right = Vector3.new(4.6, 0, -1.4),
	},
	LobbyFocus = Vector3.new(0, 2.7, 0),
}

-- Yaw (degrees) of each lobby slot, toward the camera (positive = turned toward the right).
HangarLayout.LobbyYaw = { Centre = 0, Left = 14, Right = -14 }

-- Name of the model that holds the lobby lights and pedestals (inside the hangar model).
HangarLayout.LobbyRigName = "LobbyRig"

-- Tag on hangar parts the client animates while the menu is open.
-- Attributes: Motion = "Spin" | "Slide" | "Pulse", Axis (Vector3), Speed (number),
-- Range (number, studs for Slide), Period (seconds for Slide/Pulse).
HangarLayout.MotionTag = "DriftlineMenuMotion"
-- Tag on SurfaceGui screens the client fills with live server info.
HangarLayout.ScreenTag = "DriftlineMenuScreen"

function HangarLayout.world(localPoint: Vector3): Vector3
	return HangarLayout.Origin:PointToWorldSpace(localPoint)
end

function HangarLayout.worldCFrame(localCFrame: CFrame): CFrame
	return HangarLayout.Origin * localCFrame
end

return HangarLayout
