--!strict
-- Tipos da forja (CLAUDE.md §3: operações como estratégias registráveis em ForgeOps, nunca um
-- `if` gigante). Glyphs e runes (P1) entram como ops novas e campos opcionais no pedido.
local ItemTypes = require(script.Parent.Parent.Items.ItemTypes)
local Materials = require(script.Parent.Parent.Items.Materials)

-- Aberto (string): op nova entra só registrando a estratégia.
export type ForgeOpId = string

-- O que o jogador pediu. `affixId`: qual shard usar (AddAffix). `affixIndex`: qual affix do item
-- (UpgradeAffix), índice em `item.affixes`.
export type ForgeRequest = {
	op: ForgeOpId,
	affixId: string?,
	affixIndex: number?,
}

export type ForgeError =
	"UnknownOp"
	| "UnknownBase"
	| "NoPotential"
	| "NotEnoughShards"
	| "MissingAffix"
	| "UnknownAffix"
	| "AffixNotAllowed"
	| "AffixAlreadyPresent"
	| "NoAffixSlot"
	| "InvalidAffixIndex"
	| "MaxTier"
	| "NothingToSalvage"
	| "ForgeLevelTooHigh"

export type CostRange = { min: number, max: number }

export type ForgeConfig = {
	costByTargetTier: { CostRange },
	-- Pontos de nível de forja de um affix em cada tier (índice = tier). O item vale a soma deles
	-- (ForgeLevel); a forja não deixa a soma passar do nível do personagem.
	tierPoints: { number },
	maxForgeTier: number,
	shardsPerCraft: number,
	maxForgeRarity: ItemTypes.RarityId,
	salvageMinShards: number,
}

-- Dados que a lógica recebe (injetáveis nos testes).
export type ForgeContext = {
	defs: ItemTypes.ItemDefs,
	config: ForgeConfig,
	-- Nível de quem forja (o servidor lê do ProgressionService). Limita o nível de forja do item.
	characterLevel: number,
}

-- Uma operação da forja. `usesPotential`: precisa de potencial > 0 e o gasta.
-- `validate` só olha o item e o pedido (shards e potencial são checados por ForgeRules).
-- `apply` só é chamado depois de `validate` ok; devolve o item novo (nil = destruído) e os
-- materiais ganhos. Nunca muda o item recebido.
export type ForgeOp = {
	id: ForgeOpId,
	usesPotential: boolean,
	validate: (item: ItemTypes.ItemInstance, request: ForgeRequest, ctx: ForgeContext) -> (boolean, ForgeError?),
	-- Tier alvo do craft (escolhe a faixa de custo); nil = op sem custo de potencial.
	targetTier: (item: ItemTypes.ItemInstance, request: ForgeRequest, ctx: ForgeContext) -> number?,
	shardCost: (item: ItemTypes.ItemInstance, request: ForgeRequest, ctx: ForgeContext) -> Materials.Amounts,
	-- Pontos de nível de forja que o craft ACRESCENTA ao item (0 = não sobe; pedido inválido = 0).
	forgePoints: (item: ItemTypes.ItemInstance, request: ForgeRequest, ctx: ForgeContext) -> number,
	apply: (
		item: ItemTypes.ItemInstance,
		request: ForgeRequest,
		rng: Random,
		ctx: ForgeContext
	) -> (ItemTypes.ItemInstance?, Materials.Amounts),
}

-- Resultado de um craft aceito.
export type ForgeOutcome = {
	item: ItemTypes.ItemInstance?, -- nil = item destruído (desmanchar)
	potentialCost: number,
	spent: Materials.Amounts,
	gained: Materials.Amounts,
	materials: Materials.Materials, -- materiais depois do craft
}

local ERRORS: { ForgeError } = table.freeze({
	"UnknownOp",
	"UnknownBase",
	"NoPotential",
	"NotEnoughShards",
	"MissingAffix",
	"UnknownAffix",
	"AffixNotAllowed",
	"AffixAlreadyPresent",
	"NoAffixSlot",
	"InvalidAffixIndex",
	"MaxTier",
	"NothingToSalvage",
	"ForgeLevelTooHigh",
} :: { ForgeError })

return table.freeze({
	ERRORS = ERRORS,
})
