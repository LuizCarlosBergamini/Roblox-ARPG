--!strict
-- Invariantes dos dados da forja (§9.11) e coerência com raridades e affixes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Affixes = require(ReplicatedStorage.Shared.Domains.Items.Data.Affixes)
local Rarities = require(ReplicatedStorage.Shared.Domains.Items.Data.Rarities)
local ForgeConfig = require(ReplicatedStorage.Shared.Domains.Forge.Data.ForgeConfig)
local ForgeOps = require(ReplicatedStorage.Shared.Domains.Forge.ForgeOps)
local ForgeTypes = require(ReplicatedStorage.Shared.Domains.Forge.ForgeTypes)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any

return function(t: any)
	local expect = t.expect

	t.test("there is a cost range for every tier the forge reaches", function()
		expect.truthy(#ForgeConfig.costByTargetTier >= ForgeConfig.maxForgeTier)
	end)

	t.test("cost ranges are positive integers with min <= max, never cheaper at a higher tier", function()
		local previous = { min = 0, max = 0 }
		for _, range in ForgeConfig.costByTargetTier do
			expect.truthy(range.min >= 1 and range.min <= range.max)
			expect.equal(range.min, math.floor(range.min))
			expect.equal(range.max, math.floor(range.max))
			expect.truthy(range.min >= previous.min and range.max >= previous.max)
			previous = range
		end
	end)

	t.test("the forge never reaches drop-only tiers of any affix", function()
		for id, def in Affixes do
			for tier = 1, math.min(ForgeConfig.maxForgeTier, #def.tiers) do
				if def.tiers[tier].dropOnly then
					error(`{id}: tier {tier} é dropOnly mas a forja o alcança`)
				end
			end
		end
	end)

	t.test("shard and salvage amounts are at least one", function()
		expect.truthy(ForgeConfig.shardsPerCraft >= 1)
		expect.truthy(ForgeConfig.salvageMinShards >= 1)
	end)

	t.test("the highest forge rarity exists", function()
		expect.truthy(Rarities[ForgeConfig.maxForgeRarity] ~= nil)
	end)

	t.test("every registered op is keyed by its own id", function()
		for id, op in ForgeOps do
			expect.equal(op.id, id)
		end
		expect.truthy(ForgeOps.AddAffix and ForgeOps.UpgradeAffix and ForgeOps.Salvage)
	end)

	-- A tela da forja mostra `forge.result.<op>` depois de cada craft aceito.
	t.test("every op has a result string", function()
		for id in ForgeOps do
			if not ptBR[`forge.result.{id}`] then
				error(`falta a string forge.result.{id}`)
			end
		end
	end)

	t.test("every refusal code has a player-facing string", function()
		-- Códigos das regras + os do ForgeService (posse do item) + o da tela (pedido sem resposta).
		local codes: { string } = { "UnknownItem", "ItemEquipped", "NoReply", "NotReady" }
		for _, code in ForgeTypes.ERRORS do
			table.insert(codes, code)
		end
		for _, code in codes do
			if not ptBR[`forge.error.{code}`] then
				error(`falta a string forge.error.{code}`)
			end
		end
	end)

	-- Pontos de nível de forja: T1 vale 0 (adicionar nunca barra), cada tier vale mais que o anterior
	-- (subir sempre custa) e a tabela cobre todos os tiers que a forja alcança.
	t.test("tier points start at zero, strictly grow and cover the forge tiers", function()
		local points = ForgeConfig.tierPoints
		expect.truthy(#points >= ForgeConfig.maxForgeTier)
		expect.equal(points[1], 0)
		for tier = 2, #points do
			expect.truthy(points[tier] > points[tier - 1])
		end
	end)
end
