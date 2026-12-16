--!strict
-- Tela de inventário (StarterGui.InventoryPanel, feita no Studio). Abre com I ou com o botão de
-- toque MobileControls.InventoryButton.
--   • Equipment: uma célula por slot de EquipmentSlots (dados, §3: slots novos aparecem sozinhos);
--     Grid: uma célula por célula do inventário; Stats: a ficha CharacterStats (StatText).
--     Todas as células são clones de Templates.ItemCell; a borda tem a cor da raridade
--     (Config.Loot, a mesma do rótulo no chão) e o ícone é o do slot (Config.ItemIcons).
--   • Passar o mouse mostra o tooltip do item (texto do ItemText + imagem); Shift compara com o
--     equipado no mesmo slot; no celular, toque longo no item (LongPressTime) faz o mesmo enquanto o
--     dedo estiver nele. Tocar/clicar seleciona e fixa o tooltip, com a comparação (Q18) — menos com
--     a forja aberta, onde o clique põe o item na forja e só Shift/toque longo comparam —, + botões Equipar/Desequipar/Jogar no chão (TooltipFocus decide qual mostrar).
--     Clique direito equipa/desequipa. Clicar num item também avisa `itemActivated` (a forja usa
--     para pôr o item nela).
--   • Encaixado (`setDocked`): com a forja aberta, a janela vai para a metade direita (Attributes
--     Docked*); fora disso, volta ao lugar do Studio. Encaixada e estreita (celular) fica compacta:
--     sem a coluna de atributos e sem tooltip (TooltipLayout.isCompact).
--   • Arrastar (mouse e toque, um só tratador de ponteiro): fantasma segue o dedo; ao soltar,
--     DropTarget decide célula, slot, outra tela que recebe itens (`addReceiver`: a forja) ou fora
--     das janelas (= chão, Q16) e valida com as mesmas InventoryRules do servidor antes de pedir.
--   • `setAwayItem`: o item que está na forja aparece como um lugar vago na mochila; `beginTakeBack`
--     o arrasta de lá de volta (DropTarget.takeBack).
-- O servidor decide e devolve o snapshot `Inventory`; aqui só desenhamos.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local EquipmentSlots = require(ReplicatedStorage.Shared.Domains.Items.Data.EquipmentSlots)
local InventoryRules = require(ReplicatedStorage.Shared.Domains.Items.InventoryRules)
local ItemFactory = require(ReplicatedStorage.Shared.Domains.Items.ItemFactory)
local ItemText = require(ReplicatedStorage.Shared.Domains.Items.ItemText)
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local StatText = require(ReplicatedStorage.Shared.Domains.Progression.StatText)

local DragPointer = require(script.Parent.DragPointer)
local DropTarget = require(script.Parent.DropTarget)
local TooltipFocus = require(script.Parent.TooltipFocus)
local TooltipLayout = require(script.Parent.TooltipLayout)

type Item = ItemTypes.ItemInstance
type Place = DropTarget.Place

-- Attributes de Config.ItemIcons: um id de imagem por `iconKey` de EquipmentSlots, mais
-- `Unknown` para item com base fora dos dados.
local ICON_SPEC: Attributes.Spec = { Unknown = { default = "" } }
for _, slotDef in EquipmentSlots do
	ICON_SPEC[slotDef.iconKey] = { default = "" }
end
table.freeze(ICON_SPEC)

