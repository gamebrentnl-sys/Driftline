--[[
	ChatLine

	A one-line chat for the lobby (spec 11, 6.5): a "Say something..." box at the bottom and a feed of
	the last few messages above it that fades after a while. Uses TextChatService; while the lobby
	is open Roblox's own chat window and input bar are switched off and restored on close.

	  local chat = ChatLine.new(parent)
	  chat:layout(rect)          -- rect = LobbyLayout.chat (zero size = hidden)
	  chat:setOpen(true)         -- hides Roblox's chat window, starts the feed
	  chat:focus()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Brand = require(ReplicatedStorage.Shared.Brand.Brand)
local LobbyConfig = require(ReplicatedStorage.Shared.Lobby.LobbyConfig)
local LobbyStyle = require(script.Parent.LobbyStyle)

local Color = LobbyStyle.Color
local Type = LobbyStyle.Type

-- PrefixText arrives as rich text ("<font ...>name:</font>"); the message body is plain text and
-- must be escaped before it is shown with RichText on.
local function formatMessage(body: string, prefix: string): string
	local safe = string.gsub(body, "&", "&amp;")
	safe = string.gsub(safe, "<", "&lt;")
	safe = string.gsub(safe, ">", "&gt;")
	return prefix .. " " .. safe
end

local ChatLine = {}
ChatLine.__index = ChatLine

local MAX_LENGTH = 200

function ChatLine.new(parent: Instance)
	local self = setmetatable({}, ChatLine)
	self._messages = {} :: { { text: string, at: number } }
	self._open = false
	self._canChat = true
	self._saved = {} :: { [Instance]: boolean }

	local frame = Brand.frame(parent, "ChatLine", { BackgroundTransparency = 1 })
	self.frame = frame
	self._feed = Brand.frame(frame, "Feed", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromOffset(0, -8),
		Size = UDim2.new(1, 0, 0, LobbyConfig.Ui.ChatFeed * 24),
	})
	local feedList = Brand.list(self._feed, 0)
	feedList.VerticalAlignment = Enum.VerticalAlignment.Bottom
	local bar = LobbyStyle.plate(frame, "Bar", 0.4)
	bar.Size = UDim2.fromScale(1, 1)
	local box = Instance.new("TextBox")
	box.Name = "Box"
	box.BackgroundTransparency = 1
	box.ClearTextOnFocus = false
	box.FontFace = LobbyStyle.Font.Body
	box.TextSize = Type.Body
	box.TextColor3 = Color.TextPrimary
	box.PlaceholderText = if game:GetService("UserInputService").KeyboardEnabled
		then "Chat   /   Press Enter"
		else "Chat"
	box.PlaceholderColor3 = Color.TextSecondary
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Text = ""
	box.Position = UDim2.fromOffset(14, 0)
	box.Size = UDim2.new(1, -28, 1, 0)
	box.Parent = bar
	box.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			self:_send(box.Text)
		end
		box.Text = ""
	end)
	self._box = box

	-- Feed from TextChatService.
	pcall(function()
		TextChatService.MessageReceived:Connect(function(message)
			if self._open then
				self:_add(formatMessage(message.Text or "", message.PrefixText or ""))
			end
		end)
	end)
	task.spawn(function()
		local ok, can = pcall(function()
			return TextChatService:CanUserChatAsync(Players.LocalPlayer.UserId)
		end)
		self._canChat = not ok or can == true
		self:_updateVisible()
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			self:_fade()
		end
	end)
	return self
end

function ChatLine:_send(text: string)
	text = string.sub(text, 1, MAX_LENGTH)
	if string.match(text, "^%s*$") then
		return
	end
	pcall(function()
		local channels = TextChatService:FindFirstChild("TextChannels")
		local general = channels and channels:FindFirstChild("RBXGeneral")
		if general then
			local channel: any = general
			channel:SendAsync(text)
		end
	end)
end

function ChatLine:_add(text: string)
	table.insert(self._messages, { text = text, at = os.clock() })
	while #self._messages > LobbyConfig.Ui.ChatFeed do
		table.remove(self._messages, 1)
	end
	self:_redraw()
end

function ChatLine:_fade()
	local keep = {}
	for _, message in self._messages do
		if os.clock() - message.at < LobbyConfig.Ui.ChatFadeSeconds then
			table.insert(keep, message)
		end
	end
	if #keep ~= #self._messages then
		self._messages = keep
		self:_redraw()
	end
end

function ChatLine:_redraw()
	for _, child in self._feed:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	for index, message in self._messages do
		Brand.text(
			self._feed,
			"Message",
			message.text,
			LobbyStyle.Font.Body,
			Type.BodySmall,
			Color.TextPrimary,
			{
				Size = UDim2.new(1, 0, 0, 24),
				LayoutOrder = index,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextStrokeTransparency = 0.5,
				RichText = true,
			}
		)
	end
end

function ChatLine:_updateVisible()
	self.frame.Visible = self._canChat and self._rectVisible == true
end

function ChatLine:layout(rect: any)
	self._rectVisible = rect.w > 0
	LobbyStyle.place(self.frame, rect)
	self:_updateVisible()
end

function ChatLine:setVisible(on: boolean)
	self._wanted = on
	self.frame.Visible = on and self._canChat and self._rectVisible == true
end

function ChatLine:focus()
	if self.frame.Visible then
		task.defer(function()
			self._box:CaptureFocus()
			self._box.Text = ""
		end)
	end
end

-- Roblox's own chat window and input bar are hidden while the lobby is open.
function ChatLine:setOpen(on: boolean)
	if on == self._open then
		return
	end
	self._open = on
	for _, className in { "ChatWindowConfiguration", "ChatInputBarConfiguration" } do
		pcall(function()
			local config: any = TextChatService:FindFirstChildOfClass(className)
			if config then
				if on then
					self._saved[config] = config.Enabled
					config.Enabled = false
				else
					config.Enabled = self._saved[config] ~= false
				end
			end
		end)
	end
	if not on then
		self._messages = {}
		self:_redraw()
		self._box:ReleaseFocus()
	end
end

return ChatLine
