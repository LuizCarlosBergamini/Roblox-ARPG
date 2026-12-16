--!strict
-- Tela de desbloqueios (StarterGui.UnlockPanel, feita no Studio). Abre com L ou com o botão de
-- toque MobileControls.UnlockButton.
--   • um cartão por técnica e por suporte (ordem: nível exigido), com nome, descrição, requisito
--     (nível · custo) e estado — tudo pelas MESMAS UnlockRules do servidor;
--   • botão do cartão: "Desbloquear" (disponível) ou "Devolver" (desbloqueado); kit inicial e
--     bloqueados não têm botão (o véu Locked aparece nos bloqueados);
--   • "Devolver tudo" e os pontos livres no topo.
-- O servidor decide (Unlock/Refund/RefundAll) e devolve Loadout + Progress; aqui só desenhamos.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local UnlockRules = require(ReplicatedStorage.Shared.Domains.Progression.UnlockRules)
local TooltipContent = require(script.Parent.Parent.Techniques.TooltipContent)
local TooltipHost = require(script.Parent.Parent.Techniques.TooltipHost)

local UnlockPanelController = {
	name = "UnlockPanelController",
	-- Peças que o código procura no painel (o StudioAssets.spec confere).
	PARTS = table.freeze({
		Window = "GuiObject",
		CloseButton = "GuiButton",
		RefundAllButton = "GuiButton",
		PointsLabel = "TextLabel",
		Techniques = "GuiObject",
		Supports = "GuiObject",
		Message = "TextLabel",
		Templates = "Folder",
	} :: { [string]: string }),
	TEMPLATE_PARTS = table.freeze({
		UnlockCard = {
			NameLabel = "TextLabel",
			DescLabel = "TextLabel",
			RequirementLabel = "TextLabel",
			StatusLabel = "TextLabel",
			AffectsLabel = "TextLabel",
			TapTarget = "GuiButton",
			ActionButton = "TextButton",
			Locked = "GuiObject",
		},
		Tooltip = TooltipHost.PARTS,
	} :: { [string]: { [string]: string } }),
	SPEC = table.freeze({
		MessageDuration = { default = 2.5, min = 0.1 }, -- segundos que o aviso fica na tela
	} :: Attributes.Spec),
	-- Lista do painel onde cada tipo de desbloqueio aparece.
	LISTS = table.freeze({ Technique = "Techniques", Support = "Supports" } :: { [string]: string }),
}

local ctx: Lifecycle.Context
type TechniqueController = typeof(require(script.Parent.Parent.Techniques.TechniqueController))
type ProgressionController = typeof(require(script.Parent.ProgressionController))
type InputController = typeof(require(script.Parent.Parent.Input.InputController))
type InventoryController = typeof(require(script.Parent.Parent.Items.InventoryController))
local techniques: TechniqueController
local progression: ProgressionController
local gui: ScreenGui?
local tooltips: TooltipHost.Host?
local messageToken = 0
local spawned: { Instance } = {}

local function find(parent: Instance, name: string, className: string): any
	local child = parent:FindFirstChild(name, true)
	return if child and child:IsA(className) then child else nil
end

-- Texto fixo do asset vem da tabela de strings (Attribute StringKey, §16).
local function applyStringKeys(root: Instance)
	for _, descendant in root:GetDescendants() do
		local key = descendant:GetAttribute("StringKey")
		if type(key) == "string" and (descendant:IsA("TextLabel") or descendant:IsA("TextButton")) then
			(descendant :: any).Text = Strings.get(key)
		end
	end
end

local function kit(): UnlockRules.Kit
	return {
		ownedTechniques = techniques.ownedTechniques,
		ownedSupports = techniques.ownedSupports,
		loadout = techniques.loadout,
	}
end

local function showMessage(text: string)
	local panel = gui
	local message = panel and find(panel, "Message", "TextLabel")
	if not panel or not message then
		return
	end
	local values = Attributes.read(panel, UnlockPanelController.SPEC)
	messageToken += 1
	local token = messageToken
	message.Text = text
	message.Visible = true
	task.delay(values.MessageDuration, function()
		if token == messageToken then
			message.Visible = false
		end
	end)
end

local function cloneCard(parent: Instance): any
	local panel = gui :: ScreenGui
	local templates = find(panel, "Templates", "Folder")
	local template = templates and templates:FindFirstChild("UnlockCard")
	if not template or not template:IsA("GuiObject") then
		warn("[UnlockPanel] template UnlockCard não encontrado em UnlockPanel.Templates")
		return nil
	end
	local clone = template:Clone()
	clone.Visible = true
	clone.Parent = parent
	table.insert(spawned, clone)
	return clone
end

-- Ids dos tooltips: "Technique:<id>" e "Support:<id>" (UnlockRules.UnlockKind).
local function describe(id: string): TooltipHost.Content?
	local kind, key = string.match(id, "^(%a+):(.+)$")
	local modifiers = techniques.currentModifiers()
	if kind == "Technique" then
		return TooltipContent.unlockTechnique(key :: string, modifiers)
	elseif kind == "Support" then
		return TooltipContent.unlockSupport(key :: string, techniques.loadout, modifiers)
	end
	return nil
