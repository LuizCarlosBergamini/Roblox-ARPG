--!strict
-- Painel de suportes (StarterGui.SupportPanel, feito no Studio). Abre com K ou com o botão
-- de toque MobileControls.SupportButton.
--   • cada técnica da barra vira uma linha com N slots de suporte (N = #supportSlots da
--     instância, nunca fixo — §3);
--   • cada suporte possuído vira um cartão: nome, descrição, "Afeta: ..." e "Em uso: ...";
--   • escolher um cartão e depois um slot encaixa; clicar num slot ocupado sem cartão
--     escolhido remove. Slots de técnicas incompatíveis ficam marcados (mesmo TagMatcher do
--     servidor, via SupportResolver/SupportRules).
-- O servidor decide (EquipSupport/UnequipSupport) e devolve o Loadout; aqui só desenhamos.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local Supports = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Supports)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local SupportResolver = require(ReplicatedStorage.Shared.Domains.Techniques.SupportResolver)
local SupportRules = require(ReplicatedStorage.Shared.Domains.Techniques.SupportRules)
local TechniqueText = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueText)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local TooltipContent = require(script.Parent.TooltipContent)
local TooltipHost = require(script.Parent.TooltipHost)

local SupportPanelController = {
	name = "SupportPanelController",
	-- Peças que o código procura no painel (o StudioAssets.spec confere).
	PARTS = table.freeze({
		Window = "GuiObject",
		CloseButton = "GuiButton",
		Techniques = "GuiObject",
		Supports = "GuiObject",
		Message = "TextLabel",
		Templates = "Folder",
	} :: { [string]: string }),
	TEMPLATE_PARTS = table.freeze({
		TechniqueRow = {
			NameLabel = "TextLabel",
			TagsLabel = "TextLabel",
			Highlight = "GuiObject",
			TapTarget = "GuiButton",
			Slots = "GuiObject",
		},
		SupportSlot = { Label = "TextLabel", Incompatible = "GuiObject" },
		SupportCard = {
			NameLabel = "TextLabel",
			DescLabel = "TextLabel",
			AffectsLabel = "TextLabel",
			InUseLabel = "TextLabel",
			Selected = "GuiObject",
		},
		Tooltip = TooltipHost.PARTS,
	} :: { [string]: { [string]: string } }),
	SPEC = table.freeze({
		MessageDuration = { default = 2.5, min = 0.1 }, -- segundos que o aviso fica na tela
	} :: Attributes.Spec),
}

local ctx: Lifecycle.Context
type TechniqueController = typeof(require(script.Parent.TechniqueController))
type InputController = typeof(require(script.Parent.Parent.Input.InputController))
type ProgressionController = typeof(require(script.Parent.Parent.Progression.ProgressionController))
type InventoryController = typeof(require(script.Parent.Parent.Items.InventoryController))
local techniques: TechniqueController
local gui: ScreenGui?
local tooltips: TooltipHost.Host?
local selected: string? = nil
local messageToken = 0
-- Instâncias clonadas no último desenho (apagadas a cada redesenho).
local spawned: { Instance } = {}

local function find(parent: Instance, name: string, className: string): any
	local child = parent:FindFirstChild(name, true)
	return if child and child:IsA(className) then child else nil
end

-- Texto fixo do asset vem da tabela de strings (Attribute StringKey, §16).
local function applyStringKeys(root: Instance)
	for _, descendant in root:GetDescendants() do
		local key = descendant:GetAttribute("StringKey")
		if type(key) ~= "string" then
			continue
		end
		if descendant:IsA("TextLabel") or descendant:IsA("TextButton") then
			(descendant :: any).Text = Strings.get(key)
		end
	end
end

local function techniqueName(slot: number): string
	local def = techniques.getDef(slot)
	return if def then Strings.get(def.displayNameKey) else ""
end

local function showMessage(text: string)
	local panel = gui
	local message = panel and find(panel, "Message", "TextLabel")
	if not panel or not message then
		return
	end
	local values = Attributes.read(panel, SupportPanelController.SPEC)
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

