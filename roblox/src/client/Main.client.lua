--!strict
-- Client entry: mounts the HUD, the phone (P key / phone button), the game screens and the gloss card,
-- and routes the server's Remotes.Ui messages to them. All game decisions happen on the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local ClientState = require(script.Parent.ClientState)
local GlossCard = require(script.Parent.GlossCard)
local Phone = require(script.Parent.Phone)
local NavBar = require(script.Parent.NavBar)
local Screens = require(script.Parent.Screens)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function screenGui(name: string, order: number): ScreenGui
	local g = Instance.new("ScreenGui")
	g.Name = name
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = false -- keep clear of the Roblox top bar
	g.DisplayOrder = order
	-- Sibling: children always draw above their parent (Global put card text under the card background).
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.Parent = playerGui
	return g
end

local gui = screenGui("TaipeiOrderUI", 10)
local glossGui = screenGui("TaipeiOrderGloss", 900)
GlossCard.mount(glossGui)

local function act(name: string, ...: any): any
	local ok, res = pcall(function(...)
		return Remotes.Act:InvokeServer(name, ...)
	end, ...)
	if not ok then
		warn("[Main] " .. name .. " failed: " .. tostring(res))
		return { ok = false }
	end
	return res
end

local function onWord(seg: any)
	if seg and seg.chars then
		GlossCard.show(seg)
	end
end

Screens.mount(gui, {
	act = act,
	onWord = onWord,
	closePhone = function()
		Phone.close()
	end,
	hideGloss = GlossCard.hide,
})
Phone.mount(gui, { act = act, onWord = onWord })
local navBar = NavBar.mount(gui, onWord, function()
	return Phone.isOpen() or Screens.isModal()
end)

-- ---------- phone toggle: on-screen button + P key (Input Action System) ----------
local function togglePhone()
	if Screens.isModal() then
		return
	end
	GlossCard.hide()
	Phone.toggle()
	navBar.refresh()
end

local phoneBtn = Instance.new("TextButton")
phoneBtn.Name = "PhoneButton"
phoneBtn.AnchorPoint = Vector2.new(1, 1)
phoneBtn.Position = UDim2.new(1, -16, 1, -16)
phoneBtn.Size = UDim2.fromOffset(64, 64)
phoneBtn.BackgroundColor3 = Ui.C.accent
phoneBtn.Font = Enum.Font.GothamBold
phoneBtn.TextSize = 13
phoneBtn.TextColor3 = Color3.new(1, 1, 1)
phoneBtn.Text = "飯到了\n(P)"
Ui.corner(phoneBtn, 18)
Ui.stroke(phoneBtn, Color3.new(1, 1, 1), 2)
phoneBtn.Activated:Connect(togglePhone)
phoneBtn.Parent = gui

-- the app's name stays English until its characters are taught (docs/PROGRESSION.md)
local function keyLabel()
	local pref = UserInputService.PreferredInput
	local name = if ClientState.stage() >= 5 then "飯到了" else "Phone"
	phoneBtn.Text = if pref == Enum.PreferredInput.KeyboardAndMouse then name .. "\n(P)" elseif pref == Enum.PreferredInput.Gamepad then name .. "\n(Y)" else name
end
ClientState.onChanged(keyLabel)
pcall(function()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(keyLabel)
	keyLabel()
end)

local bound = pcall(function()
	local ctx = Instance.new("InputContext")
	ctx.Name = "TaipeiOrderContext"
	local action = Instance.new("InputAction")
	action.Name = "TogglePhone"
	local kb = Instance.new("InputBinding")
	kb.Name = "Keyboard"
	kb.KeyCode = Enum.KeyCode.P
	kb.Parent = action
	local pad = Instance.new("InputBinding")
	pad.Name = "Gamepad"
	pad.KeyCode = Enum.KeyCode.ButtonY
	pad.Parent = action
	action.Parent = ctx
	ctx.Parent = player:WaitForChild("PlayerScripts")
	action.Pressed:Connect(function()
		if UserInputService:GetFocusedTextBox() then
			return
		end
		togglePhone()
	end)
end)
if not bound then
	-- older clients without the Input Action System
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and (input.KeyCode == Enum.KeyCode.P or input.KeyCode == Enum.KeyCode.ButtonY) then
			togglePhone()
		end
	end)
end

-- ---------- server -> client screens ----------
Remotes.Ui.OnClientEvent:Connect(function(kind: string, data: any)
	if kind == "toast" then
		Screens.toast(data.segs, data.en, data.kind)
	elseif kind == "kiosk" then
		Screens.kiosk(data)
	elseif kind == "intercom" then
		Screens.intercom(data)
	elseif kind == "center" then
		Screens.center(data)
	elseif kind == "confirmSleep" then
		Screens.confirmSleep(data)
	elseif kind == "phone" then
		if not Screens.isModal() then
			Phone.open(data.app)
			navBar.refresh()
		end
	end
end)

ClientState.refresh()
local function hint()
	Screens.toast(nil, "Press P (or tap Phone) to open your phone and take an order.", "ok")
end
if ClientState.loaded and ClientState.profile.placement == nil then
	Screens.placement(hint) -- first run: 30-second placement, then the first job
else
	task.delay(2, hint)
end
