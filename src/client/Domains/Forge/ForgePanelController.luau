--!strict
-- Tela da forja (StarterGui.ForgePanel, feita no Studio), estilo Last Epoch: a forja à esquerda e
-- o inventário encaixado à direita. Abre com G ou com MobileControls.ForgeButton (e, no hub, pelo
-- NPC). Clicar num item do inventário ou arrastá-lo até a forja o põe nela (item equipado:
-- "desequipe para forjar"); enquanto isso o lugar dele na mochila aparece vago. Arrastar o cabeçalho
-- do item (nome, tipo, potencial) o leva de volta.
--   • linhas de affix (clones de Templates.AffixRow) com `↑` (subir) ou `+` (adicionar); `+`
--     abre a lista de shards daquele tipo (Templates.ShardEntry) com as quantidades;
--   • prévia do custo, Forjar, Desmanchar (com confirmação) e a mensagem do resultado.
-- O que mostrar vem do ForgeView (puro, testado, mesmas regras do servidor); aqui só desenho.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local ForgeTypes = require(ReplicatedStorage.Shared.Domains.Forge.ForgeTypes)
local ItemText = require(ReplicatedStorage.Shared.Domains.Items.ItemText)
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)

local ForgeRules = require(ReplicatedStorage.Shared.Domains.Forge.ForgeRules)
local ForgeView = require(script.Parent.ForgeView)

type InventoryController = typeof(require(script.Parent.Parent.Items.InventoryController))
type InventoryPanelController = typeof(require(script.Parent.Parent.Items.InventoryPanelController))
type InputController = typeof(require(script.Parent.Parent.Input.InputController))
type ForgeController = typeof(require(script.Parent.ForgeController))
type ProgressionController = typeof(require(script.Parent.Parent.Progression.ProgressionController))

local ForgePanelController = {
	name = "ForgePanelController",
	-- Peças que o código procura no painel (o StudioAssets.spec confere).
	PARTS = table.freeze({
		Window = "GuiObject",
		CloseButton = "GuiButton",
		EmptyHint = "TextLabel",
		Details = "GuiObject", -- tudo que depende do item (escondido sem item)
		ItemName = "TextLabel",
		ItemInfo = "TextLabel",
		PotentialLabel = "TextLabel",
		PrefixRows = "GuiObject",
		SuffixRows = "GuiObject",
		ShardPanel = "GuiObject",
		ShardList = "GuiObject",
		CostPreview = "TextLabel",
		ForgeButton = "GuiButton",
		SalvageButton = "GuiButton",
		ConfirmSalvage = "GuiObject",
		ConfirmText = "TextLabel",
		ConfirmYes = "GuiButton",
		ConfirmNo = "GuiButton",
		Message = "TextLabel",
		Templates = "Folder",
	} :: { [string]: string }),
	TEMPLATE_PARTS = table.freeze({
		AffixRow = {
			Label = "TextLabel",
			TierLabel = "TextLabel",
			ShardLabel = "TextLabel",
			ActionButton = "TextButton",
			Selected = "GuiObject",
		},
		ShardEntry = {
			NameLabel = "TextLabel",
			CountLabel = "TextLabel",
			Selected = "GuiObject",
		},
	} :: { [string]: { [string]: string } }),
	-- Attributes do ScreenGui ForgePanel.
	SPEC = table.freeze({
		MessageDuration = { default = 3, min = 0.1 }, -- segundos que a mensagem fica na tela
		BlockedTransparency = { default = 0.6, min = 0, max = 1 }, -- botão/linha que não dá agora
		SuccessColor = { default = Color3.fromRGB(140, 255, 160) },
		ErrorColor = { default = Color3.fromRGB(255, 110, 110) },
		AffixColor = { default = Color3.fromRGB(140, 180, 255) },
		EmptyRowColor = { default = Color3.fromRGB(150, 140, 170) },
	} :: Attributes.Spec),
	-- Cabeçalho do item: por onde ele é arrastado de volta para o inventário.
	DRAG_PARTS = table.freeze({ "ItemName", "ItemInfo", "PotentialLabel" }),
	RECEIVER_ID = "Forge",
	RARITY_CONFIG = "Loot", -- cores por raridade (<Raridade>Color), as mesmas do inventário
}

local ctx: Lifecycle.Context
local inventory: InventoryController
local inventoryPanel: InventoryPanelController
local forge: ForgeController
local progression: ProgressionController
local gui: ScreenGui?
local settings: { [string]: any } = {}
local rarityColors: { [string]: any } = {}
local forgeUid: string? = nil
local selection: ForgeView.Selection? = nil
local pending: ForgeView.Pending? = nil
local spawned: { Instance } = {} -- linhas e shards clonados (refeitos a cada desenho)
local messageToken = 0
local model: ForgeView.Model? = nil
local scrollToShards = false -- `+` abriu a lista: rolar até ela no próximo desenho

