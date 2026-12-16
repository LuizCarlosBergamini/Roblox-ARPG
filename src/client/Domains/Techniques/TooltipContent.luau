--!strict
-- Conteúdo dos tooltips de técnicas e suportes (lógica pura, sem Instances): junta TechniquePreview
-- (as contas do servidor) e TechniqueText (as frases). Os painéis só desenham o resultado.
-- `modifiers` = nível + equipamento do jogador (PlayerModifiers.build).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)
local Types = require(ReplicatedStorage.Shared.Core.Types)
local Supports = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Supports)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local SupportRules = require(ReplicatedStorage.Shared.Domains.Techniques.SupportRules)
local TechniquePreview = require(ReplicatedStorage.Shared.Domains.Techniques.TechniquePreview)
local TechniqueText = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueText)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local TooltipHost = require(script.Parent.TooltipHost)

type Content = TooltipHost.Content

local TooltipContent = {}

-- Técnica já na barra, com os suportes encaixados.
function TooltipContent.technique(instance: TechniqueTypes.TechniqueInstance, modifiers: { Types.Modifier }): Content?
	local def = Techniques[instance.techniqueId]
	if not def then
		return nil
	end
	local text = TechniqueText.technique(def, TechniquePreview.compute(def, instance, Supports, modifiers))
	return { name = text.name, info = text.info, body = text.lines, effects = {} }
end

-- Técnica da tela de desbloqueios: sem suportes (ainda não está na barra).
function TooltipContent.unlockTechnique(techniqueId: string, modifiers: { Types.Modifier }): Content?
	return TooltipContent.technique(TechniqueTypes.newInstance(techniqueId, 0), modifiers)
end

-- O que o suporte faz, e antes → depois em cada técnica da barra que ele afeta.
function TooltipContent.support(
	supportId: string,
	loadout: TechniqueTypes.Loadout,
	modifiers: { Types.Modifier }
): Content?
	local support = Supports[supportId]
	if not support then
		return nil
	end
	local text = TechniqueText.support(support)
	local effects: { string } = {}
	for _, slot in SupportRules.affectedSlots(support, loadout, Techniques) do
		local instance = loadout[slot]
		local def = Techniques[instance.techniqueId]
		local effect = TechniquePreview.supportEffect(def, instance, supportId, Supports, modifiers)
		if effect then
			table.insert(effects, TechniqueText.supportEffect(Strings.get(def.displayNameKey), effect))
		end
	end
	if #effects > 0 then
		table.insert(effects, 1, Strings.get("tooltip.affectsHeader"))
	else
		table.insert(effects, Strings.get("tooltip.affectsNone"))
	end
	return { name = text.name, info = text.info, body = text.lines, effects = effects }
end

-- Nomes de TODAS as técnicas que o suporte afeta (na barra ou não), em ordem de desbloqueio.
function TooltipContent.affectedNames(supportId: string): { string }
	local support = Supports[supportId]
	local names: { string } = {}
	if support then
		for _, id in SupportRules.affectedTechniques(support, Techniques) do
			table.insert(names, Strings.get(Techniques[id].displayNameKey))
		end
	end
	return names
end

-- "Afeta: A, B" para o cartão de desbloqueio de suporte (antes de gastar o ponto).
function TooltipContent.affectsLine(supportId: string): string
	local names = TooltipContent.affectedNames(supportId)
	if #names == 0 then
		return Strings.get("supportPanel.affectsNone")
	end
	return Strings.format("tooltip.affectsUnlock", { list = table.concat(names, ", ") })
end

-- Suporte da tela de desbloqueios: o mesmo tooltip, mais a lista completa do que ele afeta.
function TooltipContent.unlockSupport(
	supportId: string,
	loadout: TechniqueTypes.Loadout,
	modifiers: { Types.Modifier }
): Content?
	local content = TooltipContent.support(supportId, loadout, modifiers)
	if content then
		table.insert(content.effects, TooltipContent.affectsLine(supportId))
	end
	return content
end

return TooltipContent
