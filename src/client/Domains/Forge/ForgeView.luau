--!strict
-- Modelo da tela da forja (lógica pura; o ForgePanelController só desenha o que sai daqui).
-- Usa as MESMAS regras do servidor (ForgeRules/ForgeOps): o que a tela libera é o que o servidor
-- aceita, e a prévia de custo é a mesma faixa que o servidor sorteia.
--   • linhas: 2 prefixos + 2 sufixos (o máximo da maior raridade da forja); linha com affix tem
--     `↑` (subir) e linha vazia tem `+` (adicionar);
--   • seleção: `+` numa linha vazia → lista de shards daquele tipo (prefixo/sufixo) que cabem no
--     item; escolher o shard (ou `↑`) monta o pedido, a prévia e libera o botão Forjar.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemFactory = require(ReplicatedStorage.Shared.Domains.Items.ItemFactory)
local ItemText = require(ReplicatedStorage.Shared.Domains.Items.ItemText)
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local InventoryRules = require(ReplicatedStorage.Shared.Domains.Items.InventoryRules)
local Materials = require(ReplicatedStorage.Shared.Domains.Items.Materials)
local ForgeOps = require(ReplicatedStorage.Shared.Domains.Forge.ForgeOps)
local ForgeRules = require(ReplicatedStorage.Shared.Domains.Forge.ForgeRules)
local ForgeTypes = require(ReplicatedStorage.Shared.Domains.Forge.ForgeTypes)

type Item = ItemTypes.ItemInstance

-- O que o jogador escolheu na tela. Add sem `affixId` = lista de shards aberta, nada escolhido.
export type Selection =
	{
		kind: "Add",
		slotType: ItemTypes.AffixSlotType,
		affixId: string?,
	}
	| {
		kind: "Upgrade",
		affixIndex: number,
	}

export type RowAction = "Add" | "Upgrade" | "None"

export type Row = {
	slotType: ItemTypes.AffixSlotType,
	affixIndex: number?, -- índice em item.affixes; nil = linha vazia
	affixId: string?,
	tier: number?,
	text: string?, -- linha do affix ("+12 de Armadura"), como no tooltip
	action: RowAction, -- botão da linha (None = sem botão)
	-- Por que o botão da linha está apagado (ainda clicável para ver a prévia): sem potencial,
	-- sem shard, tier máximo, sem vaga.
	blocked: ForgeTypes.ForgeError?,
	levelNeeded: number?, -- blocked = ForgeLevelTooHigh: o nível de personagem que o subir exige
	shards: number?, -- shards do affix que o jogador tem (linha com affix)
	selected: boolean,
}

export type Model = {
	potential: number,
	forgeLevel: number, -- soma dos pontos de tier do item
	levelCap: number?, -- nível do personagem que limita o nível de forja (nil = sem limite)
	levelNeeded: number?, -- o craft escolhido está barrado por nível: o que ele exige
	rows: { Row },
	selection: Selection?, -- seleção válida para este item (a inválida é descartada)
	shardList: { ForgeRules.CompatibleShard }?, -- lista aberta (Add), só do tipo da linha
	request: ForgeTypes.ForgeRequest?, -- pedido pronto para o Forjar
	cost: ForgeTypes.CostRange?, -- prévia do potencial gasto
	canForge: boolean,
	forgeError: ForgeTypes.ForgeError?, -- por que não dá para forjar o pedido escolhido
	canSalvage: boolean,
	salvage: ForgeTypes.CostRange?, -- quantos shards o desmanchar dá (mín..máx)
}

-- Pedido mandado ao servidor, esperando a resposta (evita clique duplo).
export type Pending = { uid: string, sentAt: number }

local UPGRADE = ForgeOps.UpgradeAffix :: ForgeTypes.ForgeOp

local ForgeView = {
	-- s sem resposta até liberar os botões: o servidor descarta sem avisar o pedido que passa do limite
	-- de chamadas. Bem acima de uma ida e volta ruim (~0,6 s).
	REPLY_TIMEOUT = 2,
}

-- Ainda espera a resposta em `now`?
function ForgeView.isPending(pending: Pending?, now: number): boolean
	return pending ~= nil and now - pending.sentAt < ForgeView.REPLY_TIMEOUT
end

