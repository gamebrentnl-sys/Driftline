--[[
	Traversal (client): ziplines and storm-watch balloons.
	Starts ZiplineRider (grab prompt, riding, exits) and bobs the balloon
	envelopes. The movement controller talks to ZiplineRider directly.
	docs/specs/map/p0b-traversal.md, docs/TRAVERSAL.md.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local TraversalConfig = require(ReplicatedStorage.Shared.Traversal.TraversalConfig)
local ZiplineRider = require(script.Parent.ZiplineRider)

local BOB_TAG = "DriftlineBalloonBob"
local BOB_HEIGHT = 2 -- studs up and down
local BOB_PERIOD = 6 -- seconds for a full up-and-down

local remote = ReplicatedStorage:WaitForChild(TraversalConfig.Names.Remote, 60)
if remote and remote:IsA("RemoteEvent") then
	ZiplineRider.start(Players.LocalPlayer, remote)
else
	warn("[Traversal] TraversalRequest remote missing; ziplines are off")
end

-- Envelope bob: a slow client-side tween (anchored parts, local only).
local bobbing: { [Instance]: Tween } = {}

local function startBob(part: Instance)
	if not part:IsA("BasePart") or bobbing[part] then
		return
	end
	local base = part.CFrame
	local info = TweenInfo.new(BOB_PERIOD / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	part.CFrame = base * CFrame.new(0, -BOB_HEIGHT, 0)
	local tween = TweenService:Create(part, info, { CFrame = base * CFrame.new(0, BOB_HEIGHT, 0) })
	bobbing[part] = tween
	tween:Play()
end

local function stopBob(part: Instance)
	local tween = bobbing[part]
	if tween then
		tween:Cancel()
		bobbing[part] = nil
	end
end

for _, part in CollectionService:GetTagged(BOB_TAG) do
	startBob(part)
end
CollectionService:GetInstanceAddedSignal(BOB_TAG):Connect(startBob)
CollectionService:GetInstanceRemovedSignal(BOB_TAG):Connect(stopBob)
