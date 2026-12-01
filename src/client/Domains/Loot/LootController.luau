--!strict
-- Loot no chão, só do dono (o servidor manda `LootDropped` apenas para ele).
--   • cada drop clona `ReplicatedStorage.Assets.Loot.GroundItem` (feito no Studio): a peça fica
--     no chão e o BillboardGui `Billboard` (com o botão `Label`) vai para a PlayerGui, onde é
--     clicável; a cor por raridade vem de `ReplicatedStorage.Config.Loot`;
--   • o rótulo só aparece perto (LABEL_RADIUS);
--   • clicar/tocar no rótulo anda até o item (AutoWalk) e pede `PickupLoot` ao chegar; o
--     servidor decide (dono, distância, espaço) e responde `LootRemoved` ou `PickupRejected`.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local ItemBases = require(ReplicatedStorage.Shared.Domains.Items.Data.ItemBases)
local PickupRules = require(ReplicatedStorage.Shared.Domains.Loot.PickupRules)

local LootController = {
	name = "LootController",
	-- Attributes de ReplicatedStorage.Config.Loot (o StudioAssets.spec confere).
	SPEC = table.freeze({
		NormalColor = { default = Color3.fromRGB(235, 235, 235) },
		MagicColor = { default = Color3.fromRGB(90, 150, 255) },
		RareColor = { default = Color3.fromRGB(255, 215, 70) },
		MessageDuration = { default = 2.5, min = 0.1 },
		LabelRefresh = { default = 0.2, min = 0.02 }, -- s entre as checagens de distância
	} :: Attributes.Spec),
	BILLBOARD_NAME = "Billboard",
	LABEL_NAME = "Label",
	MESSAGE_GUI = "LootMessage",
	MESSAGE_LABEL = "Message",
}

type AutoWalk = typeof(require(script.Parent.Parent.Movement.AutoWalk))

type Ground = {
	part: BasePart,
	billboard: BillboardGui,
	position: Vector3,
}

local ctx: Lifecycle.Context
local autoWalk: AutoWalk
local template: Instance
local settings: { [string]: any }
local ground: { [number]: Ground } = {}
local walkingTo: number? = nil
local folder: Folder
local messageLabel: TextLabel?
local messageToken = 0
local refreshCarry = 0

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function showMessage(text: string)
	local label = messageLabel
	if not label then
		return
	end
	messageToken += 1
	local token = messageToken
	label.Text = text
	label.Visible = true
	task.delay(settings.MessageDuration, function()
		if token == messageToken then
			label.Visible = false
		end
	end)
end

local function remove(dropId: number)
	local entry = ground[dropId]
	if not entry then
		return
	end
	ground[dropId] = nil
	entry.billboard:Destroy()
	entry.part:Destroy()
	if walkingTo == dropId then
		walkingTo = nil
		autoWalk.cancel()
	end
end

local function pickup(dropId: number)
	if walkingTo == dropId then
		walkingTo = nil
	end
	ctx.net.fireServer(Remotes.events.PickupLoot, { dropId = dropId })
end

local function onLabelClicked(dropId: number)
	local entry = ground[dropId]
	if not entry then
		return
	end
	walkingTo = dropId
	autoWalk.walkTo(entry.position, Constants.PICKUP_RADIUS * 0.8, function()
		pickup(dropId)
	end)
end

local function rarityColor(rarity: string): Color3
	local color = settings[rarity .. "Color"]
	return if typeof(color) == "Color3" then color else settings.NormalColor
end

local function spawnDrop(drop: Remotes.GroundDrop)
	if ground[drop.dropId] then
		return
	end
	local part = template:Clone()
	if not part:IsA("BasePart") then
		warn("[LootController] GroundItem precisa ser uma BasePart")
		part:Destroy()
		return
	end
	local billboard = part:FindFirstChild(LootController.BILLBOARD_NAME)
	if not billboard or not billboard:IsA("BillboardGui") then
		warn("[LootController] GroundItem sem BillboardGui 'Billboard'")
		part:Destroy()
		return
	end
	local color = rarityColor(drop.item.rarity)
	part.Color = color
	part.Position = drop.position + Vector3.new(0, part.Size.Y / 2 + 0.2, 0)
	part.Parent = folder

	-- Fora da peça: BillboardGui só é clicável na PlayerGui.
	billboard.Adornee = part
	billboard.Enabled = false
	billboard.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local label = billboard:FindFirstChild(LootController.LABEL_NAME)
	if label and label:IsA("TextButton") then
		local base = ItemBases[drop.item.baseId]
		label.Text = if base then Strings.get(base.displayNameKey) else drop.item.baseId
		label.TextColor3 = color
		local dropId = drop.dropId
		label.Activated:Connect(function()
			onLabelClicked(dropId)
		end)
	else
		warn("[LootController] Billboard sem TextButton 'Label'")
	end
	ground[drop.dropId] = { part = part, billboard = billboard, position = drop.position }
end

local function refreshLabels(dt: number)
	refreshCarry += dt
	if refreshCarry < settings.LabelRefresh then
		return
	end
	refreshCarry = 0
	local position = rootPosition()
	for _, entry in ground do
		entry.billboard.Enabled = position ~= nil
			and PickupRules.labelVisible(position, entry.position, Constants.LABEL_RADIUS)
	end
end

function LootController:init(context: Lifecycle.Context)
	ctx = context
	ctx.net.onClient(Remotes.events.LootDropped, function(payload: Remotes.LootDroppedPayload)
		for _, drop in payload.drops do
			spawnDrop(drop)
		end
	end)
	ctx.net.onClient(Remotes.events.LootRemoved, function(payload: Remotes.LootRemovedPayload)
		for _, dropId in payload.dropIds do
			remove(dropId)
		end
	end)
	ctx.net.onClient(Remotes.events.PickupRejected, function(payload: Remotes.PickupRejectedPayload)
		showMessage(Strings.get("loot.error." .. payload.code))
		if payload.code == "Unknown" then
			remove(payload.dropId)
		end
	end)
end

function LootController:start()
	autoWalk = ctx.get("AutoWalk")
	local assets = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Loot")
	template = assets:WaitForChild("GroundItem")
	settings = Attributes.read(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Loot"), LootController.SPEC)

	-- Pasta vazia de organização (exceção da §16): onde as peças dos drops ficam no Workspace.
	folder = Instance.new("Folder")
	folder.Name = "GroundLoot"
	folder.Parent = workspace

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = playerGui:WaitForChild(LootController.MESSAGE_GUI, 10)
	local label = gui and gui:FindFirstChild(LootController.MESSAGE_LABEL)
	if label and label:IsA("TextLabel") then
		messageLabel = label
		label.Visible = false
	else
		warn("[LootController] StarterGui.LootMessage.Message não encontrado")
	end

	RunService.Heartbeat:Connect(refreshLabels)
end

return LootController