local InventoryPanelController = {
	name = "InventoryPanelController",
	-- Peças que o código procura no painel (o StudioAssets.spec confere).
	PARTS = table.freeze({
		Window = "GuiObject",
		CloseButton = "GuiButton",
		Equipment = "GuiObject",
		Grid = "GuiObject",
		Stats = "GuiObject",
		StatsHeader = "GuiObject",
		Hint = "GuiObject",
		ActionBar = "GuiObject",
		EquipButton = "GuiButton",
		UnequipButton = "GuiButton",
		DropButton = "GuiButton",
		Message = "TextLabel",
		Templates = "Folder",
	} :: { [string]: string }),
	TEMPLATE_PARTS = table.freeze({
		ItemCell = {
			Icon = "ImageLabel",
			SlotLabel = "TextLabel",
			Selected = "GuiObject",
			Border = "UIStroke",
		},
		Tooltip = {
			Header = "TextLabel",
			NameLabel = "TextLabel",
			InfoLabel = "TextLabel",
			RequirementLabel = "TextLabel",
			FooterLabel = "TextLabel",
			Lines = "GuiObject",
			Border = "UIStroke",
			Image = "ImageLabel", -- imagem do item, embaixo do texto
			ImageBorder = "UIStroke", -- moldura da imagem, cor da raridade
		},
		AffixLine = {},
		StatRow = {
			NameLabel = "TextLabel",
			ValueLabel = "TextLabel",
		},
	} :: { [string]: { [string]: string } }),
	-- Attributes do ScreenGui InventoryPanel.
	SPEC = table.freeze({
		MessageDuration = { default = 2.5, min = 0.1 }, -- segundos que o aviso fica na tela
		DragThreshold = { default = 10, min = 0 }, -- pixels até um toque virar arrastar
		LongPressTime = { default = 0.4, min = 0.1 }, -- segundos de dedo parado até o toque longo comparar
		TooltipGap = { default = 8, min = 0 }, -- pixels entre a célula e os tooltips
		GhostTransparency = { default = 0.35, min = 0, max = 1 },
		EmptySlotIconTransparency = { default = 0.75, min = 0, max = 1 }, -- ícone do slot vazio
		ImplicitColor = { default = Color3.fromRGB(200, 200, 200) },
		AffixColor = { default = Color3.fromRGB(140, 180, 255) },
		RequirementFailColor = { default = Color3.fromRGB(255, 90, 90) },
		-- Janela encaixada ao lado da forja (metade direita).
		DockedPosition = { default = UDim2.new(0.5, 6, 0.5, 0) },
		DockedAnchorPoint = { default = Vector2.new(0, 0.5) },
		DockedSize = { default = UDim2.new(0.5, -18, 1, -12) },
		CompactWidth = { default = 440, min = 0 }, -- encaixada mais estreita que isto (pixels) = compacta
		CompactGridSize = { default = UDim2.new(0.76, -16, 1, -76) }, -- mochila sem a coluna de atributos
	} :: Attributes.Spec),
	ICON_SPEC = ICON_SPEC,
	-- ReplicatedStorage.Config.<nome>
	ICON_CONFIG = "ItemIcons",
	RARITY_CONFIG = "Loot", -- cores por raridade (<Raridade>Color), as mesmas do rótulo no chão
	TOOLTIP_NAMES = table.freeze({ "Tooltip", "CompareTooltip" }),
	-- (uid) — o jogador clicou/tocou num item (mochila ou equipado), sem arrastar.
	itemActivated = Signal.new() :: Signal.Signal<string>,
	-- (aberto) — a tela abriu ou fechou.
	openChanged = Signal.new() :: Signal.Signal<boolean>,
}

type InventoryController = typeof(require(script.Parent.InventoryController))
type ProgressionController = typeof(require(script.Parent.Parent.Progression.ProgressionController))
type InputController = typeof(require(script.Parent.Parent.Input.InputController))

type Cell = {
	button: GuiButton,
	place: Place,
}

type Press = {
	place: Place,
	receiver: string?, -- arrastando um item que está em outra tela (beginTakeBack)
	input: InputObject,
	start: Vector2,
	dragging: boolean,
	longPressed: boolean, -- o toque longo já disparou (soltar não seleciona nem ativa)
	tracked: boolean, -- já veio um evento com o mesmo InputObject (aparelho real)
}

local ctx: Lifecycle.Context
local inventory: InventoryController
local progression: ProgressionController
local gui: ScreenGui?
local settings: { [string]: any } = {}
local icons: { [string]: any } = {}
local rarityColors: { [string]: any } = {}
local cells: { Cell } = {}
local tooltips: { Frame } = {}
local statRows: { Instance } = {}
local selectedUid: string? = nil
local hoveredPlace: Place? = nil -- célula sob o mouse (com ou sem item)
local shiftDown = false -- Shift apertado (o toque longo vem de `press`, ver TooltipFocus.compareActive)
local press: Press? = nil
-- Dedos na tela (DragPointer): o do analógico não pode roubar o arrastar.
local touches: DragPointer.Touches = {}
local ghost: GuiObject? = nil
local messageToken = 0
local emptyBorderColor = Color3.new(1, 1, 1)
local docked = false
-- Outras telas que recebem um item solto em cima delas (addReceiver).
type Receiver = { openWindow: () -> GuiObject?, onItem: (uid: string) -> (), onTaken: () -> () }
local receivers: { [string]: Receiver } = {}
-- Item da mochila que está em outra tela (setAwayItem): continua na célula, desenhada como vaga.
local awayUid: string? = nil
type WindowLayout = { position: UDim2, anchor: Vector2, size: UDim2 }
-- Lugar da janela feito no Studio (volta para ele ao desencaixar).
local homeLayout: WindowLayout? = nil
local homeGridSize: UDim2? = nil
local compact = false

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