end

local function drawCard(container: Instance, kind: UnlockRules.UnlockKind, id: string, order: number)
	local defs = progression.DEFS
	local def: any = if kind == "Technique" then defs.techniques[id] else defs.supports[id]
	local card = cloneCard(container)
	if not card or not def then
		return
	end
	card.Name = id
	card.LayoutOrder = order
	local status = UnlockRules.status(progression.level, kit(), progression.classDef, defs, kind, id)
	find(card, "NameLabel", "TextLabel").Text = Strings.get(def.displayNameKey)
	find(card, "DescLabel", "TextLabel").Text = Strings.get(def.descriptionKey)
	find(card, "RequirementLabel", "TextLabel").Text = Strings.format("unlockPanel.requirement", {
		level = tostring(def.unlock.level),
		cost = tostring(def.unlock.cost),
	})
	find(card, "StatusLabel", "TextLabel").Text =
		Strings.format(`unlockPanel.status.{status}`, { level = tostring(def.unlock.level) })
	find(card, "Locked", "GuiObject").Visible = status == "LevelTooLow" or status == "NoPoints"
	-- O jogador vê o que o suporte afeta ANTES de gastar o ponto nele.
	local affects = find(card, "AffectsLabel", "TextLabel")
	affects.Visible = kind == "Support"
	affects.Text = if kind == "Support" then TooltipContent.affectsLine(id) else ""
	local host = tooltips
	if host then
		local tooltipId = `{kind}:{id}`
		TooltipHost.bind(host, card, tooltipId)
		find(card, "TapTarget", "GuiButton").Activated:Connect(function()
			TooltipHost.tap(host, tooltipId)
		end)
	end

	local button = find(card, "ActionButton", "TextButton") :: TextButton
	button.Visible = status == "Available" or status == "Owned"
	button.Text = Strings.get(if status == "Owned" then "unlockPanel.refund" else "unlockPanel.unlock")
	button.Activated:Connect(function()
		if status == "Owned" then
			progression.refund(kind, id)
		elseif status == "Available" then
			progression.unlock(kind, id)
		end
	end)
end

local function redraw()
	local panel = gui
	if not panel or not panel.Enabled then
		return
	end
	for _, instance in spawned do
		instance:Destroy()
	end
	table.clear(spawned)
	local points = UnlockRules.availablePoints(progression.level, kit(), progression.classDef, progression.DEFS)
	local pointsLabel = find(panel, "PointsLabel", "TextLabel")
	if pointsLabel then
		pointsLabel.Text = Strings.format("unlockPanel.points", { points = tostring(points) })
	end
	local host = tooltips
	if host then
		TooltipHost.beginRedraw(host)
	end
	for _, kind in UnlockRules.KINDS do
		local container = find(panel, UnlockPanelController.LISTS[kind], "GuiObject")
		if container then
			for order, id in UnlockRules.sortedIds(progression.DEFS, kind) do
				drawCard(container, kind :: UnlockRules.UnlockKind, id, order)
			end
		end
	end
	if host then
		TooltipHost.endRedraw(host)
	end
end

function UnlockPanelController.isOpen(): boolean
	return gui ~= nil and (gui :: ScreenGui).Enabled
end

function UnlockPanelController.setOpen(open: boolean)
	local panel = gui
	if not panel then
		return
	end
	panel.Enabled = open
	if tooltips then
		TooltipHost.reset(tooltips)
	end
	if open then
		redraw()
	end
end

function UnlockPanelController:init(context)
	ctx = context
end

function UnlockPanelController:start()
	techniques = ctx.get("TechniqueController")
	progression = ctx.get("ProgressionController")
	local input: InputController = ctx.get("InputController")

	task.spawn(function()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		local found = playerGui:WaitForChild("UnlockPanel", 10)
		if not found or not found:IsA("ScreenGui") then
			warn("[UnlockPanelController] StarterGui.UnlockPanel não encontrado; sem tela de desbloqueios")
			return
		end
		gui = found
		found.Enabled = false
		tooltips = TooltipHost.new(found, describe)
		applyStringKeys(found)
		local close = find(found, "CloseButton", "GuiButton")
		if close then
			close.Activated:Connect(function()
				UnlockPanelController.setOpen(false)
			end)
		end
		local refundAll = find(found, "RefundAllButton", "GuiButton")
		if refundAll then
			refundAll.Activated:Connect(progression.refundAll)
		end
	end)

	input.action:connect(function(action: string)
		if action == "UnlockPanel" then
			UnlockPanelController.setOpen(not UnlockPanelController.isOpen())
		end
	end)
	techniques.loadoutChanged:connect(redraw)
	progression.changed:connect(redraw)
	local inventory: InventoryController = ctx.get("InventoryController")
	inventory.changed:connect(redraw)
	progression.rejected:connect(function(reason: string)
		showMessage(Strings.get(`unlockPanel.reject.{reason}`))
		redraw()
	end)
end

return UnlockPanelController