local function find(parent: Instance, name: string, className: string): any
	local child = parent:FindFirstChild(name, true)
	return if child and child:IsA(className) then child else nil
end

local function part(name: string): any
	local panel = gui
	return panel and find(panel, name, ForgePanelController.PARTS[name] or "Instance")
end

local function template(name: string): any
	local templates = part("Templates")
	local found = templates and templates:FindFirstChild(name)
	if not found or not found:IsA("GuiObject") then
		warn(`[ForgePanel] template {name} não encontrado em ForgePanel.Templates`)
		return nil
	end
	return found
end

local function applyStringKeys(root: Instance)
	for _, descendant in root:GetDescendants() do
		local key = descendant:GetAttribute("StringKey")
		if type(key) == "string" and (descendant:IsA("TextLabel") or descendant:IsA("TextButton")) then
			(descendant :: any).Text = Strings.get(key)
		end
	end
end

local function readConfig()
	local panel = gui
	if panel then
		settings = Attributes.read(panel, ForgePanelController.SPEC)
	end
	local config = ReplicatedStorage:FindFirstChild("Config")
	local rarityConfig = config and config:FindFirstChild(ForgePanelController.RARITY_CONFIG)
	rarityColors = if rarityConfig then rarityConfig:GetAttributes() else {}
end

local function rarityColor(rarity: string): Color3
	local color = rarityColors[`{rarity}Color`]
	return if typeof(color) == "Color3" then color else Color3.new(1, 1, 1)
end

local function showMessage(text: string, ok: boolean)
	local message = part("Message") :: TextLabel?
	if not message then
		return
	end
	messageToken += 1
	local token = messageToken
	message.Text = text
	message.TextColor3 = if ok then settings.SuccessColor else settings.ErrorColor
	message.Visible = true
	task.delay(settings.MessageDuration or 3, function()
		if token == messageToken then
			message.Visible = false
		end
	end)
end

local function setDimmed(button: GuiButton, dimmed: boolean)
	button.BackgroundTransparency = if dimmed then settings.BlockedTransparency else 0
	if button:IsA("TextButton") then
		button.TextTransparency = if dimmed then settings.BlockedTransparency else 0
	end
end

local function costText(range: { min: number, max: number }): string
	if range.min == range.max then
		return Strings.format("forge.costExact", { value = tostring(range.min) })
	end
	return Strings.format("forge.cost", { min = tostring(range.min), max = tostring(range.max) })
end

local function currentItem(): ItemTypes.ItemInstance?
	local item = ForgeView.resolveItem(inventory.state, forgeUid)
	return item
end

---------------------------------------------------------------------------- desenho

local redraw: () -> ()

local function clearSpawned()
	for _, instance in spawned do
		instance:Destroy()
	end
	table.clear(spawned)
end

local function drawRow(row: ForgeView.Row, order: number)
	local rowTemplate = template("AffixRow")
	local container = part(if row.slotType == "Prefix" then "PrefixRows" else "SuffixRows")
	if not rowTemplate or not container then
		return
	end
	local clone = rowTemplate:Clone()
	clone.Name = `Row{order}`
	clone.LayoutOrder = order
	clone.Visible = true
	local label = find(clone, "Label", "TextLabel") :: TextLabel
	label.Text = row.text or Strings.get("forge.emptyRow")
	label.TextColor3 = if row.text then settings.AffixColor else settings.EmptyRowColor
	find(clone, "TierLabel", "TextLabel").Text = if row.tier
		then Strings.format("forge.tier", { tier = tostring(row.tier) })
		else ""
	find(clone, "ShardLabel", "TextLabel").Text = if row.shards
		then Strings.format("forge.shardCount", { count = tostring(row.shards) })
		else ""
	find(clone, "Selected", "GuiObject").Visible = row.selected
	local button = find(clone, "ActionButton", "TextButton") :: TextButton
	button.Visible = row.action ~= "None"
	button.Text = Strings.get(if row.action == "Upgrade" then "forge.upgradeSymbol" else "forge.addSymbol")
	setDimmed(button, row.blocked ~= nil)
	button.Activated:Connect(function()
		selection = ForgeView.toggleRow(selection, row)
		local current = selection
		scrollToShards = current ~= nil and current.kind == "Add"
		redraw()
	end)
	clone.Parent = container
	table.insert(spawned, clone)
end