local function template(name: string): any
	local panel = gui :: ScreenGui
	local templates = find(panel, "Templates", "Folder")
	local found = templates and templates:FindFirstChild(name)
	if not found or not found:IsA("GuiObject") then
		warn(`[InventoryPanel] template {name} não encontrado em InventoryPanel.Templates`)
		return nil
	end
	return found
end

local function readConfig()
	local panel = gui
	if panel then
		settings = Attributes.read(panel, InventoryPanelController.SPEC)
	end
	local config = ReplicatedStorage:FindFirstChild("Config")
	local iconConfig = config and config:FindFirstChild(InventoryPanelController.ICON_CONFIG)
	icons = if iconConfig then Attributes.read(iconConfig, ICON_SPEC) else {}
	local rarityConfig = config and config:FindFirstChild(InventoryPanelController.RARITY_CONFIG)
	rarityColors = if rarityConfig then rarityConfig:GetAttributes() else {}
end

local function rarityColor(rarity: string): Color3
	local color = rarityColors[`{rarity}Color`]
	return if typeof(color) == "Color3" then color else Color3.new(1, 1, 1)
end

local function iconFor(item: Item?, slot: ItemTypes.SlotId?): string
	local slotId = if item then ItemFactory.slotOf(item) else slot
	for _, def in EquipmentSlots do
		if def.id == slotId then
			return icons[def.iconKey] or ""
		end
	end
	return if item then icons.Unknown or "" else ""
end

local function showMessage(text: string)
	local panel = gui
	local message = panel and find(panel, "Message", "TextLabel")
	if not message then
		return
	end
	messageToken += 1
	local token = messageToken
	message.Text = text
	message.Visible = true
	task.delay(settings.MessageDuration or 2.5, function()
		if token == messageToken then
			message.Visible = false
		end
	end)
end

local function itemAt(place: Place): Item?
	local state = inventory.state
	if place.kind == "Cell" then
		local entry = state.inventory[place.cell]
		return if entry then entry :: Item else nil
	end
	return state.equipment[place.slot]
end

local function selectedPlace(): (Item?, Place?)
	local uid = selectedUid
	if not uid then
		return nil, nil
	end
	local item, cell, slot = InventoryRules.find(inventory.state, uid)
	if item and cell then
		return item, { kind = "Cell", cell = cell }
	elseif item and slot then
		return item, { kind = "Slot", slot = slot }
	end
	return nil, nil
end

local function rectOf(object: GuiObject): DropTarget.Rect
	return { position = object.AbsolutePosition, size = object.AbsoluteSize }
end

local function cellFor(place: Place): Cell?
	for _, cell in cells do
		local p = cell.place
		if
			(p.kind == "Cell" and place.kind == "Cell" and p.cell == place.cell)
			or (p.kind == "Slot" and place.kind == "Slot" and p.slot == place.slot)
		then
			return cell
		end
	end
	return nil
end

-- Pedido validado → servidor; recusa local → mesma mensagem que o servidor daria.
local function perform(intent: DropTarget.Intent)
	if intent.action == "Equip" then
		inventory.equip(intent.uid)
	elseif intent.action == "Unequip" then
		inventory.unequip(intent.slot, intent.cell)
	elseif intent.action == "Move" then
		inventory.move(intent.uid, intent.cell)
	elseif intent.action == "Drop" then
		inventory.drop(intent.uid)
		if selectedUid == intent.uid then
			selectedUid = nil
		end
	elseif intent.action == "Give" then
		selectedUid = nil -- o item foi para a outra tela: sem tooltip fixo por cima da mochila
		local receiver = receivers[intent.receiver]
		if receiver then
			receiver.onItem(intent.uid)
		end
	elseif intent.action == "Reject" then
		showMessage(Strings.get(`inventory.error.{intent.code}`))
	end
end

