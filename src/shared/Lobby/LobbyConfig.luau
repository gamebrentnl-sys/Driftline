--[[
	LobbyConfig

	Every number of the main lobby in one place (spec 11, section 7).
	Server and client both read it; nothing here touches the engine.
]]

local LobbyConfig = {}

-- true = only players who press PLAY go into the match; false = old behaviour (everyone goes).
LobbyConfig.RequireQueue = true
LobbyConfig.StartCountdown = 20 -- seconds from "enough players" to the legend select
LobbyConfig.LockSeconds = 5 -- cancel is refused in the last N seconds of the countdown
LobbyConfig.ToggleLimit = { count = 10, window = 30 } -- Queue / SetReady presses per player

LobbyConfig.DefaultMode = "Trios"

-- Modes shown on the mode card. kind "Match" goes through the queue; "Range" teleports to practice.
LobbyConfig.Modes = {
	{
		id = "Trios",
		title = "TRIOS",
		sub = "Sallow Coast · squads of 3",
		enabled = true,
		kind = "Match",
	},
	{
		id = "ProvingYard",
		title = "PROVING YARD",
		sub = "Firing range · practice",
		enabled = true,
		kind = "Range",
		requiresWorkspaceAttribute = "DriftlineRangeReady",
	},
}

LobbyConfig.Lineup = {
	CentreHeightShare = { 0.66, 0.70 }, -- leaves feet room at 1485x781 with the panel open
	ScreenXPanelOpen = 0.47,
	Fov = 34,
	Pitch = 3,
	SideBack = 2.6,
	SideOut = 4.6,
	SideYaw = 14,
	MissingRigRetry = 2,
	MissingRigTimeout = 3,
}

LobbyConfig.Idle = {
	BreathHz = 0.25,
	BreathDeg = 1.2,
	ShiftHz = 0.08,
	ShiftDeg = 2,
	LookEvery = { 6, 10 },
	LookYaw = 12,
	LookPitch = 5,
	FidgetEvery = { 12, 20 },
}

LobbyConfig.Ui = {
	PanelWidth = 400,
	PlayWidth = 460,
	CardHeight = 176,
	ButtonHeight = 108,
	TabHeight = 72,
	TabMinWidth = 190,
	NarrowWidth = 1100,
	CompactWidth = 760,
	ChatFeed = 5,
	ChatFadeSeconds = 12,
}

LobbyConfig.Voice = { ShowMic = true, SpeakingPulse = false }

LobbyConfig.Keys = {
	TabPrev = Enum.KeyCode.Q,
	TabNext = Enum.KeyCode.E,
	Mode = Enum.KeyCode.V, -- not G: ping owns G
	Panel = Enum.KeyCode.J,
	Play = { Enum.KeyCode.Space },
	Chat = { Enum.KeyCode.Return, Enum.KeyCode.Slash }, -- Slash is also handled by UserInputService (Roblox chat eats it)
	Cancel = Enum.KeyCode.Backspace,
	Gamepad = {
		TabPrev = Enum.KeyCode.ButtonL1,
		TabNext = Enum.KeyCode.ButtonR1,
		Mode = Enum.KeyCode.ButtonY,
		Panel = Enum.KeyCode.DPadRight,
		Play = Enum.KeyCode.ButtonA,
		Cancel = Enum.KeyCode.ButtonB,
	},
}

function LobbyConfig.mode(id: string)
	for _, mode in LobbyConfig.Modes do
		if mode.id == id then
			return mode
		end
	end
	return nil
end

return LobbyConfig
