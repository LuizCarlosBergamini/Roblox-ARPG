--!strict
-- Loot no chão, só do dono (o servidor manda `LootDropped` apenas para ele).
--   • cada drop clona `ReplicatedStorage.Assets.Loot.GroundItem` (feito no Studio): a peça fica
--     no chão e o BillboardGui `Billboard` (com o botão `Label`) vai para a PlayerGui, onde é
--     clicável; a cor por raridade vem de `ReplicatedStorage.Config.Loot`;
--   • o rótulo só aparece perto (LABEL_RADIUS);
--   • clicar/tocar no rótulo anda até o item (AutoWalk) e pede `PickupLoot` ao chegar; o
--     servidor decide (dono, distância, espaço) e responde `LootRemoved` ou `PickupRejected`;
--   • shards de affix clonam `Assets.Loot.GroundShard` e são coletados sozinhos ao passar perto
--     (PICKUP_RADIUS, `PickupRules.autoCollectIds`, 1 pedido a cada AUTO_PICKUP_INTERVAL s);
--     vão para os materiais, nunca ocupam célula; cada coleta entra numa lista pequena à
--     esquerda (`LootMessage.PickupFeed`, linhas clonadas do `Template`), não no aviso central;
--     o mesmo affix vira uma linha só com a soma (PickupFeed).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local ItemBases = require(ReplicatedStorage.Shared.Domains.Items.Data.ItemBases)
local ItemText = require(ReplicatedStorage.Shared.Domains.Items.ItemText)
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local PickupRules = require(ReplicatedStorage.Shared.Domains.Loot.PickupRules)
local PickupFeed = require(script.Parent.PickupFeed)

local LootController = {
	name = "LootController",
	-- Attributes de ReplicatedStorage.Config.Loot (o StudioAssets.spec confere).
	SPEC = table.freeze({
		NormalColor = { default = Color3.fromRGB(235, 235, 235) },
		MagicColor = { default = Color3.fromRGB(90, 150, 255) },
		RareColor = { default = Color3.fromRGB(255, 215, 70) },
		ShardColor = { default = Color3.fromRGB(170, 110, 255) },
		MessageDuration = { default = 2.5, min = 0.1 },
		LabelRefresh = { default = 0.2, min = 0.02 }, -- s entre as checagens de distância
		PickupFeedMax = { default = 5, min = 1, max = 20 }, -- linhas visíveis na lista de coletas
		PickupFeedDuration = { default = 3, min = 0.1 }, -- s que cada linha fica na tela
	} :: Attributes.Spec),
	BILLBOARD_NAME = "Billboard",
	LABEL_NAME = "Label",
	MESSAGE_GUI = "LootMessage",
	MESSAGE_LABEL = "Message",
	PICKUP_FEED = "PickupFeed",
	FEED_TEMPLATE = "Template",
}

type AutoWalk = typeof(require(script.Parent.Parent.Movement.AutoWalk))

type Ground = {
	part: BasePart,
	billboard: BillboardGui,
	position: Vector3,
	shard: Remotes.GroundShard?,
}

local ctx: Lifecycle.Context
local autoWalk: AutoWalk
local template: Instance
local shardTemplate: Instance?
local settings: { [string]: any }
local ground: { [number]: Ground } = {}
local walkingTo: number? = nil
local folder: Folder
local messageLabel: TextLabel?
local feed: GuiObject?
local feedTemplate: TextLabel?
local feedState = PickupFeed.new()
-- Rótulo de cada linha da lista (chave = affix).
local feedLabels: { [string]: TextLabel } = {}
local messageToken = 0
local refreshCarry = 0
local autoPickupCarry = 0
-- Shards já pedidos ao servidor (dropId → instante do pedido), para não repetir a cada batida.
local shardRequestedAt: { [number]: number } = {}

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- API pública: aviso central (LootMessage.Message) por MessageDuration s. Também usado por quem
-- não tem tela própria (viagem entre places).
function LootController.showMessage(text: string)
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

local function shardFeedText(affixId: string, amount: number): string
	return Strings.format(if amount == 1 then "loot.shardPicked" else "loot.shardPickedMany", {
		amount = tostring(amount),
		affix = Strings.get(ItemText.affixNameKey(affixId)),
	})
end

-- Desenha o estado da lista: um rótulo por linha (clonado do Template), na ordem do estado.
local function renderFeed()
	local parent, source = feed, feedTemplate
	if not parent or not source then
		return
	end
	local alive: { [string]: boolean } = {}
	for _, line in feedState.lines do
		alive[line.key] = true
		local label = feedLabels[line.key]
		if not label then
			local clone = source:Clone()
			clone.Name = "Line"
			clone.TextColor3 = settings.ShardColor
			clone.Visible = true
			clone.Parent = parent
			feedLabels[line.key] = clone
			label = clone
		end
		local shown = label :: TextLabel
		shown.Text = shardFeedText(line.key, line.amount)
		shown.LayoutOrder = line.order
	end
	for key, label in feedLabels do
		if not alive[key] then
			label:Destroy()
			feedLabels[key] = nil
		end
	end
end

local function pushShardFeed(shard: Remotes.GroundShard)
	PickupFeed.push(
		feedState,
		shard.affixId,
		shard.amount,
		os.clock(),
		settings.PickupFeedDuration,
		settings.PickupFeedMax
	)
	renderFeed()
end

