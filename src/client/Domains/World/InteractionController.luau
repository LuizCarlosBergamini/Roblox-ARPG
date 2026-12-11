--!strict
-- Interação com objetos do mapa feitos no Studio (§16): Model ou Part com a tag `Interactable`,
-- o Attribute `Interaction` (InteractionRules.INTERACTIONS) e um ProximityPrompt dentro.
--   • preenche os textos do prompt (Attributes ActionKey/ObjectKey → Strings);
--   • enquanto um prompt está visível, a tecla dele não lança técnica (InputController);
--   • `Forge` abre/fecha a forja: é só uma tela, o servidor valida cada craft (ForgeService);
--   • `Travel` é do servidor (ele ouve o prompt e confere a distância); aqui não faz nada.
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local InteractionRules = require(ReplicatedStorage.Shared.Domains.World.InteractionRules)

type InputController = typeof(require(script.Parent.Parent.Input.InputController))
type ForgePanelController = typeof(require(script.Parent.Parent.Forge.ForgePanelController))

local InteractionController = {
	name = "InteractionController",
	-- Attributes do ProximityPrompt: chaves da tabela de strings.
	PROMPT_SPEC = table.freeze({
		ActionKey = { default = "interaction.default" },
		ObjectKey = { default = "interaction.default" },
	} :: Attributes.Spec),
}

local ctx: Lifecycle.Context
local forgePanel: ForgePanelController
local shown: { [ProximityPrompt]: boolean } = {}

-- Objeto interativo dono do prompt (o ancestral com a tag).
local function ownerOf(prompt: ProximityPrompt): Instance?
	local current: Instance? = prompt.Parent
	while current and current ~= workspace do
		if CollectionService:HasTag(current, InteractionRules.TAG) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function localize(prompt: ProximityPrompt)
	local values = Attributes.read(prompt, InteractionController.PROMPT_SPEC)
	prompt.ActionText = Strings.get(values.ActionKey)
	prompt.ObjectText = Strings.get(values.ObjectKey)
end

-- Com streaming, o prompt pode chegar depois do objeto: escuta os dois casos.
-- A conexão morre com o objeto.
local function onInteractable(owner: Instance)
	for _, descendant in owner:GetDescendants() do
		if descendant:IsA("ProximityPrompt") then
			localize(descendant)
		end
	end
	owner.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("ProximityPrompt") then
			localize(descendant)
		end
	end)
end

local function isKeyClaimed(keyCode: Enum.KeyCode): boolean
	local keys: { InteractionRules.PromptKeys } = {}
	for prompt in shown do
		table.insert(keys, { keyboard = prompt.KeyboardKeyCode, gamepad = prompt.GamepadKeyCode })
	end
	return InteractionRules.keyClaimedByPrompt(keys, keyCode)
end

local function onTriggered(prompt: ProximityPrompt)
	local owner = ownerOf(prompt)
	if not owner then
		return
	end
	local interaction = InteractionRules.parse(owner:GetAttribute("Interaction"))
	if interaction == "Forge" then
		forgePanel.setOpen(not forgePanel.isOpen())
	elseif not interaction then
		warn(`[InteractionController] {owner:GetFullName()}: Attribute Interaction desconhecido`)
	end
end

function InteractionController:init(context)
	ctx = context
end

function InteractionController:start()
	local input: InputController = ctx.get("InputController")
	forgePanel = ctx.get("ForgePanelController")

	input.setKeyClaim(isKeyClaimed)
	ProximityPromptService.PromptShown:Connect(function(prompt)
		shown[prompt] = true
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		shown[prompt] = nil
	end)
	ProximityPromptService.PromptTriggered:Connect(onTriggered)

	CollectionService:GetInstanceAddedSignal(InteractionRules.TAG):Connect(onInteractable)
	for _, owner in CollectionService:GetTagged(InteractionRules.TAG) do
		onInteractable(owner)
	end
end

return InteractionController