local function cloneTemplate(name: string, parent: Instance): any
	local panel = gui :: ScreenGui
	local templates = find(panel, "Templates", "Folder")
	local template = templates and templates:FindFirstChild(name)
	if not template or not template:IsA("GuiObject") then
		warn(`[SupportPanel] template {name} não encontrado em SupportPanel.Templates`)
		return nil
	end
	local clone = template:Clone()
	clone.Visible = true
	clone.Parent = parent
	table.insert(spawned, clone)
	return clone
end

local redraw: () -> ()

-- Ids dos tooltips: "technique:<slot da barra>" e "support:<id>".
local function describe(id: string): TooltipHost.Content?
	local kind, key = string.match(id, "^(%a+):(.+)$")
	if kind == "technique" then
		local instance = techniques.loadout[tonumber(key) :: number]
		return instance and TooltipContent.technique(instance, techniques.currentModifiers())
	elseif kind == "support" then
		return TooltipContent.support(key :: string, techniques.loadout, techniques.currentModifiers())
	end
	return nil
end

local function onSlotClicked(techniqueSlot: number, supportSlot: number)
	local instance = techniques.loadout[techniqueSlot]
	if not instance then
		return
	end
	local supportId = selected
	if supportId then
		-- Aviso de "saiu de ..." quando o servidor vai mover o suporte de outro slot.
		local previous = SupportRules.find(techniques.loadout, supportId)
		if previous and previous.techniqueSlot ~= techniqueSlot then
			local support = Supports[supportId]
			showMessage(Strings.format("supportPanel.moved", {
				support = if support then Strings.get(support.displayNameKey) else supportId,
				technique = techniqueName(previous.techniqueSlot),
			}))
		end
		selected = nil
		techniques.equipSupport(techniqueSlot, supportSlot, supportId)
	elseif typeof(instance.supportSlots[supportSlot]) == "string" then
		techniques.unequipSupport(techniqueSlot, supportSlot)
	end
	redraw()
end

local function drawTechniques(container: Instance)
	local selectedDef = selected and Supports[selected]
	for techniqueSlot = 1, TechniqueTypes.BAR_SIZE do
		local instance = techniques.loadout[techniqueSlot]
		local def = instance and Techniques[instance.techniqueId]
		if instance and def then
			local row = cloneTemplate("TechniqueRow", container)
			if not row then
				return
			end
			row.Name = `Technique{techniqueSlot}`
			row.LayoutOrder = techniqueSlot
			find(row, "NameLabel", "TextLabel").Text = Strings.get(def.displayNameKey)
			-- Suporte escolhido: a linha das técnicas que ele afeta ganha destaque e as tags que ele
			-- exige ficam em negrito.
			local affected = selectedDef ~= nil and SupportResolver.isCompatible(selectedDef, def)
			find(row, "TagsLabel", "TextLabel").Text = TechniqueText.tagsLine(def.tags, selectedDef)
			find(row, "Highlight", "GuiObject").Visible = affected
			local host = tooltips
			if host then
				local id = `technique:{techniqueSlot}`
				TooltipHost.bind(host, row, id)
				find(row, "TapTarget", "GuiButton").Activated:Connect(function()
					TooltipHost.tap(host, id)
				end)
			end
			local slots = find(row, "Slots", "GuiObject")
			for supportSlot = 1, #instance.supportSlots do
				local button = cloneTemplate("SupportSlot", slots)
				if not button then
					return
				end
				button.Name = `Slot{supportSlot}`
				button.LayoutOrder = supportSlot
				local supportId = instance.supportSlots[supportSlot]
				local support = if typeof(supportId) == "string" then Supports[supportId] else nil
				find(button, "Label", "TextLabel").Text = if support
					then Strings.get(support.displayNameKey)
					else Strings.get("supportPanel.empty")
				find(button, "Incompatible", "GuiObject").Visible = selectedDef ~= nil
					and not SupportResolver.isCompatible(selectedDef, def)
				if button:IsA("GuiButton") then
					button.Activated:Connect(function()
						onSlotClicked(techniqueSlot, supportSlot)
					end)
				end
			end
		end
	end
end

