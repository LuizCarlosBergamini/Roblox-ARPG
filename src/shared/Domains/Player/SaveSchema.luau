--!strict
-- Formato do save (ProfileStore) e suas regras puras: modelo, migrações e limpeza.
-- CLAUDE.md §3/§9.9: `dataVersion` desde o schema 1; dados agrupados por realm (temporadas)
-- e por personagem (vários personagens por conta); aparência (transmog) fora dos stats.
--
-- Versões:
--   1 — realms → personagens (classe, nível, XP, técnicas + barra, suportes possuídos).
--   2 — desbloqueio por pontos: quem tinha tudo de graça (kit de teste dos dias 5–6) volta ao
--       kit inicial; nível e XP ficam (os pontos são derivados do nível, UnlockRules).
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local SupportResolver = require(script.Parent.Parent.Techniques.SupportResolver)
local SupportRules = require(script.Parent.Parent.Techniques.SupportRules)
local TechniqueTypes = require(script.Parent.Parent.Techniques.TechniqueTypes)

-- A barra é uma lista densa de BAR_SIZE entradas (`false` = slot vazio): DataStore não guarda
-- arrays com buracos.
export type BarSlot = TechniqueTypes.TechniqueInstance | false

export type CharacterData = {
	id: string,
	classId: string,
	level: number,
	xp: number,
	techniques: {
		owned: { string },
		bar: { BarSlot },
	},
	ownedSupports: { string },
	-- Escopo futuro, já no schema 1 (vazios no MVP).
	equipment: { [string]: any },
	inventory: { any },
	passives: { [string]: any },
}

export type RealmData = {
	activeCharacterId: string?,
	nextCharacterNumber: number,
	characters: { [string]: CharacterData },
	stash: { any },
	materials: { [string]: number }, -- nunca negociáveis (§3), separados dos itens
}

export type SaveData = {
	dataVersion: number,
	realms: { [string]: RealmData },
	transmog: { [string]: string },
}

export type ClassLike = {
	id: string,
	startingTechniques: { string },
	startingSupports: { string },
	supportSlotsPerTechnique: number,
}

type TechniqueDefs = { [string]: TechniqueTypes.TechniqueDef }

local SaveSchema = {
	VERSION = 2,
}

-- Kit inicial de cada classe QUANDO o schema 2 nasceu. Fica congelado aqui de propósito: uma
-- migração descreve aquela transição e não pode mudar se a classe mudar depois.
local V2_STARTING_KITS: { [string]: { techniques: { string }, supports: { string } } } = {
	Fighter = { techniques = { "GaleSlash" }, supports = {} },
}
local V2_DEFAULT_CLASS = "Fighter"

-- 1 → 2 em um personagem: possuídos = kit inicial; barra sem as técnicas não possuídas e sem
-- suportes (nenhum é possuído). Tolerante a save malformado (o sanitize termina a limpeza).
local function migrateCharacterToV2(character: any)
	if type(character) ~= "table" then
		return
	end
	local kit = V2_STARTING_KITS[character.classId] or V2_STARTING_KITS[V2_DEFAULT_CLASS]
	local techniques = if type(character.techniques) == "table" then character.techniques else {}
	character.techniques = techniques
	techniques.owned = table.clone(kit.techniques)
	character.ownedSupports = table.clone(kit.supports)
	local bar = if type(techniques.bar) == "table" then techniques.bar else {}
	techniques.bar = bar
	for slot, entry in bar do
		if type(entry) ~= "table" or not table.find(kit.techniques, entry.techniqueId) then
			bar[slot] = false
		elseif type(entry.supportSlots) == "table" then
			for index, supportId in entry.supportSlots do
				if not table.find(kit.supports, supportId) then
					entry.supportSlots[index] = false
				end
			end
		end
	end
end

-- Migrações: [n] leva um save da versão n-1 para n. Sempre puras e testadas.
local MIGRATIONS: { [number]: (data: any) -> () } = {
	-- 0 → 1: save vazio/sem versão (antes do schema) ganha a estrutura do schema 1.
	[1] = function(data: any)
		data.realms = if type(data.realms) == "table" then data.realms else {}
		data.transmog = if type(data.transmog) == "table" then data.transmog else {}
	end,
	-- 1 → 2: kit de teste (tudo possuído) → kit inicial de desbloqueio por pontos.
	[2] = function(data: any)
		for _, realm in data.realms do
			if type(realm) == "table" and type(realm.characters) == "table" then
				for _, character in realm.characters do
					migrateCharacterToV2(character)
				end
			end
		end
	end,
}

