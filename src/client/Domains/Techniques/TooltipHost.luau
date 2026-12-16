--!strict
-- Tooltip dos painéis de técnicas (SupportPanel, UnlockPanel, HUD). Um host por tela: clona o
-- molde `Templates.Tooltip` (feito no Studio, §16) uma vez, mostra o conteúdo do id escolhido ao
-- lado do cartão e o posiciona com TooltipLayout (mesma conta do tooltip dos itens).
--   • quem decide o id é TooltipPin (PC: hover mostra; celular: segurar o dedo no cartão mostra
--     enquanto segura, tocar rápido não abre tooltip — TooltipConfig);
--   • os painéis destroem e recriam os cartões a cada redesenho, então o host guarda só ids: cada
--     redesenho chama `beginRedraw`, `bind` em cada cartão novo e `endRedraw`, que mostra de novo
--     (conteúdo atualizado) ou solta o que sumiu;
--   • no toque o hover é ignorado (o MouseEnter de um toque nunca é desfeito pelo MouseLeave).
local UserInputService = game:GetService("UserInputService")

local TooltipLayout = require(script.Parent.Parent.Items.TooltipLayout)
local TooltipConfig = require(script.Parent.TooltipConfig)
local TooltipPin = require(script.Parent.TooltipPin)

export type Content = {
	name: string,
	info: string,
	body: { string },
	effects: { string },
}

export type Host = {
	gui: ScreenGui,
	describe: (id: string) -> Content?,
	state: TooltipPin.State,
	anchors: { [string]: GuiObject },
	tooltip: GuiObject?,
	shownId: string?,
	sizeConnection: RBXScriptConnection?,
	pressInput: InputObject?, -- o toque que está segurando um cartão (nil = nenhum)
	lastHold: string?, -- cartão do último toque longo (guarda do clique que chega ao soltar)
}

local TooltipHost = {
	-- Peças do molde `Tooltip` (o StudioAssets.spec confere nas três telas).
	PARTS = table.freeze({
		NameLabel = "TextLabel",
		InfoLabel = "TextLabel",
		BodyLabel = "TextLabel",
		EffectsLabel = "TextLabel",
	} :: { [string]: string }),
	-- Espaço entre o cartão e o tooltip (px).
	GAP = 8,
}

local function find(parent: Instance, name: string): TextLabel
	return parent:FindFirstChild(name, true) :: TextLabel
end

function TooltipHost.new(gui: ScreenGui, describe: (id: string) -> Content?): Host
	local templates = gui:FindFirstChild("Templates")
	local template = templates and templates:FindFirstChild("Tooltip")
	local tooltip: GuiObject? = nil
	if template and template:IsA("GuiObject") then
		tooltip = template:Clone()
		local clone = tooltip :: GuiObject
		clone.Visible = false
		clone.Parent = gui
	else
		warn(`[TooltipHost] {gui.Name}.Templates.Tooltip não encontrado; sem tooltips nesta tela`)
	end
	local host: Host = {
		gui = gui,
		describe = describe,
		state = TooltipPin.new(),
		anchors = {},
		tooltip = tooltip,
		shownId = nil,
		sizeConnection = nil,
		pressInput = nil,
		lastHold = nil,
	}
	-- Soltar o dedo (em qualquer lugar, mesmo com o cartão já apagado pelo redesenho) ou perder o
	-- foco da janela encerra o toque longo.
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input == host.pressInput then
			TooltipHost.endHold(host)
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		TooltipHost.endHold(host)
	end)
	return host
end

local function isTouchInput(): boolean
	return UserInputService:GetLastInputType() == Enum.UserInputType.Touch
end

local function place(host: Host, anchor: GuiObject)
	local tooltip = host.tooltip
	if not tooltip then
		return
	end
	local origin = host.gui.AbsolutePosition
	local positions = TooltipLayout.place(
		{ position = anchor.AbsolutePosition - origin, size = anchor.AbsoluteSize },
		{ tooltip.AbsoluteSize },
		host.gui.AbsoluteSize,
		TooltipHost.GAP
	)
	tooltip.Position = UDim2.fromOffset(positions[1].X, positions[1].Y)
end

local function setText(label: TextLabel, text: string)
	label.Text = text
	label.Visible = text ~= ""
end

