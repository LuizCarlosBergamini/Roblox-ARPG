--!strict
-- Lado do cliente da luta do chefe (AreaService/AreaRules no servidor):
--   • portão de mão única: Workspace.<AreaId>.BossGate fica sólido SÓ neste cliente quando o
--     jogador local é participante (a física do personagem é do cliente); durante a luta o portão
--     muda de transparência para todos (Attributes LockedTransparency/OpenTransparency, §16);
--   • nome da área: StarterGui.AreaBanner por `Duration` s ao ativar o primeiro checkpoint de uma
--     área (RespawnRules.announcesArea);
--   • faixa de vitória: StarterGui.Banner (Label com Attribute StringKey) por `Duration` s;
--   • previsão de acerto: de fora da arena o chefe não leva dano (canHitMonster);
--   • checkpoints (Workspace.<AreaId>.Checkpoints/<Part>): o ativo do jogador local fica com a
--     cor ActiveColor, os outros (de todas as áreas) com InactiveColor (Attributes de cada marcador), só neste cliente.
-- O servidor garante a regra de qualquer jeito (participante fora da arena volta para dentro).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local AreaRules = require(ReplicatedStorage.Shared.Domains.World.AreaRules)
local RespawnRules = require(ReplicatedStorage.Shared.Domains.World.RespawnRules)
local Areas = require(ReplicatedStorage.Shared.Domains.World.Data.Areas)
local MonsterRegistry = require(script.Parent.Parent.Parent.Core.MonsterRegistry)

local AreaController = {
	name = "AreaController",
	GATE_NAME = "BossGate",
	ARENA_NAME = "BossArena",
	CHECKPOINTS_NAME = "Checkpoints",
	BANNER_NAME = "Banner",
	BANNER_LABEL = "Label",
	AREA_BANNER_NAME = "AreaBanner", -- faixa com o nome da área (Label: mesmo nome de BANNER_LABEL)
	AREA_BANNER_SPEC = table.freeze({
		Duration = { default = 3, min = 0.5, max = 30 }, -- tempo total na tela (s)
		FadeTime = { default = 0.4, min = 0, max = 5 }, -- entrada e saída (s)
	} :: Attributes.Spec),
	GATE_SPEC = table.freeze({
		LockedTransparency = { default = 0.2, min = 0, max = 1 },
		OpenTransparency = { default = 0.8, min = 0, max = 1 },
	} :: Attributes.Spec),
	CHECKPOINT_SPEC = table.freeze({
		ActiveColor = { default = Color3.fromRGB(90, 220, 255) },
		InactiveColor = { default = Color3.fromRGB(110, 110, 120) },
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
-- Checkpoint ativo do jogador local (nil = nenhum).
local activeCheckpoint: RespawnRules.ActiveCheckpoint? = nil
local bannerToken = 0
local areaBannerToken = 0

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

local function applyCheckpoint(areaId: string, part: BasePart)
	local values = Attributes.read(part, AreaController.CHECKPOINT_SPEC)
	local active = activeCheckpoint
	local isActive = active ~= nil and active.areaId == areaId and active.checkpointId == part.Name
	part.Color = if isActive then values.ActiveColor else values.InactiveColor
end

local function applyCheckpoints(areaId: string)
	local folder = workspace:FindFirstChild(areaId)
	local checkpoints = folder and folder:FindFirstChild(AreaController.CHECKPOINTS_NAME)
	if not checkpoints then
		return
	end
	for _, part in checkpoints:GetChildren() do
		if part:IsA("BasePart") then
			applyCheckpoint(areaId, part)
		end
	end
end

-- Com streaming, portão e checkpoints podem chegar depois (ou sair e voltar como Instances
-- novas): aplica o estado mais recente sempre que aparecem.
local watched: { [string]: boolean } = {}
local function watchArea(areaId: string)
	if watched[areaId] then
		return
	end
	watched[areaId] = true
	task.spawn(function()
		local folder = workspace:WaitForChild(areaId)
		folder.DescendantAdded:Connect(function(child: Instance)
			if not child:IsA("BasePart") then
				return
			end
			local payload = latest[areaId]
			if child.Name == AreaController.GATE_NAME and child.Parent == folder and payload then
				applyGate(child, payload)
			elseif child.Parent and child.Parent.Name == AreaController.CHECKPOINTS_NAME then
				applyCheckpoint(areaId, child)
			end
		end)
		local gate, payload = gateOf(areaId), latest[areaId]
		if gate and payload then
			applyGate(gate, payload)
		end
		applyCheckpoints(areaId)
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

-- Faixa com o nome da área ao entrar nela: aparece e some com fade, sem bloquear a tela.
local function showAreaName(areaId: string)
	local gui = player:WaitForChild("PlayerGui"):FindFirstChild(AreaController.AREA_BANNER_NAME)
	if not gui or not gui:IsA("ScreenGui") then
		return
	end
	local label = gui:FindFirstChild(AreaController.BANNER_LABEL, true)
	if not label or not label:IsA("TextLabel") then
		return
	end
	local values = Attributes.read(gui, AreaController.AREA_BANNER_SPEC)
	label.Text = Strings.get(`area.{areaId}.name`)
	areaBannerToken += 1
	local token = areaBannerToken
	label.TextTransparency = 1
	gui.Enabled = true
	local fade = math.min(values.FadeTime, values.Duration / 2)
	TweenService:Create(label, TweenInfo.new(fade), { TextTransparency = 0 }):Play()
	task.delay(values.Duration - fade, function()
		if token == areaBannerToken then
			TweenService:Create(label, TweenInfo.new(fade), { TextTransparency = 1 }):Play()
		end
	end)
	task.delay(values.Duration, function()
		if token == areaBannerToken then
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

-- Meu golpe fere este monstro? Só o chefe, visto de fora da arena, não (a mesma regra do servidor).
-- Sem a arena carregada neste cliente, quem diz é o servidor.
function AreaController.canHitMonster(monsterId: number): boolean
	local entry = MonsterRegistry.get(monsterId)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not entry or not root or not root:IsA("BasePart") then
		return true
	end
	for areaId, payload in latest do
		local def = Areas.defs[areaId]
		local boss = def and def.boss
		local folder = workspace:FindFirstChild(areaId)
		local arena = folder and folder:FindFirstChild(AreaController.ARENA_NAME)
		if boss and boss.monsterId == entry.defId and arena and arena:IsA("BasePart") then
			local isParticipant = table.find(payload.participants, player.UserId) ~= nil
			return AreaRules.canDamageBoss(isParticipant, arena.CFrame, arena.Size, root.Position)
		end
	end
	return true
end

local function onCheckpointReached(payload: Remotes.CheckpointReachedPayload)
	local previous = activeCheckpoint
	if RespawnRules.announcesArea(previous, payload) then
		showAreaName(payload.areaId)
	end
	activeCheckpoint = RespawnRules.nextActive(previous, payload)
	watchArea(payload.areaId)
	applyCheckpoints(payload.areaId)
	if previous and previous.areaId ~= payload.areaId then
		applyCheckpoints(previous.areaId)
	end
end

function AreaController:init(ctx: Lifecycle.Context)
	net = ctx.net
end

function AreaController:start()
	net.onClient(Remotes.events.BossFight, onBossFight)
	net.onClient(Remotes.events.CheckpointReached, onCheckpointReached)
end

return AreaController