-- Modelo do ProfileStore (Reconcile completa campos que faltarem no topo).
function SaveSchema.template(): SaveData
	return {
		dataVersion = SaveSchema.VERSION,
		realms = {},
		transmog = {},
	}
end

-- Leva qualquer save antigo até a versão atual. Devolve se algo mudou.
-- Save de versão MAIOR que a atual (servidor antigo) é recusado com erro, para nunca
-- sobrescrever dados que este código não entende.
function SaveSchema.migrate(data: any): boolean
	local version = if type(data.dataVersion) == "number" then data.dataVersion else 0
	assert(version <= SaveSchema.VERSION, `[SaveSchema] save da versão {version} é mais novo que este servidor`)
	local changed = false
	while version < SaveSchema.VERSION do
		version += 1
		MIGRATIONS[version](data)
		changed = true
	end
	data.dataVersion = version
	return changed
end

function SaveSchema.newCharacter(id: string, classDef: ClassLike): CharacterData
	local bar: { BarSlot } = {}
	for slot = 1, TechniqueTypes.BAR_SIZE do
		local techniqueId = classDef.startingTechniques[slot]
		bar[slot] = if techniqueId
			then TechniqueTypes.newInstance(techniqueId, classDef.supportSlotsPerTechnique)
			else false
	end
	return {
		id = id,
		classId = classDef.id,
		level = 1,
		xp = 0,
		techniques = {
			owned = table.clone(classDef.startingTechniques),
			bar = bar,
		},
		ownedSupports = table.clone(classDef.startingSupports),
		equipment = {},
		inventory = {},
		passives = {},
	}
end

function SaveSchema.newRealm(): RealmData
	return {
		activeCharacterId = nil,
		nextCharacterNumber = 1,
		characters = {},
		stash = {},
		materials = {},
	}
end

-- Personagem ativo do realm; cria realm e um personagem da classe padrão se não houver.
-- Devolve (personagem, foi criado agora?).
function SaveSchema.ensureActiveCharacter(
	data: SaveData,
	realmId: string,
	classDef: ClassLike
): (CharacterData, boolean)
	local realm = data.realms[realmId]
	if not realm then
		realm = SaveSchema.newRealm()
		data.realms[realmId] = realm
	end
	local active = realm.activeCharacterId and realm.characters[realm.activeCharacterId]
	if active then
		return active, false
	end
	local id = `c{realm.nextCharacterNumber}`
	realm.nextCharacterNumber += 1
	local character = SaveSchema.newCharacter(id, classDef)
	realm.characters[id] = character
	realm.activeCharacterId = id
	return character, true
end

-- Instância no slot da barra do save (nil se vazio).
local function instanceAt(character: CharacterData, slot: number): TechniqueTypes.TechniqueInstance?
	local entry = character.techniques.bar[slot]
	if type(entry) == "table" then
		return entry
	end
	return nil
end

-- Vista da barra do save como Loadout, com as MESMAS tabelas (só para limpeza interna).
local function barView(character: CharacterData): TechniqueTypes.Loadout
	local loadout: TechniqueTypes.Loadout = {}
	for slot = 1, TechniqueTypes.BAR_SIZE do
		local entry = instanceAt(character, slot)
		if entry then
			loadout[slot] = entry
		end
	end
	return loadout
end

local function cloneInstance(instance: TechniqueTypes.TechniqueInstance): TechniqueTypes.TechniqueInstance
	return {
		techniqueId = instance.techniqueId,
		level = instance.level,
		xp = instance.xp,
		supportSlots = table.clone(instance.supportSlots),
		allocatedNodes = table.clone(instance.allocatedNodes),
	}
end

-- Barra do save → Loadout de runtime (cópia: o serviço dono do runtime grava de volta com
-- `writeLoadout`, nunca mexendo no save por fora).
function SaveSchema.toLoadout(character: CharacterData): TechniqueTypes.Loadout
	local loadout: TechniqueTypes.Loadout = {}
	for slot, instance in barView(character) do
		loadout[slot] = cloneInstance(instance)
	end
	return loadout