local function remove(dropId: number)
	local entry = ground[dropId]
	if not entry then
		return
	end
	ground[dropId] = nil
	shardRequestedAt[dropId] = nil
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

-- Clona o template e põe no chão; o BillboardGui vai para a PlayerGui (só lá é clicável).
local function place(source: Instance, name: string, position: Vector3, color: Color3): (BasePart?, BillboardGui?)
	local part = source:Clone()
	if not part:IsA("BasePart") then
		warn(`[LootController] {name} precisa ser uma BasePart`)
		part:Destroy()
		return nil, nil
	end
	local billboard = part:FindFirstChild(LootController.BILLBOARD_NAME)
	if not billboard or not billboard:IsA("BillboardGui") then
		warn(`[LootController] {name} sem BillboardGui 'Billboard'`)
		part:Destroy()
		return nil, nil
	end
	part.Color = color
	-- Mantém a rotação do template (o shard fica inclinado como um cristal).
	part.CFrame = part.CFrame.Rotation + position + Vector3.new(0, part.Size.Y / 2 + 0.2, 0)
	part.Parent = folder
	billboard.Adornee = part
	billboard.Enabled = false
	billboard.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return part, billboard
end

local function spawnItem(drop: Remotes.GroundDrop, item: ItemTypes.ItemInstance)
	local color = rarityColor(item.rarity)
	local part, billboard = place(template, "GroundItem", drop.position, color)
	if not part or not billboard then
		return
	end
	local label = billboard:FindFirstChild(LootController.LABEL_NAME)
	if label and label:IsA("TextButton") then
		local base = ItemBases[item.baseId]
		label.Text = if base then Strings.get(base.displayNameKey) else item.baseId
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

local function spawnShard(drop: Remotes.GroundDrop, shard: Remotes.GroundShard)
	local source = shardTemplate
	if not source then
		return
	end
	local part, billboard = place(source, "GroundShard", drop.position, settings.ShardColor)
	if not part or not billboard then
		return
	end
	local label = billboard:FindFirstChild(LootController.LABEL_NAME)
	if label and label:IsA("TextLabel") then
		label.Text = ItemText.shardLabel(shard.affixId)
		label.TextColor3 = settings.ShardColor
	end
	ground[drop.dropId] = { part = part, billboard = billboard, position = drop.position, shard = shard }
end

local function spawnDrop(drop: Remotes.GroundDrop)
	if ground[drop.dropId] then
		return
	end
	if drop.shard then
		spawnShard(drop, drop.shard)
	elseif drop.item then
		spawnItem(drop, drop.item)
	end
end

-- Pede os shards no raio (no máximo 1 por batida: o PickupLoot tem rate limit).
local function autoPickup(dt: number)
	autoPickupCarry += dt
	if autoPickupCarry < Constants.AUTO_PICKUP_INTERVAL then
		return
	end
	autoPickupCarry = 0
	local position = rootPosition()
	if not position then
		return
	end
	local shards: { [number]: Vector3 } = {}
	for dropId, entry in ground do
		if entry.shard then
			shards[dropId] = entry.position
		end
	end
	local now = os.clock()
	for _, dropId in
		PickupRules.autoCollectIds(
			position,
			shards,
			Constants.PICKUP_RADIUS,
			shardRequestedAt,
			now,
			Constants.AUTO_PICKUP_RETRY,
			1
		)
	do
		shardRequestedAt[dropId] = now
		ctx.net.fireServer(Remotes.events.PickupLoot, { dropId = dropId })
	end
end

local function refreshLabels(dt: number)
	refreshCarry += dt
	if refreshCarry < settings.LabelRefresh then
		return
	end
	refreshCarry = 0
	if PickupFeed.expire(feedState, os.clock()) then
		renderFeed()
	end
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
			-- Shard que eu pedi saiu do chão = coletado: avisa o que entrou nos materiais.
			local entry = ground[dropId]
			local shard = entry and entry.shard
			if shard and shardRequestedAt[dropId] then
				pushShardFeed(shard)
			end
			remove(dropId)
		end
	end)
	ctx.net.onClient(Remotes.events.PickupRejected, function(payload: Remotes.PickupRejectedPayload)
		-- Shard recusado (longe, dados carregando): tenta de novo sozinho, sem mensagem.
		local entry = ground[payload.dropId]
		if entry and entry.shard and payload.code ~= "Unknown" then
			return
		end
		LootController.showMessage(Strings.get("loot.error." .. payload.code))
		if payload.code == "Unknown" then
			remove(payload.dropId)
		end
	end)
end

function LootController:start()
	autoWalk = ctx.get("AutoWalk")
	local assets = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Loot")
	template = assets:WaitForChild("GroundItem")
	shardTemplate = assets:WaitForChild("GroundShard", 10)
	if not shardTemplate then
		warn("[LootController] ReplicatedStorage.Assets.Loot.GroundShard não encontrado; shards não aparecem")
	end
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
	local feedFrame = gui and gui:FindFirstChild(LootController.PICKUP_FEED)
	local line = feedFrame and feedFrame:FindFirstChild(LootController.FEED_TEMPLATE)
	if feedFrame and feedFrame:IsA("GuiObject") and line and line:IsA("TextLabel") then
		feed = feedFrame
		feedTemplate = line
		line.Visible = false
	else
		warn("[LootController] StarterGui.LootMessage.PickupFeed.Template não encontrado")
	end

	RunService.Heartbeat:Connect(refreshLabels)
	RunService.Heartbeat:Connect(autoPickup)
end

return LootController
