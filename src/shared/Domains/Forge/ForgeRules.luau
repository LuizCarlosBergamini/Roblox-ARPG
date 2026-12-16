--!strict
-- Regras da forja (lógica pura; o servidor aplica, a UI usa as mesmas funções para a prévia).
--   • cada op (ForgeOps) diz o que valida, qual tier atinge e quantos shards gasta;
--   • aqui ficam as regras comuns: potencial > 0 para ops que o gastam, shards suficientes e o
--     custo de potencial sorteado na faixa do tier alvo (Data/ForgeConfig), nunca abaixo de 0;
--   • RNG só pela `rng` recebida (§9.2: o servidor cria `Random.new(seed)` e registra a seed).
-- Nada muda o item ou os materiais recebidos: o resultado é um item e materiais novos.
local ItemFactory = require(script.Parent.Parent.Items.ItemFactory)
local ItemTypes = require(script.Parent.Parent.Items.ItemTypes)
local Materials = require(script.Parent.Parent.Items.Materials)
local ForgeConfig = require(script.Parent.Data.ForgeConfig)
local ForgeLevel = require(script.Parent.ForgeLevel)
local ForgeOps = require(script.Parent.ForgeOps)
local ForgeTypes = require(script.Parent.ForgeTypes)

type Item = ItemTypes.ItemInstance

-- Um shard que pode ir no item agora (lista da UI ao clicar em `+`).
export type CompatibleShard = {
	affixId: string,
	slotType: ItemTypes.AffixSlotType,
	count: number, -- quantos o jogador tem (0 = mostra, mas não dá para usar)
}

-- Sem nível de personagem (prévias e testes): o limite de nível de forja não se aplica. O servidor
-- NUNCA usa este contexto; usa `contextFor(nível do jogador)`.
local DEFAULT_CONTEXT: ForgeTypes.ForgeContext = table.freeze({
	defs = ItemFactory.DEFAULT_DEFS,
	config = ForgeConfig,
	characterLevel = math.huge,
})

local ForgeRules = {}

ForgeRules.DEFAULT_CONTEXT = DEFAULT_CONTEXT

-- Contexto da forja de um personagem do nível dado (dados reais).
function ForgeRules.contextFor(characterLevel: number): ForgeTypes.ForgeContext
	return {
		defs = ItemFactory.DEFAULT_DEFS,
		config = ForgeConfig,
		characterLevel = characterLevel,
	}
end

-- Nível de forja do item (soma dos pontos de tier dos affixes).
function ForgeRules.forgeLevel(item: Item, config: ForgeTypes.ForgeConfig?): number
	return ForgeLevel.of(item, config or ForgeConfig)
end

local function opOf(request: ForgeTypes.ForgeRequest): ForgeTypes.ForgeOp?
	return ForgeOps[request.op]
end