local function drawShards(list: { any })
	local entryTemplate = template("ShardEntry")
	local container = part("ShardList")
	if not entryTemplate or not container then
		return
	end
	for order, shard in list do
		local clone = entryTemplate:Clone()
		clone.Name = shard.affixId
		clone.LayoutOrder = order
		clone.Visible = true
		find(clone, "NameLabel", "TextLabel").Text = Strings.get(ItemText.affixNameKey(shard.affixId))
		find(clone, "CountLabel", "TextLabel").Text = tostring(shard.count)
		local current = selection
		find(clone, "Selected", "GuiObject").Visible = current ~= nil
			and current.kind == "Add"
			and current.affixId == shard.affixId
		if clone:IsA("GuiButton") then
			setDimmed(clone, shard.count <= 0)
			clone.Activated:Connect(function()
				selection = ForgeView.pickShard(selection, shard.affixId)
				redraw()
			end)
		end
		clone.Parent = container
		table.insert(spawned, clone)
	end
end

-- "Nível de forja: 7 / 12" (sem limite conhecido, só o valor).
local function forgeLevelText(view: ForgeView.Model): string
	local cap = view.levelCap
	if cap then
		return Strings.format("forge.levelCapped", { level = tostring(view.forgeLevel), cap = tostring(cap) })
	end
	return Strings.format("forge.level", { level = tostring(view.forgeLevel) })
end

redraw = function()
	local panel = gui
	if not panel or not panel.Enabled then
		return
	end
	clearSpawned()
	local item = currentItem()
	if not item then
		forgeUid = nil
		selection = nil
		model = nil
	end
	inventoryPanel.setAwayItem(forgeUid)
	part("EmptyHint").Visible = item == nil
	part("Details").Visible = item ~= nil
	part("ConfirmSalvage").Visible = false
	if not item then
		return
	end

	local view = ForgeView.build(item, inventory.materials, selection, ForgeRules.contextFor(progression.level))
	model = view
	selection = view.selection
	local desc = ItemText.describe(item)
	local name = part("ItemName") :: TextLabel
	name.Text = desc.name
	name.TextColor3 = rarityColor(desc.rarity)
	part("ItemInfo").Text = desc.info
	part("PotentialLabel").Text =
		`{Strings.format("forge.potential", { value = tostring(view.potential) })} · {forgeLevelText(view)}`
	for order, row in view.rows do
		drawRow(row, order)
	end

	local shardPanel = part("ShardPanel") :: GuiObject
	shardPanel.Visible = view.shardList ~= nil
	if view.shardList then
		drawShards(view.shardList)
	end
	-- A lista fica embaixo das linhas: se o corpo rola (tela baixa), mostra a lista aberta.
	local body = shardPanel.Parent
	if scrollToShards and view.shardList and body and body:IsA("ScrollingFrame") then
		task.defer(function()
			local offset = shardPanel.AbsolutePosition.Y - body.AbsolutePosition.Y
			body.CanvasPosition = Vector2.new(0, math.max(0, body.CanvasPosition.Y + offset))
		end)
	end
	scrollToShards = false

	local preview = part("CostPreview") :: TextLabel
	if view.cost then
		preview.Text = costText(view.cost)
	elseif view.forgeError == "MissingAffix" then
		preview.Text = Strings.get("forge.chooseShard")
	elseif view.levelNeeded then
		preview.Text = Strings.format("forge.needsLevel", { level = tostring(view.levelNeeded) })
	else
		preview.Text = ""
	end
	local waiting = ForgeView.isPending(pending, os.clock())
	setDimmed(part("ForgeButton"), not view.canForge or waiting)
	local salvage = part("SalvageButton") :: GuiButton
	salvage.Visible = view.canSalvage
	setDimmed(salvage, waiting)
end

---------------------------------------------------------------------------- ações

local function send(uid: string, request: ForgeTypes.ForgeRequest)
	local sent: ForgeView.Pending = { uid = uid, sentAt = os.clock() }
	pending = sent
	forge.craft(uid, request)
	redraw()
	task.delay(ForgeView.REPLY_TIMEOUT, function()
		if pending == sent then
			pending = nil
			showMessage(Strings.get("forge.error.NoReply"), false)
			redraw()
		end
	end)
end

local function onForge()
	local view = model
	local uid = forgeUid
	if ForgeView.isPending(pending, os.clock()) or not view or not uid then
		return
	end
	local request = view.request
	if not request then
		showMessage(Strings.get("forge.error.MissingAffix"), false)
		return
	end
	if not view.canForge then
		showMessage(Strings.get(`forge.error.{view.forgeError or "UnknownOp"}`), false)
		return
	end
	send(uid, request)
end

local function onSalvage()
	local view = model
	if ForgeView.isPending(pending, os.clock()) or not view or not view.salvage then
		return
	end
	local range = view.salvage
	local amount = if range.min == range.max
		then tostring(range.min)
		else Strings.format("forge.range", { min = tostring(range.min), max = tostring(range.max) })
	part("ConfirmText").Text = Strings.format("forge.salvageConfirm", { range = amount })
	part("ConfirmSalvage").Visible = true
end

