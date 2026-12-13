--[[
	StandardBodyService

	Forces every player's character to the standard Driftline body (Shared.Characters.StandardBody):
	body scales fixed at default R15 proportions. Runs on spawn and again when the avatar finished
	loading (the avatar's own scales are applied then). Server only, so a client cannot opt out.
	Dummies are already built from an empty HumanoidDescription and are untouched.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StandardBody = require(ReplicatedStorage.Shared.Characters.StandardBody)

local StandardBodyService = {}

-- Sets every scale NumberValue on the humanoid to the standard. Returns true if anything changed.
function StandardBodyService.enforce(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return false
	end
	local changed = false
	for name, wanted in StandardBody.Scales do
		local value = humanoid:FindFirstChild(name)
		if value and value:IsA("NumberValue") and math.abs(value.Value - wanted) > 1e-4 then
			value.Value = wanted
			changed = true
		end
	end
	return changed
end

function StandardBodyService.start()
	local function onPlayer(player: Player)
		local function onCharacter(character: Model)
			character:WaitForChild("Humanoid", 10)
			StandardBodyService.enforce(character)
		end
		player.CharacterAdded:Connect(onCharacter)
		-- The avatar's own scales land with the appearance; set the standard again afterwards.
		player.CharacterAppearanceLoaded:Connect(function(character)
			StandardBodyService.enforce(character)
		end)
		if player.Character then
			task.spawn(onCharacter, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return StandardBodyService