-- Equipar (item da mochila) ou desequipar para a primeira célula livre (item equipado).
local function quickAction(place: Place)
	local item = itemAt(place)
	if not item then
		return
	end
	if place.kind == "Slot" then
		local ok, code = InventoryRules.unequip(InventoryRules.clone(inventory.state), place.slot, 0)
		perform(
			if ok then { action = "Unequip", slot = place.slot, cell = 0 } else { action = "Reject", code = code or "" }
		)
		return
	end
	local slot = ItemFactory.slotOf(item)
	if not slot then
		perform({ action = "Reject", code = "UnknownBase" })
		return
	end
	local drop: DropTarget.Drop = { kind = "Place", place = { kind = "Slot", slot = slot } }
	perform(DropTarget.intent(inventory.state, place, drop, progression.level))
end

---------------------------------------------------------------------------- desenho

local function drawCell(cell: Cell)
	local item = itemAt(cell.place)
	local button = cell.button
	local icon = find(button, "Icon", "ImageLabel") :: ImageLabel
	local slotLabel = find(button, "SlotLabel", "TextLabel") :: TextLabel
	local border = find(button, "Border", "UIStroke") :: UIStroke
	local selected = find(button, "Selected", "GuiObject") :: GuiObject
	local slot = if cell.place.kind == "Slot" then cell.place.slot else nil
	local away = item ~= nil and item.uid == awayUid

	if icon then
		icon.Image = iconFor(item, slot)
		icon.ImageTransparency = if item and not away then 0 else settings.EmptySlotIconTransparency
		icon.Visible = icon.Image ~= ""
	end
	if slotLabel then
		-- Sem imagem (asset faltando ou base desconhecida): o nome do item, ou o do slot vazio.
		local noImage = not icon or icon.Image == ""
		slotLabel.Visible = false
		if item and noImage then
			slotLabel.Text = ItemText.describe(item).name
			slotLabel.Visible = true
		elseif not item and slot and noImage then
			for _, def in EquipmentSlots do
				if def.id == slot then
					slotLabel.Text = Strings.get(def.displayNameKey)
				end
			end
			slotLabel.Visible = true
		end
	end
	if border then
		border.Color = if item and not away then rarityColor(ItemText.describe(item).rarity) else emptyBorderColor
	end
	if selected then
		selected.Visible = item ~= nil and not away and item.uid == selectedUid
	end
end

local function fillTooltip(frame: Frame, item: Item, compare: boolean)
	local desc = ItemText.describe(item)
	local header = find(frame, "Header", "TextLabel") :: TextLabel
	header.Visible = compare
	header.Text = Strings.get("inventory.equipped")
	local name = find(frame, "NameLabel", "TextLabel") :: TextLabel
	name.Text = desc.name
	name.TextColor3 = rarityColor(desc.rarity)
	find(frame, "InfoLabel", "TextLabel").Text = desc.info
	local requirement = find(frame, "RequirementLabel", "TextLabel") :: TextLabel
	local levelReq = ItemFactory.levelReq(item)
	requirement.Visible = desc.requirement ~= nil
	requirement.Text = desc.requirement or ""
	if levelReq and progression.level < levelReq then
		requirement.TextColor3 = settings.RequirementFailColor
	else
		requirement.TextColor3 = settings.ImplicitColor
	end
	find(frame, "FooterLabel", "TextLabel").Text = `{desc.itemLevel}\n{desc.forgePotential}`
	find(frame, "Border", "UIStroke").Color = rarityColor(desc.rarity)
	local image = find(frame, "Image", "ImageLabel") :: ImageLabel?
	if image then
		image.Image = iconFor(item, nil)
		image.Visible = image.Image ~= ""
		local imageBorder = find(image, "ImageBorder", "UIStroke") :: UIStroke?
		if imageBorder then
			imageBorder.Color = rarityColor(desc.rarity)
		end
	end

	local lines = find(frame, "Lines", "GuiObject") :: GuiObject
	for _, child in lines:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local lineTemplate = template("AffixLine")
	if lineTemplate then
		for order, line in desc.lines do
			local label = lineTemplate:Clone()
			label.Name = `Line{order}`
			label.LayoutOrder = order
			label.Text = line.text
			label.TextColor3 = if line.kind == "Implicit" then settings.ImplicitColor else settings.AffixColor
			label.Visible = true
			label.Parent = lines
		end
	end
end

local function placeTooltips(anchor: GuiObject)
	local panel = gui
	if not panel then
		return
	end
	local shown: { Frame } = {}
	local sizes: { Vector2 } = {}
	for _, frame in tooltips do
		if frame.Visible then
			table.insert(shown, frame)
			table.insert(sizes, frame.AbsoluteSize)
		end
	end
	local origin = panel.AbsolutePosition
	local positions = TooltipLayout.place(
		{ position = anchor.AbsolutePosition - origin, size = anchor.AbsoluteSize },
		sizes,
		panel.AbsoluteSize,
		settings.TooltipGap
	)
	for index, frame in shown do
		frame.Position = UDim2.fromOffset(positions[index].X, positions[index].Y)
	end