end

-- Loadout de runtime → barra do save (cópia densa, `false` nos slots vazios).
function SaveSchema.writeLoadout(character: CharacterData, loadout: TechniqueTypes.Loadout)
	local bar: { BarSlot } = {}
	for slot = 1, TechniqueTypes.BAR_SIZE do
		local instance = loadout[slot]
		bar[slot] = if instance then cloneInstance(instance) else false
	end
	character.techniques.bar = bar
end

local function dedupeKnown(ids: { string }, known: { [string]: any }): { string }
	local result: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, id in ids do
		if type(id) == "string" and known[id] ~= nil and not seen[id] then
			seen[id] = true
			table.insert(result, id)
		end
	end
	return result
end

-- Garante o kit inicial da classe possuído (a classe ganhou uma técnica inicial depois que o
-- personagem nasceu, ou o save perdeu uma). O kit não custa pontos e não pode ser devolvido,
-- então faltar nele travaria o jogador. Técnica que entra vai para o primeiro slot vazio.
-- Devolve quantos itens foram adicionados.
function SaveSchema.ensureStartingKit(character: CharacterData, classDef: ClassLike): number
	local added = 0
	for _, techniqueId in classDef.startingTechniques do
		if not table.find(character.techniques.owned, techniqueId) then
			table.insert(character.techniques.owned, techniqueId)
			added += 1
			local onBar = false
			for _, entry in character.techniques.bar do
				if type(entry) == "table" and entry.techniqueId == techniqueId then
					onBar = true
				end
			end
			for slot = 1, TechniqueTypes.BAR_SIZE do
				if not onBar and not character.techniques.bar[slot] then
					character.techniques.bar[slot] =
						TechniqueTypes.newInstance(techniqueId, classDef.supportSlotsPerTechnique)
					onBar = true
				end
			end
		end
	end
	for _, supportId in classDef.startingSupports do
		if not table.find(character.ownedSupports, supportId) then
			table.insert(character.ownedSupports, supportId)
			added += 1
		end
	end
	return added
end

-- Grava o que o personagem possui (cópias; a barra vai por writeLoadout).
function SaveSchema.writeOwned(character: CharacterData, ownedTechniques: { string }, ownedSupports: { string })
	character.techniques.owned = table.clone(ownedTechniques)
	character.ownedSupports = table.clone(ownedSupports)
end

-- Corrige um personagem vindo do save contra os dados atuais (técnica/suporte removido de
-- Data/, save editado, bug antigo). Nunca falha: o que é inválido some. Devolve quantas
-- correções fez (0 = save já estava limpo).
function SaveSchema.sanitize(
	character: CharacterData,
	techniqueDefs: TechniqueDefs,
	supportDefs: SupportResolver.SupportDefs
): number
	local fixes = 0
	local owned = dedupeKnown(character.techniques.owned, techniqueDefs)
	fixes += #character.techniques.owned - #owned
	character.techniques.owned = owned

	local supports = dedupeKnown(character.ownedSupports, supportDefs)
	fixes += #character.ownedSupports - #supports
	character.ownedSupports = supports

	local bar: { BarSlot } = {}
	for slot = 1, TechniqueTypes.BAR_SIZE do
		local entry = instanceAt(character, slot)
		if entry and techniqueDefs[entry.techniqueId] and table.find(owned, entry.techniqueId) then
			-- Nº de slots de suporte vem da instância (§3), limitado ao máximo do jogo.
			local slots: { string | false } = {}
			for index = 1, math.min(#entry.supportSlots, TechniqueTypes.MAX_SUPPORT_SLOTS) do
				slots[index] = entry.supportSlots[index]
			end
			fixes += #entry.supportSlots - #slots
			entry.supportSlots = slots
			bar[slot] = entry
		else
			if character.techniques.bar[slot] then
				fixes += 1
			end
			bar[slot] = false
		end
	end
	character.techniques.bar = bar
	character.level = math.clamp(math.floor(tonumber(character.level) or 1), 1, Constants.MAX_LEVEL)
	local xp = tonumber(character.xp) or 0
	character.xp = if xp == xp then math.max(0, xp) else 0

	fixes += SupportRules.sanitize(barView(character), supports, techniqueDefs, supportDefs)
	return fixes
end

return SaveSchema
