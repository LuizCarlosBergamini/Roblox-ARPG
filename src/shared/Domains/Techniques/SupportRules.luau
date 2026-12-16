--!strict
-- Regras puras de encaixe de suportes na barra (CLAUDE.md §2.2):
--   • cada suporte fica ativo só UMA vez na build — encaixar um já usado o MOVE;
--   • só encaixa suporte possuído e compatível (SupportResolver.isCompatible = TagMatcher);
--   • o número de slots vem da TechniqueInstance, nunca fixo (§3).
-- `equip`/`unequip` alteram o loadout recebido só quando o resultado é "Ok".
local SupportResolver = require(script.Parent.SupportResolver)
local TechniqueTypes = require(script.Parent.TechniqueTypes)

export type EquipResult = "Ok" | "InvalidSlot" | "UnknownTechnique" | "UnknownSupport" | "NotOwned" | "Incompatible"

-- Onde um suporte estava antes de ser movido (para a UI avisar).
export type SlotRef = { techniqueSlot: number, supportSlot: number }

type TechniqueDefs = { [string]: TechniqueTypes.TechniqueDef }

local SupportRules = {}

-- Onde o suporte está encaixado (nil se em lugar nenhum).
function SupportRules.find(loadout: TechniqueTypes.Loadout, supportId: string): SlotRef?
	for techniqueSlot = 1, TechniqueTypes.BAR_SIZE do
		local instance = loadout[techniqueSlot]
		if instance then
			for supportSlot, id in instance.supportSlots do
				if id == supportId then
					return { techniqueSlot = techniqueSlot, supportSlot = supportSlot }
				end
			end
		end
	end
	return nil
end

local function slotExists(loadout: TechniqueTypes.Loadout, techniqueSlot: number, supportSlot: number): boolean
	local instance = loadout[techniqueSlot]
	return instance ~= nil and supportSlot >= 1 and supportSlot <= #instance.supportSlots
end

function SupportRules.equip(
	loadout: TechniqueTypes.Loadout,
	owned: { string },
	techniqueSlot: number,
	supportSlot: number,
	supportId: string,
	techniqueDefs: TechniqueDefs,
	supportDefs: SupportResolver.SupportDefs
): (EquipResult, SlotRef?)
	if not slotExists(loadout, techniqueSlot, supportSlot) then
		return "InvalidSlot", nil
	end
	local instance = loadout[techniqueSlot]
	local def = techniqueDefs[instance.techniqueId]
	if not def then
		return "UnknownTechnique", nil
	end
	local support = supportDefs[supportId]
	if not support then
		return "UnknownSupport", nil
	end
	if not table.find(owned, supportId) then
		return "NotOwned", nil
	end
	if not SupportResolver.isCompatible(support, def) then
		return "Incompatible", nil
	end

	local previous = SupportRules.find(loadout, supportId)
	if previous then
		loadout[previous.techniqueSlot].supportSlots[previous.supportSlot] = false
	end
	instance.supportSlots[supportSlot] = supportId
	if previous and previous.techniqueSlot == techniqueSlot and previous.supportSlot == supportSlot then
		return "Ok", nil
	end
	return "Ok", previous
end

function SupportRules.unequip(loadout: TechniqueTypes.Loadout, techniqueSlot: number, supportSlot: number): EquipResult
	if not slotExists(loadout, techniqueSlot, supportSlot) then
		return "InvalidSlot"
	end
	loadout[techniqueSlot].supportSlots[supportSlot] = false
	return "Ok"
end

-- Slots da barra cujas técnicas o suporte afeta (o painel mostra "afeta: ...").
function SupportRules.affectedSlots(
	support: TechniqueTypes.SupportDef,
	loadout: TechniqueTypes.Loadout,
	techniqueDefs: TechniqueDefs
): { number }
	local slots: { number } = {}
	for techniqueSlot = 1, TechniqueTypes.BAR_SIZE do
		local instance = loadout[techniqueSlot]
		local def = instance and techniqueDefs[instance.techniqueId]
		if def and SupportResolver.isCompatible(support, def) then
			table.insert(slots, techniqueSlot)
		end
	end
	return slots
end

-- Ids de TODAS as técnicas que o suporte afeta, na ordem de desbloqueio (nível, depois id). A tela
-- de desbloqueios mostra isto antes de o jogador gastar o ponto, com ou sem a técnica na barra.
function SupportRules.affectedTechniques(support: TechniqueTypes.SupportDef, techniqueDefs: TechniqueDefs): { string }
	local ids: { string } = {}
	for id, def in techniqueDefs do
		if SupportResolver.isCompatible(support, def) then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a: string, b: string): boolean
		local levelA, levelB = techniqueDefs[a].unlock.level, techniqueDefs[b].unlock.level
		if levelA ~= levelB then
			return levelA < levelB
		end
		return a < b
	end)
	return ids
end

-- Limpa um loadout vindo do save: tira suportes desconhecidos, não possuídos, incompatíveis
-- ou repetidos (fica o primeiro). Devolve quantos slots foram esvaziados.
function SupportRules.sanitize(
	loadout: TechniqueTypes.Loadout,
	owned: { string },
	techniqueDefs: TechniqueDefs,
	supportDefs: SupportResolver.SupportDefs
): number
	local seen: { [string]: boolean } = {}
	local removed = 0
	for techniqueSlot = 1, TechniqueTypes.BAR_SIZE do
		local instance = loadout[techniqueSlot]
		local def = instance and techniqueDefs[instance.techniqueId]
		if instance then
			for supportSlot, id in instance.supportSlots do
				if typeof(id) == "string" then
					local support = supportDefs[id]
					local valid = def ~= nil
						and support ~= nil
						and not seen[id]
						and table.find(owned, id) ~= nil
						and SupportResolver.isCompatible(support, def)
					if valid then
						seen[id] = true
					else
						instance.supportSlots[supportSlot] = false
						removed += 1
					end
				end
			end
		end
	end
	return removed
end

return SupportRules