end

local function focus(): TooltipFocus.Focus?
	local _, selected = selectedPlace()
	local current = press
	local compareHeld = TooltipFocus.compareActive(shiftDown, current)
	-- Toque longo: o dedo no item faz o papel do mouse em cima dele.
	local hovered = if current ~= nil
			and current.longPressed
			and not current.dragging
		then current.place
		else hoveredPlace
	return TooltipFocus.resolve({
		hovered = if hovered and itemAt(hovered) then hovered else nil,
		selected = selected,
		dragging = current ~= nil and current.dragging,
		compareHeld = compareHeld,
		pinCompare = not docked,
	})
end

local function placeFocusedTooltips()
	local current = focus()
	local cell = current and cellFor(current.place)
	if cell then
		placeTooltips(cell.button)
	end
end

local function drawTooltips()
	local current = if compact and not TooltipFocus.compareActive(shiftDown, press) then nil else focus()
	local item = current and itemAt(current.place)
	local main, compare = tooltips[1], tooltips[2]
	local equipped: Item? = nil
	if item and current and current.compare and current.place.kind == "Cell" then
		local slot = ItemFactory.slotOf(item)
		equipped = if slot then inventory.state.equipment[slot] else nil
	end
	if main then
		main.Visible = item ~= nil
		if item then
			fillTooltip(main, item, false)
		end
	end
	if compare then
		compare.Visible = equipped ~= nil
		if equipped then
			fillTooltip(compare, equipped, true)
		end
	end
	if item then
		-- AutomaticSize só acerta o tamanho no próximo quadro de layout.
		task.defer(placeFocusedTooltips)
	end
end

local function drawSelection()
	local item, place = selectedPlace()
	if not item then
		selectedUid = nil
	end

	local panel = gui :: ScreenGui
	local equipButton = find(panel, "EquipButton", "GuiButton")
	local unequipButton = find(panel, "UnequipButton", "GuiButton")
	local dropButton = find(panel, "DropButton", "GuiButton")
	local inBag = item ~= nil and place ~= nil and place.kind == "Cell"
	if equipButton then
		equipButton.Visible = inBag and ItemFactory.slotOf(item :: Item) ~= nil
	end
	if unequipButton then
		unequipButton.Visible = item ~= nil and place ~= nil and place.kind == "Slot"
	end
	if dropButton then
		dropButton.Visible = item ~= nil
	end
	drawTooltips()
end

local function drawStats()
	local panel = gui
	local container = panel and find(panel, "Stats", "GuiObject")
	local rowTemplate = container and template("StatRow")
	if not container or not rowTemplate then
		return
	end
	for _, row in statRows do
		row:Destroy()
	end
	table.clear(statRows)
	for order, row in StatText.rows(inventory.stats) do
		local clone = rowTemplate:Clone()
		clone.Name = row.stat
		clone.LayoutOrder = order
		find(clone, "NameLabel", "TextLabel").Text = row.label
		find(clone, "ValueLabel", "TextLabel").Text = row.value
		clone.Visible = true
		clone.Parent = container
		table.insert(statRows, clone)
	end
end

local function redraw()
	local panel = gui
	if not panel or not panel.Enabled then
		return
	end
	for _, cell in cells do
		drawCell(cell)
	end
	drawSelection()
end

---------------------------------------------------------------------------- ponteiro

