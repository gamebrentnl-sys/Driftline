--[[
	LobbyView (pure)

	What the play panel shows for a given queue situation (spec 11, 6.1). It only reads
	numbers and flags, so the whole state table is a Lune test; the UI just draws the result.

	LobbyView.derive(input) -> {
	  buttonText, buttonKind ("play" | "ready" | "unready" | "cancel" | "enter" | "disabled"),
	  buttonEnabled, cardTitle, cardSub, cardSmall, caption (dimmed hint under the button),
	  spinner (matchmaking animation), modeLocked, showFill
	}
]]

local LobbyView = {}

export type Input = {
	queueState: string, -- Idle | Searching | Starting | InProgress
	queued: boolean,
	ready: boolean,
	isLeader: boolean, -- leader of a lobby squad, or solo
	squadSize: number, -- 1 when solo
	squadReady: number, -- members (not the leader) who are ready
	modeTitle: string,
	modeSub: string,
	modeKind: string, -- "Match" | "Range"
	queueCount: number,
	queueNeeded: number,
	squadsLeft: number,
	since: number, -- server time the group queued
	startsAt: number,
	lockAt: number,
	now: number, -- server time
	fill: boolean,
}

export type View = {
	buttonText: string,
	buttonKind: string,
	buttonEnabled: boolean,
	cardTitle: string,
	cardSub: string,
	cardSmall: string,
	caption: string,
	spinner: boolean,
	modeLocked: boolean,
	showFill: boolean,
}

function LobbyView.clock(seconds: number): string
	seconds = math.max(math.floor(seconds), 0)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

function LobbyView.derive(input: Input): View
	local fillText = if input.fill then "Fill teammates: On" else "No fill"
	local view: View = {
		buttonText = "PLAY",
		buttonKind = "play",
		buttonEnabled = true,
		cardTitle = input.modeTitle,
		cardSub = input.modeSub,
		cardSmall = fillText,
		caption = "",
		spinner = false,
		modeLocked = not input.isLeader,
		showFill = input.modeKind == "Match" and input.isLeader,
	}
	local needed = math.max(input.squadSize - 1, 0)
	local member = not input.isLeader

	if input.queued then
		view.buttonText = "CANCEL"
		view.buttonKind = "cancel"
		view.spinner = true
		view.showFill = false
		if input.queueState == "Starting" then
			view.cardSub = "MATCH STARTING " .. LobbyView.clock(input.startsAt - input.now)
			view.cardSmall = string.format("%d in queue", input.queueCount)
			if input.lockAt > 0 and input.now >= input.lockAt then
				view.buttonText = "DEPLOYING"
				view.buttonKind = "disabled"
				view.buttonEnabled = false
			end
		elseif input.queueState == "InProgress" then
			view.cardSub = "QUEUED FOR NEXT MATCH"
			view.cardSmall = "Match in progress · " .. input.squadsLeft .. " squads left"
		else
			view.cardSub = "MATCHMAKING… " .. LobbyView.clock(input.now - input.since)
			view.cardSmall = string.format("%d in queue · need %d", input.queueCount, input.queueNeeded)
		end
		return view
	end

	if input.modeKind == "Range" then
		view.cardSmall = ""
		if member then
			view.buttonText = if input.ready then "UNREADY" else "READY"
			view.buttonKind = if input.ready then "unready" else "ready"
		else
			view.buttonText = "ENTER"
			view.buttonKind = "enter"
		end
		return view
	end

	if input.queueState == "InProgress" then
		view.cardSub = "Match in progress · " .. input.squadsLeft .. " squads left"
	end
	if member then
		view.buttonText = if input.ready then "UNREADY" else "READY"
		view.buttonKind = if input.ready then "unready" else "ready"
	elseif input.squadReady < needed then
		view.caption = string.format("Waiting for squad %d/%d ready", input.squadReady, needed)
	end
	return view
end

return LobbyView