-- Faixa de potencial de um tier alvo; tier fora da tabela usa a ponta mais próxima.
local function rangeFor(tier: number, config: ForgeTypes.ForgeConfig): ForgeTypes.CostRange
	local ranges = config.costByTargetTier
	return ranges[math.clamp(math.floor(tier), 1, #ranges)]
end

-- O pedido pode ser feito neste item com estes materiais? (ok, código do erro)
function ForgeRules.validate(
	item: Item,
	request: ForgeTypes.ForgeRequest,
	materials: Materials.Materials,
	ctx: ForgeTypes.ForgeContext?
): (boolean, ForgeTypes.ForgeError?)
	local c = ctx or DEFAULT_CONTEXT
	local op = opOf(request)
	if not op then
		return false, "UnknownOp"
	end
	if op.usesPotential and item.forgePotential <= 0 then
		return false, "NoPotential"
	end
	local ok, code = op.validate(item, request, c)
	if not ok then
		return false, code :: ForgeTypes.ForgeError?
	end
	-- Só crafts que ACRESCENTAM pontos são barrados; item já acima do nível segue usável.
	local needed = ForgeRules.levelNeeded(item, request, c)
	if needed and needed > c.characterLevel then
		return false, "ForgeLevelTooHigh"
	end
	if not Materials.has(materials, op.shardCost(item, request, c)) then
		return false, "NotEnoughShards"
	end
	return true, nil
end

-- Nível de personagem que este craft exige: o nível de forja que o item teria depois. nil = o craft
-- não acrescenta pontos (adicionar no T1, desmanchar) e portanto nunca é barrado pelo nível.
function ForgeRules.levelNeeded(item: Item, request: ForgeTypes.ForgeRequest, ctx: ForgeTypes.ForgeContext?): number?
	local c = ctx or DEFAULT_CONTEXT
	local op = opOf(request)
	if not op then
		return nil
	end
	local added = op.forgePoints(item, request, c)
	if added <= 0 then
		return nil
	end
	return ForgeLevel.of(item, c.config) + added
end

-- Custo de potencial que o pedido pode ter (prévia "gasta 1–3"), já limitado ao potencial que
-- o item tem. nil = op sem custo de potencial ou pedido inválido.
function ForgeRules.costRange(
	item: Item,
	request: ForgeTypes.ForgeRequest,
	ctx: ForgeTypes.ForgeContext?
): ForgeTypes.CostRange?
	local c = ctx or DEFAULT_CONTEXT
	local op = opOf(request)
	if not op or not op.usesPotential then
		return nil
	end
	local tier = op.targetTier(item, request, c)
	if not tier then
		return nil
	end
	local range = rangeFor(tier, c.config)
	local potential = math.max(0, item.forgePotential)
	return { min = math.min(range.min, potential), max = math.min(range.max, potential) }
end

-- Faz o craft. (true, ForgeOutcome) ou (false, código); em erro nada é sorteado.
-- Ordem dos sorteios (fixa, para a seed reproduzir o craft): custo de potencial, depois a op.
function ForgeRules.apply(
	item: Item,
	request: ForgeTypes.ForgeRequest,
	materials: Materials.Materials,
	rng: Random,
	ctx: ForgeTypes.ForgeContext?
): (boolean, ForgeTypes.ForgeOutcome | ForgeTypes.ForgeError)
	local c = ctx or DEFAULT_CONTEXT
	local ok, code = ForgeRules.validate(item, request, materials, c)
	if not ok then
		return false, code :: ForgeTypes.ForgeError
	end
	local op = opOf(request) :: ForgeTypes.ForgeOp
	local cost = 0
	if op.usesPotential then
		local tier = op.targetTier(item, request, c) :: number
		local range = rangeFor(tier, c.config)
		cost = math.min(rng:NextInteger(range.min, range.max), item.forgePotential)
	end
	local spent = op.shardCost(item, request, c)
	local result, gained = op.apply(item, request, rng, c)
	if result and cost > 0 then
		result.forgePotential = item.forgePotential - cost
	end
	local afterSpend = Materials.spend(materials, spent) :: Materials.Materials
	return true,
		{
			item = result,
			potentialCost = cost,
			spent = spent,
			gained = gained,
			materials = Materials.add(afterSpend, gained),
		}
end

-- Affixes que um shard poderia adicionar a este item agora (permitidos no slot, ainda não no
-- item, com vaga), com quantos shards o jogador tem. Ordem: prefixos, depois sufixos, por id.
function ForgeRules.compatibleShards(
	item: Item,
	materials: Materials.Materials,
	ctx: ForgeTypes.ForgeContext?
): { CompatibleShard }
	local c = ctx or DEFAULT_CONTEXT
	local slot = ItemFactory.slotOf(item, c.defs)
	local add = ForgeOps.AddAffix
	local result: { CompatibleShard } = {}
	if not slot or not add then
		return result
	end
	for _, def in ItemFactory.allowedAffixes(slot, c.defs) do
		local request = { op = add.id, affixId = def.id }
		if add.validate(item, request, c) then
			table.insert(result, {
				affixId = def.id,
				slotType = def.slotType,
				count = Materials.count(materials, Materials.shardKey(def.id)),
			})
		end
	end
	table.sort(result, function(a, b)
		if a.slotType ~= b.slotType then
			return a.slotType == "Prefix"
		end
		return a.affixId < b.affixId
	end)
	return result
end

return table.freeze(ForgeRules)