local function onConfirmSalvage()
	part("ConfirmSalvage").Visible = false
	local uid = forgeUid
	if ForgeView.isPending(pending, os.clock()) or not uid then
		return
	end
	send(uid, { op = "Salvage" })
end

local function onResult(payload: Remotes.ForgeResultPayload)
	pending = ForgeView.afterReply(pending, payload.uid)
	if payload.op == "Salvage" then
		local count = 0
		for _, amount in payload.gained do
			count += amount
		end
		showMessage(Strings.format("forge.result.Salvage", { count = tostring(count) }), true)
	else
		local key = `forge.result.{payload.op}`
		showMessage(Strings.format(key, { cost = tostring(payload.potentialCost) }), true)
	end
	if payload.uid == forgeUid then
		selection = ForgeView.afterCraft(selection)
		if payload.destroyed then
			forgeUid = nil
		end
	end
	redraw()
end

local function onRejected(uid: string, code: string)
	pending = ForgeView.afterReply(pending, uid)
	showMessage(Strings.get(`forge.error.{code}`), false)
	redraw()
end

-- Item clicado no inventário ou solto na forja → vai para a forja (só da mochila).
local function onItemActivated(uid: string)
	if not ForgePanelController.isOpen() then
		return
	end
	local item, code = ForgeView.resolveItem(inventory.state, uid)
	if not item then
		showMessage(Strings.get(`forge.error.{code or "UnknownItem"}`), false)
		return
	end
	if uid ~= forgeUid then
		forgeUid = uid
		selection = nil
	end
	redraw()
end

-- O item foi arrastado de volta para o inventário: a forja fica vazia.
local function onItemTaken()
	forgeUid = nil
	selection = nil
	redraw()
end

---------------------------------------------------------------------------- abrir/fechar

function ForgePanelController.isOpen(): boolean
	return gui ~= nil and (gui :: ScreenGui).Enabled
end

function ForgePanelController.setOpen(open: boolean)
	local panel = gui
	if not panel or panel.Enabled == open then
		return
	end
	panel.Enabled = open
	forgeUid = nil
	selection = nil
	pending = nil
	inventoryPanel.setAwayItem(nil)
	inventoryPanel.setDocked(open)
	inventoryPanel.setOpen(open)
	if open then
		readConfig()
		redraw()
	else
		clearSpawned()
	end
end

local function bindButtons()
	local function onActivated(name: string, handler: () -> ())
		local button = part(name)
		if button then
			button.Activated:Connect(handler)
		end
	end
	onActivated("CloseButton", function()
		ForgePanelController.setOpen(false)
	end)
	onActivated("ForgeButton", onForge)
	onActivated("SalvageButton", onSalvage)
	onActivated("ConfirmYes", onConfirmSalvage)
	onActivated("ConfirmNo", function()
		part("ConfirmSalvage").Visible = false
	end)
	for _, name in ForgePanelController.DRAG_PARTS do
		local handle = part(name)
		if handle then
			handle.InputBegan:Connect(function(input: InputObject)
				local uid = forgeUid
				if uid then
					inventoryPanel.beginTakeBack(ForgePanelController.RECEIVER_ID, uid, input)
				end
			end)
		end
	end
end

function ForgePanelController:init(context)
	ctx = context
end

function ForgePanelController:start()
	inventory = ctx.get("InventoryController")
	inventoryPanel = ctx.get("InventoryPanelController")
	forge = ctx.get("ForgeController")
	progression = ctx.get("ProgressionController")
	local input: InputController = ctx.get("InputController")

	task.spawn(function()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		local found = playerGui:WaitForChild("ForgePanel", 10)
		if not found or not found:IsA("ScreenGui") then
			warn("[ForgePanelController] StarterGui.ForgePanel não encontrado; sem tela da forja")
			return
		end
		gui = found
		found.Enabled = false
		readConfig()
		applyStringKeys(found)
		bindButtons()
	end)

	input.action:connect(function(action: string)
		if action == "ForgePanel" then
			ForgePanelController.setOpen(not ForgePanelController.isOpen())
		end
	end)
	inventoryPanel.addReceiver(ForgePanelController.RECEIVER_ID, function(): GuiObject?
		return if ForgePanelController.isOpen() then part("Window") else nil
	end, onItemActivated, onItemTaken)
	inventoryPanel.itemActivated:connect(onItemActivated)
	-- Fechar o inventário (botão dele ou I) fecha a forja junto.
	inventoryPanel.openChanged:connect(function(open: boolean)
		if not open and ForgePanelController.isOpen() then
			ForgePanelController.setOpen(false)
		end
	end)
	inventory.changed:connect(redraw)
	-- O limite do nível de forja é o nível do personagem.
	progression.changed:connect(redraw)
	inventory.materialsChanged:connect(redraw)
	forge.result:connect(onResult)
	forge.rejected:connect(onRejected)
end

return ForgePanelController