function TooltipHost.hide(host: Host)
	host.shownId = nil
	if host.sizeConnection then
		host.sizeConnection:Disconnect()
		host.sizeConnection = nil
	end
	if host.tooltip then
		host.tooltip.Visible = false
	end
end

-- Mostra (ou atualiza) o tooltip do id resolvido; esconde se não há id ou o cartão não existe.
function TooltipHost.refresh(host: Host)
	local tooltip = host.tooltip
	local id = TooltipPin.resolve(host.state)
	local anchor = id and host.anchors[id]
	local content = id and host.describe(id)
	if not tooltip or not id or not anchor or not content then
		TooltipHost.hide(host)
		return
	end
	setText(find(tooltip, "NameLabel"), content.name)
	setText(find(tooltip, "InfoLabel"), content.info)
	setText(find(tooltip, "BodyLabel"), table.concat(content.body, "\n"))
	setText(find(tooltip, "EffectsLabel"), table.concat(content.effects, "\n"))
	tooltip.Visible = true
	host.shownId = id
	place(host, anchor)
	-- O tamanho só assenta depois do layout automático: reposiciona quando mudar.
	if host.sizeConnection then
		host.sizeConnection:Disconnect()
	end
	host.sizeConnection = tooltip:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		local current = host.shownId and host.anchors[host.shownId]
		if current then
			place(host, current)
		end
	end)
end

-- O painel vai apagar os cartões: esquece as âncoras antigas.
function TooltipHost.beginRedraw(host: Host)
	table.clear(host.anchors)
end

function TooltipHost.endHold(host: Host)
	host.pressInput = nil
	if host.state.held then
		host.state = TooltipPin.release(host.state)
		TooltipHost.refresh(host)
		task.delay(TooltipConfig.CLICK_GUARD, function()
			host.lastHold = nil
		end)
	end
end

-- O Activated que acabou de chegar é o fim de um toque longo (e não deve escolher nada)?
function TooltipHost.consumeHold(host: Host, id: string): boolean
	return host.lastHold == id
end

-- Toque que começa em `target`: se o dedo ficar parado HOLD_TIME, mostra o tooltip de `id`.
local function bindHold(host: Host, target: GuiObject, id: string)
	target.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Touch or host.pressInput then
			return
		end
		host.pressInput = input
		local start = Vector2.new(input.Position.X, input.Position.Y)
		task.delay(TooltipConfig.HOLD_TIME, function()
			if host.pressInput ~= input then
				return -- soltou antes
			end
			local moved = (Vector2.new(input.Position.X, input.Position.Y) - start).Magnitude
			if
				TooltipPin.holdDue(
					TooltipConfig.HOLD_TIME,
					TooltipConfig.HOLD_TIME,
					moved,
					TooltipConfig.MOVE_TOLERANCE
				)
			then
				host.lastHold = id
				host.state = TooltipPin.hold(host.state, id)
				TooltipHost.refresh(host)
			end
		end)
	end)
end

-- Liga o tooltip ao cartão `anchor` com o id: hover (PC) e toque longo (celular). `touchTarget` é o
-- botão que recebe o toque quando não é o próprio cartão (o TapTarget por cima dele).
function TooltipHost.bind(host: Host, anchor: GuiObject, id: string, touchTarget: GuiObject?)
	host.anchors[id] = anchor
	bindHold(host, touchTarget or anchor, id)
	anchor.MouseEnter:Connect(function()
		if isTouchInput() then
			return
		end
		host.state = TooltipPin.hover(host.state, id)
		TooltipHost.refresh(host)
	end)
	anchor.MouseLeave:Connect(function()
		host.state = TooltipPin.leave(host.state, id)
		TooltipHost.refresh(host)
	end)
end

-- Fim do redesenho: solta o que sumiu e mostra de novo o que ficou (números atualizados).
function TooltipHost.endRedraw(host: Host)
	local exists: { [string]: boolean } = {}
	for id in host.anchors do
		exists[id] = true
	end
	host.state = TooltipPin.prune(host.state, exists)
	TooltipHost.refresh(host)
end

-- Fechou a tela (ou trocou de contexto): nada fica fixado.
function TooltipHost.reset(host: Host)
	host.state = TooltipPin.new()
	TooltipHost.hide(host)
end

return TooltipHost