-- O que continua esperando depois da resposta sobre o item `uid`: a de outro item (atrasada, de um
-- pedido que já tinha expirado) não libera o pedido atual.
function ForgeView.afterReply(pending: Pending?, uid: string): Pending?
	return if pending and pending.uid == uid then nil else pending
end

-- Item na forja a partir do inventário: só item da mochila (equipado precisa sair antes).
-- (item, nil) ou (nil, "UnknownItem" | "ItemEquipped").
function ForgeView.resolveItem(state: InventoryRules.State, uid: string?): (Item?, string?)
	if not uid then
		return nil, nil
	end
	local item, cell, slot = InventoryRules.find(state, uid)
	if item and cell then
		return item, nil
	elseif item and slot then
		return nil, "ItemEquipped"
	end
	return nil, "UnknownItem"
end

-- Quantas linhas cada tipo tem: o limite da maior raridade da forja (nunca menos que o item já
-- tem, para um item de drop com mais affixes continuar mostrando todos).
local function rowCount(item: Item, slotType: ItemTypes.AffixSlotType, ctx: ForgeTypes.ForgeContext): number
	local ceiling = ctx.defs.rarities[ctx.config.maxForgeRarity]
	local cap = if not ceiling then 0 elseif slotType == "Prefix" then ceiling.maxPrefixes else ceiling.maxSuffixes
	local prefixes, suffixes = ItemFactory.countAffixTypes(item.affixes, ctx.defs)
	return math.max(cap, if slotType == "Prefix" then prefixes else suffixes)
end

local function shardsOfType(
	shards: { ForgeRules.CompatibleShard },
	slotType: ItemTypes.AffixSlotType
): { ForgeRules.CompatibleShard }
	local result: { ForgeRules.CompatibleShard } = {}
	for _, shard in shards do
		if shard.slotType == slotType then
			table.insert(result, shard)
		end
	end
	return result
end

local function hasShard(list: { ForgeRules.CompatibleShard }, affixId: string): boolean
	for _, shard in list do
		if shard.affixId == affixId then
			return true
		end
	end
	return false
end

-- Seleção ainda vale para este item? (depois de um craft o item muda)
local function normalize(
	item: Item,
	selection: Selection?,
	compatible: { ForgeRules.CompatibleShard },
	ctx: ForgeTypes.ForgeContext
): Selection?
	if not selection then
		return nil
	end
	if selection.kind == "Upgrade" then
		local roll = item.affixes[selection.affixIndex]
		return if roll and ctx.defs.affixes[roll.id] then selection else nil
	end
	local list = shardsOfType(compatible, selection.slotType)
	if #list == 0 then
		return nil
	end
	if selection.affixId and not hasShard(list, selection.affixId) then
		return { kind = "Add", slotType = selection.slotType, affixId = nil }
	end
	return selection
end

local function requestFor(selection: Selection?): ForgeTypes.ForgeRequest?
	if not selection then
		return nil
	elseif selection.kind == "Upgrade" then
		return { op = "UpgradeAffix", affixIndex = selection.affixIndex }
	elseif selection.affixId then
		return { op = "AddAffix", affixId = selection.affixId }
	end
	return nil
end

-- Linhas de um tipo (prefixo ou sufixo): as dos affixes do item, depois as vazias até o limite.
local function appendRows(
	rows: { Row },
	slotType: ItemTypes.AffixSlotType,
	item: Item,
	materials: Materials.Materials,
	chosen: Selection?,
	compatible: { ForgeRules.CompatibleShard },
	c: ForgeTypes.ForgeContext
)
	local used = 0
	for index, roll in item.affixes do
		local def = c.defs.affixes[roll.id]
		if def and def.slotType == slotType then
			used += 1
			local request: ForgeTypes.ForgeRequest = { op = "UpgradeAffix", affixIndex = index }
			local structural, code = UPGRADE.validate(item, request, c)
			local _, blocked = ForgeRules.validate(item, request, materials, c)
			local action: RowAction = if structural then "Upgrade" else "None"
			local row: Row = {
				slotType = def.slotType,
				affixIndex = index,
				affixId = roll.id,
				tier = roll.tier,
				text = ItemText.formatLine(def.displayKey, ItemFactory.affixValue(def, roll.tier, roll.roll)),
				action = action,
				blocked = (if structural then blocked else code) :: ForgeTypes.ForgeError?,
				levelNeeded = if structural and blocked == "ForgeLevelTooHigh"
					then ForgeRules.levelNeeded(item, request, c)
					else nil,
				shards = Materials.count(materials, Materials.shardKey(roll.id)),
				selected = chosen ~= nil and chosen.kind == "Upgrade" and chosen.affixIndex == index,
			}
			table.insert(rows, row)
		end
	end
	local addable = #shardsOfType(compatible, slotType) > 0
	local noPotential: ForgeTypes.ForgeError? = if item.forgePotential <= 0 then "NoPotential" else nil
	-- A linha marcada do Add é a primeira vazia do tipo escolhido.
	local markAdd = chosen ~= nil and chosen.kind == "Add" and chosen.slotType == slotType
	for _ = used + 1, rowCount(item, slotType, c) do
		local action: RowAction = if addable then "Add" else "None"
		local blocked: ForgeTypes.ForgeError? = if addable then noPotential else "NoAffixSlot"
		local row: Row = { slotType = slotType, action = action, blocked = blocked, selected = markAdd }
		markAdd = false
		table.insert(rows, row)
	end
