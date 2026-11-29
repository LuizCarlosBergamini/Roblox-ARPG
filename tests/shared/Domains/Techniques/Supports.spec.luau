--!strict
-- Invariantes dos dados de suportes (§9.11: dados em Data/ também são regra).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local Supports = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Supports)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local SupportResolver = require(ReplicatedStorage.Shared.Domains.Techniques.SupportResolver)

local MODIFIER_KINDS = { "Flat", "Increased", "More" }

return function(t: any)
	local expect = t.expect

	local function each(check: (id: string, def: any) -> ())
		for id, def in Supports do
			local ok, err = pcall(check :: (string, any) -> any, id, def)
			if not ok then
				error(`{id}: {err}`)
			end
		end
	end

	-- MVP exige no mínimo 6 suportes (§2.1).
	t.test("there are at least 6 supports", function()
		local count = 0
		for _ in Supports do
			count += 1
		end
		expect.truthy(count >= 6)
	end)

	-- id bate com a chave; nome e descrição traduzidos.
	t.test("ids match keys and strings exist", function()
		each(function(id, def)
			expect.equal(def.id, id)
			expect.truthy(ptBR[def.displayNameKey])
			expect.truthy(ptBR[def.descriptionKey])
		end)
	end)

	-- Tags conhecidas.
	t.test("required and excluded tags are known", function()
		each(function(_, def)
			for _, tag in def.requiredTags do
				expect.truthy(table.find(Constants.TAGS, tag))
			end
			for _, tag in def.excludedTags or {} do
				expect.truthy(table.find(Constants.TAGS, tag))
			end
		end)
	end)

	-- Modifiers válidos, com fonte "support:<id>".
	t.test("modifiers are valid and sourced from the support", function()
		each(function(id, def)
			expect.truthy(#def.modifiers > 0)
			for _, modifier in def.modifiers do
				expect.equal(type(modifier.stat), "string")
				expect.truthy(table.find(MODIFIER_KINDS, modifier.kind))
				expect.equal(type(modifier.value), "number")
				expect.equal(modifier.source, `support:{id}`)
			end
		end)
	end)

	-- Custo multiplicado nunca zera nem reduz (suporte nunca barateia).
	t.test("cost multipliers are at least 1", function()
		each(function(_, def)
			expect.truthy(def.costMultiplier >= 1)
		end)
	end)

	-- Overrides usam valores conhecidos.
	t.test("overrides use known cast types and echo modes", function()
		each(function(_, def)
			local overrides = def.overrides
			if overrides then
				if overrides.castType then
					expect.truthy(table.find(TechniqueTypes.CAST_TYPES, overrides.castType))
				end
				if overrides.echoMode then
					expect.truthy(table.find(TechniqueTypes.ECHO_MODES, overrides.echoMode))
				end
			end
		end)
	end)

	-- Todo suporte afeta pelo menos uma técnica existente (nada encaixável em lugar nenhum).
	t.test("every support affects at least one technique", function()
		each(function(_, def)
			local any = false
			for _, technique in Techniques do
				if SupportResolver.isCompatible(def, technique) then
					any = true
				end
			end
			expect.truthy(any)
		end)
	end)

	-- Combinação de referência: Eco Fantasma e Canhão Celeste aceitam suportes (§2.1).
	t.test("Celestial Cannon accepts DoubleCharge, Multiply, Spiral and WidenedArea", function()
		for _, id in { "DoubleCharge", "Multiply", "Spiral", "WidenedArea" } do
			if not SupportResolver.isCompatible(Supports[id], Techniques.CelestialCannon) then
				error(`{id} deveria afetar o Canhão Celeste`)
			end
		end
	end)
end
