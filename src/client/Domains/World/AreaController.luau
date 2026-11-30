--!strict
-- Lado do cliente da luta do chefe (AreaService/AreaRules no servidor):
--   • portão de mão única: Workspace.<AreaId>.BossGate fica sólido SÓ neste cliente quando o
--     jogador local é participante (a física do personagem é do cliente); durante a luta o portão
--     muda de transparência para todos (Attributes LockedTransparency/OpenTransparency, §16);
--   • faixa de vitória: StarterGui.Banner (Label com Attribute StringKey) por `Duration` s.
-- O servidor garante a regra de qualquer jeito (participante fora da arena volta para dentro).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local AreaRules = require(ReplicatedStorage.Shared.Domains.World.AreaRules)

local AreaController = {
	name = "AreaController",
	GATE_NAME = "BossGate",
	BANNER_NAME = "Banner",
	BANNER_LABEL = "Label",
	GATE_SPEC = table.freeze({
		LockedTransparency = { default = 0.2, min = 0, max = 1 },
		OpenTransparency = { default = 0.8, min = 0, max = 1 },
	} :: Attributes.Spec),
	BANNER_SPEC = table.freeze({
		Duration = { default = 4, min = 0.5, max = 30 },
	} :: Attributes.Spec),
	LABEL_SPEC = table.freeze({
		StringKey = { default = "area.victory" },
	} :: Attributes.Spec),
}

local net: NetModule.Net
local player = Players.LocalPlayer
-- Último estado de cada área (o portão pode chegar depois, por streaming).
local latest: { [string]: Remotes.BossFightPayload } = {}
local bannerToken = 0

local function applyGate(gate: BasePart, payload: Remotes.BossFightPayload)
	local values = Attributes.read(gate, AreaController.GATE_SPEC)
	local locked, solid = AreaRules.gateFor(payload.phase, payload.participants, player.UserId)
	gate.CanCollide = solid
	gate.Transparency = if locked then values.LockedTransparency else values.OpenTransparency
end

local function gateOf(areaId: string): BasePart?
	local folder = workspace:FindFirstChild(areaId)
	local gate = folder and folder:FindFirstChild(AreaController.GATE_NAME)
	return if gate and gate:IsA("BasePart") then gate else nil
end

-- Com streaming, o portão pode chegar depois (ou sair e voltar como Instance nova): aplica o
-- estado mais recente sempre que ele aparece.
local watched: { [string]: boolean } = {}
local function watchArea(areaId: string)
	if watched[areaId] then
		return
	end
	watched[areaId] = true
	task.spawn(function()
		local folder = workspace:WaitForChild(areaId)
		folder.ChildAdded:Connect(function(child: Instance)
			local payload = latest[areaId]
			if child.Name == AreaController.GATE_NAME and child:IsA("BasePart") and payload then
				applyGate(child, payload)
			end
		end)
		local gate, payload = gateOf(areaId), latest[areaId]
		if gate and payload then
			applyGate(gate, payload)
		end
	end)
end

local function showBanner()
	local gui = player:WaitForChild("PlayerGui"):FindFirstChild(AreaController.BANNER_NAME)
	if not gui or not gui:IsA("ScreenGui") then
		return
	end
	local label = gui:FindFirstChild(AreaController.BANNER_LABEL, true)
	if label and label:IsA("TextLabel") then
		label.Text = Strings.get(Attributes.read(label, AreaController.LABEL_SPEC).StringKey)
	end
	bannerToken += 1
	local token = bannerToken
	gui.Enabled = true
	task.delay(Attributes.read(gui, AreaController.BANNER_SPEC).Duration, function()
		if token == bannerToken then
			gui.Enabled = false
		end
	end)
end

local function onBossFight(payload: Remotes.BossFightPayload)
	local previous = latest[payload.areaId]
	latest[payload.areaId] = payload
	watchArea(payload.areaId)
	local gate = gateOf(payload.areaId)
	if gate then
		applyGate(gate, payload)
	end
	if payload.phase == "BossDefeated" and (not previous or previous.phase ~= "BossDefeated") then
		showBanner()
	end
end

function AreaController:init(ctx: Lifecycle.Context)
	net = ctx.net
end

function AreaController:start()
	net.onClient(Remotes.events.BossFight, onBossFight)
end

return AreaController
