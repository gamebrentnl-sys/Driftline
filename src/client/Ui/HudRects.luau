--[[
	HudRects

	The live layout every HUD module reads its rectangle from (spec 7.1):
	HudLayout.compute over the current canvas, safe area, preset and a shared
	LayoutState. Recomputed only when the viewport, scale, top bar or state
	changes, never per frame.

	  local rect = HudRects.get("WeaponCard")           -- { x, y, w, h } canvas px
	  HudRects.setState({ inMatch = true, squadCount = 2 })
	  HudRects.Changed:Connect(function() ... end)       -- re-place your elements

	Modules own their own LayoutState keys (U3: squadCount; U4: hasConsumables,
	hasOrdnance; U5: inMatch, mapShown, skydiving; DropPanel: dropRows; DownedHud:
	downed; DebugControls: debugHint); setState merges.
]]

local HudLayout = require(game:GetService("ReplicatedStorage").Shared.Ui.HudLayout)
local SafeArea = require(script.Parent.SafeArea)
local UiScale = require(script.Parent.UiScale)

local HudRects = {}

local changedEvent = Instance.new("BindableEvent")
HudRects.Changed = changedEvent.Event

-- Pass as a value to setState to clear a key (a nil in a table is just a missing key).
HudRects.Nil = table.freeze({})

local state: HudLayout.LayoutState = {}
local cache: { [string]: HudLayout.Rect }? = nil
local started = false

local function invalidate()
	cache = nil
	changedEvent:Fire()
end

local function start()
	if started then
		return
	end
	started = true
	SafeArea.start()
	UiScale.Changed:Connect(invalidate)
	SafeArea.Changed:Connect(invalidate)
end

function HudRects.all(): { [string]: HudLayout.Rect }
	start()
	if not cache then
		cache = HudLayout.compute(UiScale.canvas(), SafeArea.get(), UiScale.preset(), state)
	end
	return cache :: { [string]: HudLayout.Rect }
end

-- A rect, or nil if the element is not part of the layout in the current state.
function HudRects.get(id: string): HudLayout.Rect?
	return HudRects.all()[id]
end

function HudRects.setState(patch: { [string]: any })
	local changed = false
	for key, value in patch do
		if value == HudRects.Nil then
			value = nil
		end
		if (state :: any)[key] ~= value then
			(state :: any)[key] = value
			changed = true
		end
	end
	if changed then
		start()
		invalidate()
	end
end

function HudRects.state(): HudLayout.LayoutState
	return state
end

-- Places a GuiObject at a rect (top-left anchored) and sizes it.
function HudRects.place(object: GuiObject, rect: HudLayout.Rect)
	object.AnchorPoint = Vector2.zero
	object.Position = UDim2.fromOffset(rect.x, rect.y)
	object.Size = UDim2.fromOffset(rect.w, rect.h)
end

return HudRects