local function drawSupports(container: Instance)
	for order, supportId in techniques.ownedSupports do
		local support = Supports[supportId]
		if support then
			local card = cloneTemplate("SupportCard", container)
			if not card then
				return
			end
			card.Name = supportId
			card.LayoutOrder = order
			find(card, "NameLabel", "TextLabel").Text = Strings.get(support.displayNameKey)
			find(card, "DescLabel", "TextLabel").Text = Strings.get(support.descriptionKey)

			local names: { string } = {}
			for _, slot in SupportRules.affectedSlots(support, techniques.loadout, Techniques) do
				table.insert(names, techniqueName(slot))
			end
			find(card, "AffectsLabel", "TextLabel").Text = if #names > 0
				then Strings.format("supportPanel.affects", { list = table.concat(names, ", ") })
				else Strings.get("supportPanel.affectsNone")

			local inUse = SupportRules.find(techniques.loadout, supportId)
			local inUseLabel = find(card, "InUseLabel", "TextLabel")
			inUseLabel.Visible = inUse ~= nil
			inUseLabel.Text = if inUse
				then Strings.format("supportPanel.inUse", { technique = techniqueName(inUse.techniqueSlot) })
				else ""
			find(card, "Selected", "GuiObject").Visible = selected == supportId
			local host = tooltips
			if host then
				TooltipHost.bind(host, card, `support:{supportId}`)
			end
			if card:IsA("GuiButton") then
				card.Activated:Connect(function()
					-- No toque, escolher também fixa o tooltip; o redesenho o mostra de novo.
					if host then
						TooltipHost.tap(host, `support:{supportId}`)
					end
					selected = if selected == supportId then nil else supportId
					redraw()
				end)
			end
		end
	end
end

redraw = function()
	local panel = gui
	if not panel or not panel.Enabled then
		return
	end
	for _, instance in spawned do
		instance:Destroy()
	end
	table.clear(spawned)
	local techniqueList = find(panel, "Techniques", "GuiObject")
	local supportList = find(panel, "Supports", "GuiObject")
	local host = tooltips
	if host then
		TooltipHost.beginRedraw(host)
	end
	if techniqueList then
		drawTechniques(techniqueList)
	end
	if supportList then
		drawSupports(supportList)
	end
	if host then
		TooltipHost.endRedraw(host)
	end
end

function SupportPanelController.isOpen(): boolean
	return gui ~= nil and (gui :: ScreenGui).Enabled
end

function SupportPanelController.setOpen(open: boolean)
	local panel = gui
	if not panel then
		return
	end
	panel.Enabled = open
	selected = nil
	if tooltips then
		TooltipHost.reset(tooltips)
	end
	if open then
		redraw()
	end
end

function SupportPanelController:init(context)
	ctx = context
end

function SupportPanelController:start()
	techniques = ctx.get("TechniqueController")
	local input: InputController = ctx.get("InputController")

	task.spawn(function()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		local found = playerGui:WaitForChild("SupportPanel", 10)
		if not found or not found:IsA("ScreenGui") then
			warn("[SupportPanelController] StarterGui.SupportPanel não encontrado; sem painel de suportes")
			return
		end
		gui = found
		found.Enabled = false
		tooltips = TooltipHost.new(found, describe)
		applyStringKeys(found)
		local close = find(found, "CloseButton", "GuiButton")
		if close then
			close.Activated:Connect(function()
				SupportPanelController.setOpen(false)
			end)
		end
	end)

	input.action:connect(function(action: string)
		if action == "SupportPanel" then
			SupportPanelController.setOpen(not SupportPanelController.isOpen())
		end
	end)
	techniques.loadoutChanged:connect(redraw)
	-- Nível e equipamento mudam os números dos tooltips.
	local progression: ProgressionController = ctx.get("ProgressionController")
	local inventory: InventoryController = ctx.get("InventoryController")
	progression.changed:connect(redraw)
	inventory.changed:connect(redraw)
	techniques.loadoutRejected:connect(function(reason: string)
		showMessage(Strings.get(`supportPanel.reject.{reason}`))
		redraw()
	end)
end

return SupportPanelController
