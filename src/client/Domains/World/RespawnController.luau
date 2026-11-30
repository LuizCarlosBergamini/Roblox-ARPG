--!strict
-- Tela "Você morreu" (StarterGui.DeathScreen, feita no Studio, §16). O servidor manda as opções
-- (PlayerDied); aqui só aparecem os botões delas (Options/<TextButton com o nome da opção>), e
-- o clique manda a intenção (RespawnRequest). Textos por Attribute StringKey (Strings).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local RespawnRules = require(ReplicatedStorage.Shared.Domains.World.RespawnRules)

local RespawnController = {
	name = "RespawnController",
	GUI_NAME = "DeathScreen",
	TITLE = "Title",
	OPTIONS = "Options", -- pasta/frame com um TextButton por opção (RespawnRules.OPTIONS)
	TEXT_SPEC = table.freeze({
		StringKey = { default = "" },
	} :: Attributes.Spec),
}

local net: NetModule.Net
local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local buttons: { [string]: GuiButton } = {}
local waiting = false

local function localize(instance: Instance)
	if not (instance:IsA("TextLabel") or instance:IsA("TextButton")) then
		return
	end
	local key: string = Attributes.read(instance, RespawnController.TEXT_SPEC).StringKey
	if key == "" then
		return
	end
	-- TextLabel e TextButton têm `Text`, mas não um ancestral comum com ela.
	(instance :: any).Text = Strings.get(key)
end

local function hide()
	waiting = false
	if gui then
		gui.Enabled = false
	end
end

local function onPlayerDied(payload: Remotes.PlayerDiedPayload)
	local screen = gui
	if not screen then
		return
	end
	for option, button in buttons do
		button.Visible = table.find(payload.options, option) ~= nil
	end
	waiting = true
	screen.Enabled = true
end

local function choose(option: string)
	if not waiting then
		return
	end
	hide()
	net.fireServer(Remotes.events.RespawnRequest, { option = option })
end

local function bind(screen: ScreenGui)
	gui = screen
	screen.Enabled = false
	for _, descendant in screen:GetDescendants() do
		localize(descendant)
	end
	local options = screen:FindFirstChild(RespawnController.OPTIONS, true)
	if not options then
		warn(`[RespawnController] {screen:GetFullName()} sem {RespawnController.OPTIONS}`)
		return
	end
	for _, option in RespawnRules.OPTIONS do
		local button = options:FindFirstChild(option)
		if button and button:IsA("GuiButton") then
			buttons[option] = button
			button.Activated:Connect(function()
				choose(option)
			end)
		else
			warn(`[RespawnController] falta o botão {option} em {options:GetFullName()}`)
		end
	end
end

function RespawnController:init(ctx: Lifecycle.Context)
	net = ctx.net
end

function RespawnController:start()
	net.onClient(Remotes.events.PlayerDied, onPlayerDied)
	player.CharacterAdded:Connect(hide)
	task.spawn(function()
		local screen = player:WaitForChild("PlayerGui"):WaitForChild(RespawnController.GUI_NAME)
		if screen:IsA("ScreenGui") then
			bind(screen)
		end
	end)
end

return RespawnController