end

function ForgeView.build(
	item: Item,
	materials: Materials.Materials,
	selection: Selection?,
	ctx: ForgeTypes.ForgeContext?
): Model
	local c = ctx or ForgeRules.DEFAULT_CONTEXT
	local compatible = ForgeRules.compatibleShards(item, materials, c)
	local chosen = normalize(item, selection, compatible, c)
	local rows: { Row } = {}
	appendRows(rows, "Prefix", item, materials, chosen, compatible, c)
	appendRows(rows, "Suffix", item, materials, chosen, compatible, c)

	local request = requestFor(chosen)
	local canForge: boolean, forgeError: ForgeTypes.ForgeError? = false, nil
	local cost: ForgeTypes.CostRange? = nil
	if request then
		local ok, code = ForgeRules.validate(item, request, materials, c)
		canForge, forgeError = ok, code :: ForgeTypes.ForgeError?
		cost = ForgeRules.costRange(item, request, c)
	elseif chosen and chosen.kind == "Add" then
		forgeError = "MissingAffix"
	end

	local salvageRequest: ForgeTypes.ForgeRequest = { op = "Salvage" }
	local canSalvage = ForgeRules.validate(item, salvageRequest, materials, c)
	local prefixes, suffixes = ItemFactory.countAffixTypes(item.affixes, c.defs)
	local salvageMax = prefixes + suffixes

	return {
		potential = math.max(0, item.forgePotential),
		forgeLevel = ForgeRules.forgeLevel(item, c.config),
		levelCap = if c.characterLevel == math.huge then nil else c.characterLevel,
		levelNeeded = if request and forgeError == "ForgeLevelTooHigh"
			then ForgeRules.levelNeeded(item, request, c)
			else nil,
		rows = rows,
		selection = chosen,
		shardList = if chosen and chosen.kind == "Add" then shardsOfType(compatible, chosen.slotType) else nil,
		request = request,
		cost = cost,
		canForge = canForge,
		forgeError = forgeError,
		canSalvage = canSalvage,
		salvage = if canSalvage
			then { min = math.min(c.config.salvageMinShards, salvageMax), max = salvageMax }
			else nil,
	}
end

-- Clique no botão de uma linha → seleção nova (o mesmo botão de novo desmarca).
function ForgeView.toggleRow(current: Selection?, row: Row): Selection?
	if row.action == "Upgrade" and row.affixIndex then
		if current and current.kind == "Upgrade" and current.affixIndex == row.affixIndex then
			return nil
		end
		return { kind = "Upgrade", affixIndex = row.affixIndex }
	elseif row.action == "Add" then
		if current and current.kind == "Add" and current.slotType == row.slotType then
			return nil
		end
		return { kind = "Add", slotType = row.slotType, affixId = nil }
	end
	return current
end

-- Clique num shard da lista aberta.
function ForgeView.pickShard(current: Selection?, affixId: string): Selection?
	if current and current.kind == "Add" then
		return { kind = "Add", slotType = current.slotType, affixId = affixId }
	end
	return current
end

-- Depois de um craft aceito: subir mantém a linha escolhida (subir de novo é comum); adicionar
-- fecha a lista (a vaga foi usada).
function ForgeView.afterCraft(current: Selection?): Selection?
	if current and current.kind == "Upgrade" then
		return current
	end
	return nil
end

return table.freeze(ForgeView)
