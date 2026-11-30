--!strict
-- Desbloqueio de técnicas e suportes por pontos (CLAUDE.md §2.2) e respec gratuito.
--   • pontos são DERIVADOS, nunca guardados: iniciais + (nível−1)·por nível − Σ custo do que foi
--     desbloqueado (o kit inicial da classe é de graça). Assim não há como dessincronizar;
--   • desbloquear exige nível mínimo e pontos; técnica desbloqueada entra no primeiro slot
--     vazio da barra (TechniqueRules.autoFill);
--   • devolver (refund) é grátis e a qualquer hora, menos para o kit inicial; técnica devolvida
--     sai da barra e suporte devolvido sai de todo slot onde estava.
-- Usado pelo servidor (autoridade) e pela tela de desbloqueios (mesmo estado nos cartões).
-- `unlock`/`refund`/`refundAll` alteram o kit recebido só quando o resultado é "Ok".
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local TechniqueRules = require(script.Parent.Parent.Techniques.TechniqueRules)
local TechniqueTypes = require(script.Parent.Parent.Techniques.TechniqueTypes)

export type UnlockKind = "Technique" | "Support"

-- O que o personagem possui e a barra (o servidor passa uma cópia; a UI, o espelho local).
export type Kit = {
	ownedTechniques: { string },
	ownedSupports: { string },
	loadout: TechniqueTypes.Loadout,
}

export type ClassKit = {
	startingTechniques: { string },
	startingSupports: { string },
	startingPoints: number,
	supportSlotsPerTechnique: number,
}

type Unlockable = { unlock: TechniqueTypes.UnlockReq }
export type Defs = {
	techniques: { [string]: Unlockable },
	supports: { [string]: Unlockable },
}

-- Estado de um cartão: possuído (do kit inicial ou desbloqueado), disponível ou bloqueado.
export type Status = "Starting" | "Owned" | "Available" | "LevelTooLow" | "NoPoints" | "Unknown"
export type UnlockResult = "Ok" | "Unknown" | "AlreadyOwned" | "LevelTooLow" | "NoPoints"
export type RefundResult = "Ok" | "Unknown" | "NotOwned" | "StartingKit"

local KINDS: { UnlockKind } = table.freeze({ "Technique", "Support" } :: { UnlockKind })

local UnlockRules = {
	KINDS = KINDS,
}

local function defsOf(defs: Defs, kind: string): { [string]: Unlockable }?
	if kind == "Technique" then
		return defs.techniques
	elseif kind == "Support" then
		return defs.supports
	end
	return nil
end

local function ownedOf(kit: Kit, kind: string): { string }
	return if kind == "Technique" then kit.ownedTechniques else kit.ownedSupports
end

local function startingOf(classDef: ClassKit, kind: string): { string }
	return if kind == "Technique" then classDef.startingTechniques else classDef.startingSupports
end

function UnlockRules.isStarting(classDef: ClassKit, kind: string, id: string): boolean
	if kind ~= "Technique" and kind ~= "Support" then
		return false
	end
	return table.find(startingOf(classDef, kind), id) ~= nil
end

function UnlockRules.isOwned(kit: Kit, kind: string, id: string): boolean
	if kind ~= "Technique" and kind ~= "Support" then
		return false
	end
	return table.find(ownedOf(kit, kind), id) ~= nil
end

-- Ids de um tipo na ordem dos cartões: nível exigido, depois custo, depois id.
function UnlockRules.sortedIds(defs: Defs, kind: string): { string }
	local kindDefs = defsOf(defs, kind)
	local ids: { string } = {}
	if not kindDefs then
		return ids
	end
	for id in kindDefs do
		table.insert(ids, id)
	end
	table.sort(ids, function(a: string, b: string): boolean
		local ua, ub = kindDefs[a].unlock, kindDefs[b].unlock
		if ua.level ~= ub.level then
			return ua.level < ub.level
		elseif ua.cost ~= ub.cost then
			return ua.cost < ub.cost
		end
		return a < b
	end)
	return ids
end

-- Pontos gastos: custo de tudo que é possuído e não é do kit inicial (ids desconhecidos não
-- contam; o save é limpo contra os dados no carregamento).
function UnlockRules.spentPoints(kit: Kit, classDef: ClassKit, defs: Defs): number
	local spent = 0
	for _, kind in UnlockRules.KINDS do
		local kindDefs = defsOf(defs, kind) :: { [string]: Unlockable }
		for _, id in ownedOf(kit, kind) do
			local def = kindDefs[id]
			if def and not UnlockRules.isStarting(classDef, kind, id) then
				spent += math.max(0, def.unlock.cost)
			end
		end
	end
	return spent
end

-- Pontos ganhos até o nível (sem descontar gastos).
function UnlockRules.earnedPoints(level: number, classDef: ClassKit, pointsPerLevel: number?): number
	local perLevel = pointsPerLevel or Constants.POINTS_PER_LEVEL
	return classDef.startingPoints + math.max(0, math.floor(level) - 1) * perLevel
