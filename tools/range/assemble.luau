-- Build from Rojo. Bring over only the saved place's art library.
local fs = require("@lune/fs")
local r = require("@lune/roblox")
local args = require("@lune/process").args
local fresh = r.deserializePlace(fs.readFile(args[1]))
local disk = r.deserializePlace(fs.readFile(args[2]))
local library = disk.ReplicatedStorage.DriftlineAssets
assert(
	library and not fresh.ReplicatedStorage:FindFirstChild("DriftlineAssets"),
	"Missing or duplicate library"
)
for _, obj in library:GetDescendants() do
	assert(not obj:IsA("LuaSourceContainer"), "Unexpected script in art library")
end
library:Clone().Parent = fresh.ReplicatedStorage
for _, variant in disk.MaterialService:GetChildren() do
	if variant:IsA("MaterialVariant") then
		variant:Clone().Parent = fresh:GetService("MaterialService")
	end
end
if args[4] == "art-review" then
	fresh.ReplicatedStorage:SetAttribute("KestrelArtReview", true)
end
if args[4] == "qa" then
	local probe = r.Instance.new("LocalScript")
	probe.Name = "PracticeProbe"
	probe.Source = fs.readFile("tools/range/probe.luau")
	probe.Parent = fresh.StarterPlayer.StarterPlayerScripts
end
local binary = r.serializePlace(fresh)
local check = r.deserializePlace(binary)
assert(
	#check.ReplicatedStorage.DriftlineAssets:GetDescendants() == #library:GetDescendants(),
	"Art count mismatch"
)
assert(args[3] ~= args[2] and args[3] ~= args[1], "Choose a new output")
fs.writeFile(args[3], binary)
