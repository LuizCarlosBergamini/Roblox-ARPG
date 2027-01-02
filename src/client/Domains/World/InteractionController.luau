--!strict
-- Interação com objetos do mapa feitos no Studio (§16): Model ou Part com a tag `Interactable`,
-- o Attribute `Interaction` (InteractionRules.INTERACTIONS) e um ProximityPrompt dentro.
--   • preenche os textos do prompt (Attributes ActionKey/ObjectKey → Strings);
--   • enquanto um prompt está visível, a tecla dele não lança técnica (InputController);
--   • `Forge` abre/fecha a forja: é só uma tela, o servidor valida cada craft (ForgeService);
--   • `Travel` é do servidor (TravelService ouve o prompt e teleporta); aqui só o aviso dele.
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local Tagged = require(ReplicatedStorage.Shared.Core.Tagged)
local Places = require(ReplicatedStorage.Shared.Domains.World.Data.Places)
local InteractionRules = require(ReplicatedStorage.Shared.Domains.World.InteractionRules)

type InputController = typeof(require(script.Parent.Parent.Input.InputController))
type ForgePanelController = typeof(require(script.Parent.Parent.Forge.ForgePanelController))
type LootController = typeof(require(script.Parent.Parent.Loot.LootController))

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
local loot: LootController
local shown: { [ProximityPrompt]: boolean } = {}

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
	local owner = Tagged.ancestor(prompt, InteractionRules.TAG)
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

local function onTravelStatus(payload: Remotes.TravelStatusPayload)
	local place = Places.defs[payload.destination]
	local name = if place then Strings.get(place.displayNameKey) else payload.destination
	loot.showMessage(Strings.format(`travel.{payload.status}`, { place = name }))
end

local function onChestStatus(payload: Remotes.ChestStatusPayload)
	loot.showMessage(Strings.get(`chest.{payload.status}`))
end

function InteractionController:init(context)
	ctx = context
end

function InteractionController:start()
	local input: InputController = ctx.get("InputController")
	forgePanel = ctx.get("ForgePanelController")
	loot = ctx.get("LootController")
	ctx.net.onClient(Remotes.events.TravelStatus, onTravelStatus)
	ctx.net.onClient(Remotes.events.ChestStatus, onChestStatus)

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