end

-- Pontos livres. Pode ficar NEGATIVO se os dados mudarem (custo subiu, pontos por nível
-- caíram): nada é tirado do jogador, ele só não desbloqueia até sobrar ponto de novo.
function UnlockRules.availablePoints(
	level: number,
	kit: Kit,
	classDef: ClassKit,
	defs: Defs,
	pointsPerLevel: number?
): number
	return UnlockRules.earnedPoints(level, classDef, pointsPerLevel) - UnlockRules.spentPoints(kit, classDef, defs)
end

-- Estado do cartão de `id` (a ordem das checagens é a ordem do motivo mostrado).
function UnlockRules.status(
	level: number,
	kit: Kit,
	classDef: ClassKit,
	defs: Defs,
	kind: string,
	id: string,
	pointsPerLevel: number?
): Status
	local kindDefs = defsOf(defs, kind)
	local def = kindDefs and kindDefs[id]
	if not def then
		return "Unknown"
	end
	if UnlockRules.isOwned(kit, kind, id) then
		return if UnlockRules.isStarting(classDef, kind, id) then "Starting" else "Owned"
	end
	if level < def.unlock.level then
		return "LevelTooLow"
	end
	if UnlockRules.availablePoints(level, kit, classDef, defs, pointsPerLevel) < def.unlock.cost then
		return "NoPoints"
	end
	return "Available"
end

function UnlockRules.canUnlock(
	level: number,
	kit: Kit,
	classDef: ClassKit,
	defs: Defs,
	kind: string,
	id: string,
	pointsPerLevel: number?
): UnlockResult
	local status = UnlockRules.status(level, kit, classDef, defs, kind, id, pointsPerLevel)
	if status == "Starting" or status == "Owned" then
		return "AlreadyOwned"
	elseif status == "Available" then
		return "Ok"
	end
	return status :: any
end

-- Desbloqueia. Técnica nova entra sozinha no primeiro slot vazio da barra.
function UnlockRules.unlock(
	kit: Kit,
	level: number,
	classDef: ClassKit,
	defs: Defs,
	kind: string,
	id: string,
	pointsPerLevel: number?
): UnlockResult
	local result: UnlockResult = UnlockRules.canUnlock(level, kit, classDef, defs, kind, id, pointsPerLevel)
	if result ~= "Ok" then
		return result :: UnlockResult
	end
	table.insert(ownedOf(kit, kind), id)
	if kind == "Technique" then
		TechniqueRules.autoFill(kit.loadout, id, classDef.supportSlotsPerTechnique)
	end
	return "Ok"
end

-- Tira o suporte de todo slot da barra onde ele estiver.
local function unequipEverywhere(loadout: TechniqueTypes.Loadout, supportId: string)
	for slot = 1, TechniqueTypes.BAR_SIZE do
		local instance = loadout[slot]
		if instance then
			for index, equipped in instance.supportSlots do
				if equipped == supportId then
					instance.supportSlots[index] = false
				end
			end
		end
	end
end

-- Devolve um desbloqueio (o ponto volta, pois os pontos são derivados).
function UnlockRules.refund(kit: Kit, classDef: ClassKit, kind: string, id: string): RefundResult
	if kind ~= "Technique" and kind ~= "Support" then
		return "Unknown"
	end
	local owned = ownedOf(kit, kind)
	local index = table.find(owned, id)
	if not index then
		return "NotOwned"
	end
	if UnlockRules.isStarting(classDef, kind, id) then
		return "StartingKit"
	end
	table.remove(owned, index)
	if kind == "Technique" then
		TechniqueRules.removeTechnique(kit.loadout, id)
	else
		unequipEverywhere(kit.loadout, id)
	end
	return "Ok"
end

-- Devolve tudo: fica só o kit inicial (que volta para a barra se tiver saído dela).
-- Devolve quantos desbloqueios foram devolvidos (0 = nada mudou).
function UnlockRules.refundAll(kit: Kit, classDef: ClassKit): number
	local refunded = 0
	for _, kind in UnlockRules.KINDS do
		for _, id in table.clone(ownedOf(kit, kind)) do
			if UnlockRules.refund(kit, classDef, kind, id) == "Ok" then
				refunded += 1
			end
		end
	end
	for _, id in classDef.startingTechniques do
		if not table.find(kit.ownedTechniques, id) then
			table.insert(kit.ownedTechniques, id)
		end
		TechniqueRules.autoFill(kit.loadout, id, classDef.supportSlotsPerTechnique)
	end
	for _, id in classDef.startingSupports do
		if not table.find(kit.ownedSupports, id) then
			table.insert(kit.ownedSupports, id)
		end
	end
	return refunded
end

return UnlockRules