local function isPointer(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function stopDrag()
	local current = ghost
	if current then
		current:Destroy()
	end
	ghost = nil
	press = nil
end

local function moveGhost(position: Vector2)
	local current = ghost
	local panel = gui
	if current and panel then
		local local_ = position - panel.AbsolutePosition
		current.Position = UDim2.fromOffset(local_.X, local_.Y)
	end
end

local function startDrag(current: Press)
	current.dragging = true
	local source = cellFor(current.place)
	local panel = gui
	if not source or not panel then
		return
	end
	local clone = source.button:Clone() :: GuiObject
	clone.Name = "DragGhost"
	clone.AnchorPoint = Vector2.new(0.5, 0.5)
	clone.Size = UDim2.fromOffset(source.button.AbsoluteSize.X, source.button.AbsoluteSize.Y)
	clone.ZIndex = 50
	clone.Active = false
	if clone:IsA("GuiButton") then
		clone.AutoButtonColor = false
	end
	clone.BackgroundTransparency = math.max(clone.BackgroundTransparency, settings.GhostTransparency)
	-- O item que está em outra tela tem a célula desenhada como vaga: a cor da raridade volta aqui.
	local item = itemAt(current.place)
	local border = find(clone, "Border", "UIStroke") :: UIStroke?
	if item and border then
		border.Color = rarityColor(ItemText.describe(item).rarity)
	end
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("GuiObject") then
			descendant.ZIndex = 51
		end
		if descendant:IsA("ImageLabel") then
			descendant.ImageTransparency = settings.GhostTransparency
		end
	end
	clone.Parent = panel
	ghost = clone
	drawTooltips() -- arrastando, o hover não vale
end

local function dropAt(panel: ScreenGui, position: Vector2): DropTarget.Drop
	local targets: { DropTarget.Target } = {}
	for _, cell in cells do
		table.insert(targets, { place = cell.place, rect = rectOf(cell.button) })
	end
	local windows: { DropTarget.Rect } = { rectOf(find(panel, "Window", "GuiObject") :: GuiObject) }
	local open: { DropTarget.Receiver } = {}
	for id, receiver in receivers do
		local window = receiver.openWindow()
		if window then
			table.insert(open, { id = id, rect = rectOf(window) })
		end
	end
	return DropTarget.find(position, targets, windows, open)
end

-- Célula sob o mouse (mesma busca do arrastar). Só redesenha quando muda de célula.
local function hoverAt(position: Vector2?)
	local panel = gui
	local found: Place? = nil
	if position and panel and panel.Enabled then
		local drop = dropAt(panel, position)
		if drop.kind == "Place" then
			found = drop.place
		end
	end
	local previous = hoveredPlace
	local same = if found and previous then DropTarget.samePlace(found, previous) else found == previous
	if not same then
		hoveredPlace = found
		drawTooltips()
	end
end

local function finishDrag(position: Vector2)
	local current = press
	local panel = gui
	if not current or not panel then
		return
	end
	local drop = dropAt(panel, position)
	local receiver = if current.receiver then receivers[current.receiver] else nil
	if not receiver then
		perform(DropTarget.intent(inventory.state, current.place, drop, progression.level))
		return
	end
	local taken, intent = DropTarget.takeBack(inventory.state, current.place, drop, progression.level)
	perform(intent)
	if taken then
		receiver.onTaken()
	end
end

local function beginPress(place: Place, input: InputObject, receiver: string?)
	if not isPointer(input) or press then
		return
	end
	local started: Press = {
		place = place,
		receiver = receiver,
		input = input,
		start = Vector2.new(input.Position.X, input.Position.Y),
		dragging = false,
		longPressed = false,
		tracked = false,
	}
	press = started
	if input.UserInputType == Enum.UserInputType.Touch then
		local startedAt = os.clock()
		task.delay(settings.LongPressTime, function()
			-- Só vale se este mesmo toque ainda está parado no item.
			if press ~= started or not itemAt(started.place) then
				return
			end
			if
				TooltipFocus.longPressDue(
					os.clock() - startedAt,
					settings.LongPressTime,
					started.dragging,
					started.longPressed
				)
			then
				started.longPressed = true
				drawTooltips()
			end
		end)
	end
end

local function onCellInput(place: Place, input: InputObject)
	if input.UserInputState ~= Enum.UserInputState.Begin then
		return
	end
	if input.UserInputType == Enum.UserInputType.Touch then
		hoveredPlace = nil -- toque não tem hover; o tooltip é o da seleção
	end
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		quickAction(place)
	else
		beginPress(place, input)
	end
end

local function onPointerMoved(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		hoverAt(Vector2.new(input.Position.X, input.Position.Y))
	end
	local current = press
	if not current then
		return
	end
	if not DragPointer.matches(current, touches, input, Enum.UserInputType.MouseMovement) then
		return
	end
	local position = Vector2.new(input.Position.X, input.Position.Y)
	if
		not current.dragging
		and itemAt(current.place)
		and (position - current.start).Magnitude > settings.DragThreshold
	then
		startDrag(current)
	end
	if current.dragging then
		moveGhost(position)
	end
end

local function onPointerEnded(input: InputObject)
	local current = press
	if not current or not DragPointer.matches(current, touches, input, Enum.UserInputType.MouseButton1) then
		return
	end
	local position = Vector2.new(input.Position.X, input.Position.Y)
	if current.dragging then
		finishDrag(position)
	elseif current.longPressed then
		-- Toque longo só compara: soltar não seleciona nem manda o item para a forja. (Nada a
		-- desligar: a comparação é derivada de `press`, que stopDrag zera logo abaixo.)
	elseif not current.receiver then
		-- Toque/clique sem arrastar: seleciona (de novo no mesmo item = desmarca).
		local item = itemAt(current.place)
		selectedUid = if item and item.uid ~= selectedUid then item.uid else nil
		if item then
			InventoryPanelController.itemActivated:fire(item.uid)
		end
	end
	stopDrag()
	redraw()
end

---------------------------------------------------------------------------- montagem

local function addCell(parent: Instance, place: Place, name: string, order: number)
	local cellTemplate = template("ItemCell")
	if not cellTemplate then
		return
	end
	local button = cellTemplate:Clone() :: GuiButton
	button.Name = name
	button.LayoutOrder = order
	button.Visible = true
	button.Parent = parent
	button.InputBegan:Connect(function(input: InputObject)
		onCellInput(place, input)
	end)
	table.insert(cells, { button = button, place = place })
end

-- Cor da borda de uma célula vazia = a do molde (o designer escolhe no Studio).
local function cellTemplateBorder(panel: ScreenGui): UIStroke?
	local templates = find(panel, "Templates", "Folder")
	local cellTemplate = templates and templates:FindFirstChild("ItemCell")
	return cellTemplate and find(cellTemplate, "Border", "UIStroke")
end

local function build(panel: ScreenGui)
	local equipment = find(panel, "Equipment", "GuiObject")
	local grid = find(panel, "Grid", "GuiObject")
	if equipment then
		for order, slotDef in EquipmentSlots do
			addCell(equipment, { kind = "Slot", slot = slotDef.id }, slotDef.id, order)
		end
	end
	if grid then
		for index = 1, #inventory.state.inventory do
			addCell(grid, { kind = "Cell", cell = index }, `Cell{index}`, index)
		end
	end
	local tooltipTemplate = template("Tooltip")
	if tooltipTemplate then
		for _, name in InventoryPanelController.TOOLTIP_NAMES do
			local clone = tooltipTemplate:Clone()
			clone.Name = name
			clone.Visible = false
			clone.Parent = panel
			clone:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeFocusedTooltips)
			table.insert(tooltips, clone)
		end
	end
	local border = cellTemplateBorder(panel)
	if border then
		emptyBorderColor = border.Color
	end
end

function InventoryPanelController.isOpen(): boolean
	return gui ~= nil and (gui :: ScreenGui).Enabled
end

local function applyCompact()
	local panel = gui
	local window: GuiObject? = panel and find(panel, "Window", "GuiObject")
	local grid: GuiObject? = window and find(window, "Grid", "GuiObject")
	if not window or not grid then
		return
	end
	local home: UDim2 = homeGridSize or grid.Size
	homeGridSize = home
	compact = TooltipLayout.isCompact(docked, window.AbsoluteSize.X, settings.CompactWidth)
	grid.Size = if compact then settings.CompactGridSize else home
	for _, name in { "Stats", "StatsHeader", "Hint" } do
		local object = find(window, name, "GuiObject")
		if object then
			object.Visible = not compact
		end
	end
	if InventoryPanelController.isOpen() then
		drawTooltips()
	end
end

local function applyDock()
	local panel = gui
	local window: GuiObject? = panel and find(panel, "Window", "GuiObject")
	if not window then
		return
	end
	local home: WindowLayout = homeLayout
		or { position = window.Position, anchor = window.AnchorPoint, size = window.Size }
	homeLayout = home
	window.Position = if docked then settings.DockedPosition else home.position
	window.AnchorPoint = if docked then settings.DockedAnchorPoint else home.anchor
	window.Size = if docked then settings.DockedSize else home.size
	applyCompact()
end

-- Outra tela aberta junto com o inventário (a forja): soltar um item em cima dela o entrega a ela.
-- `openWindow` devolve a janela, ou nil com a tela fechada; `onItem` recebe o uid do item; `onTaken`
-- avisa que o item foi arrastado de volta (beginTakeBack).
function InventoryPanelController.addReceiver(
	id: string,
	openWindow: () -> GuiObject?,
	onItem: (uid: string) -> (),
	onTaken: () -> ()
)
	receivers[id] = { openWindow = openWindow, onItem = onItem, onTaken = onTaken }
end

-- O jogador apertou o item `uid` na tela `receiver`: daqui em diante é o mesmo arrastar da mochila.
function InventoryPanelController.beginTakeBack(receiver: string, uid: string, input: InputObject)
	local _, cell = InventoryRules.find(inventory.state, uid)
	if cell and input.UserInputState == Enum.UserInputState.Begin then
		beginPress({ kind = "Cell", cell = cell }, input, receiver)
	end
end

-- O item que está em outra tela (a forja): a célula dele aparece vaga. nil = nenhum. Só visual: o
-- item continua na mochila, então fechar a tela ou cair não perde nada.
function InventoryPanelController.setAwayItem(uid: string?)
	if uid ~= awayUid then
		awayUid = uid
		redraw()
	end
end

-- Encaixa a janela ao lado da forja (true) ou devolve ao lugar do Studio (false).
function InventoryPanelController.setDocked(value: boolean)
	docked = value
	applyDock()
	if InventoryPanelController.isOpen() then
		task.defer(placeFocusedTooltips)
	end
end

function InventoryPanelController.setOpen(open: boolean)
	local panel = gui
	if not panel then
		return
	end
	local changed = panel.Enabled ~= open
	panel.Enabled = open
	stopDrag()
	selectedUid = nil
	hoveredPlace = nil
	if open then
		readConfig()
		applyDock()
		drawStats()
		redraw()
	end
	if changed then
		InventoryPanelController.openChanged:fire(open)
	end
end

local function bindButtons(panel: ScreenGui)
	local function onActivated(name: string, handler: () -> ())
		local button = find(panel, name, "GuiButton")
		if button then
			button.Activated:Connect(handler)
		end
	end
	onActivated("CloseButton", function()
		InventoryPanelController.setOpen(false)
	end)
	onActivated("EquipButton", function()
		local _, place = selectedPlace()
		if place then
			quickAction(place)
		end
	end)
	onActivated("UnequipButton", function()
		local _, place = selectedPlace()
		if place and place.kind == "Slot" then
			quickAction(place)
		end
	end)
	onActivated("DropButton", function()
		local item = selectedPlace()
		if item then
			perform({ action = "Drop", uid = item.uid })
			redraw()
		end
	end)
end

function InventoryPanelController:init(context)
	ctx = context
end

function InventoryPanelController:start()
	inventory = ctx.get("InventoryController")
	progression = ctx.get("ProgressionController")
	local input: InputController = ctx.get("InputController")

	task.spawn(function()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		local found = playerGui:WaitForChild("InventoryPanel", 10)
		if not found or not found:IsA("ScreenGui") then
			warn("[InventoryPanelController] StarterGui.InventoryPanel não encontrado; sem tela de inventário")
			return
		end
		gui = found
		found.Enabled = false
		readConfig()
		applyStringKeys(found)
		build(found)
		bindButtons(found)
		-- O tamanho real só sai no próximo layout, e muda ao girar o aparelho.
		local window = find(found, "Window", "GuiObject")
		if window then
			window:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyCompact)
		end
	end)

	UserInputService.InputBegan:Connect(function(pointer: InputObject)
		DragPointer.began(touches, pointer)
	end)
	UserInputService.InputChanged:Connect(onPointerMoved)
	UserInputService.InputEnded:Connect(function(pointer: InputObject)
		onPointerEnded(pointer)
		DragPointer.ended(touches, pointer)
	end)
	-- Shift (qualquer lado) liga a comparação do hover enquanto estiver apertado.
	local function onShift(key: InputObject)
		if key.KeyCode ~= Enum.KeyCode.LeftShift and key.KeyCode ~= Enum.KeyCode.RightShift then
			return
		end
		local held = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
			or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
		if held ~= shiftDown then
			shiftDown = held
			if InventoryPanelController.isOpen() then
				drawTooltips()
			end
		end
	end
	UserInputService.InputBegan:Connect(onShift)
	UserInputService.InputEnded:Connect(onShift)
	input.action:connect(function(action: string)
		if action == "InventoryPanel" then
			InventoryPanelController.setOpen(not InventoryPanelController.isOpen())
		end
	end)
	inventory.changed:connect(redraw)
	inventory.statsChanged:connect(function()
		if InventoryPanelController.isOpen() then
			drawStats()
		end
	end)
	progression.changed:connect(redraw)
	inventory.rejected:connect(function(code: string)
		showMessage(Strings.get(`inventory.error.{code}`))
		redraw()
	end)
end

return InventoryPanelController
