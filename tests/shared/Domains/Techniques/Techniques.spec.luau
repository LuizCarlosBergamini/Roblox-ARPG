--!strict
-- Invariantes dos dados de técnicas (§9.11: dados em Data/ também são regra).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local Classes = require(ReplicatedStorage.Shared.Domains.Progression.Data.Classes)

return function(t: any)
	local expect = t.expect

	local function each(check: (id: string, def: any) -> ())
		for id, def in Techniques do
			local ok, err = pcall(check :: (string, any) -> any, id, def)
			if not ok then
				error(`{id}: {err}`)
			end
		end
	end

	-- id bate com a chave; tags, tipo de dano e castType conhecidos.
	t.test("ids match keys and tags/damage types/cast types are known", function()
		each(function(id, def)
			expect.equal(def.id, id)
			expect.truthy(#def.tags > 0)
			for _, tag in def.tags do
				expect.truthy(table.find(Constants.TAGS, tag))
			end
			expect.truthy(table.find(Constants.DAMAGE_TYPES, def.damageType))
			expect.truthy(table.find(TechniqueTypes.CAST_TYPES, def.castType))
		end)
	end)

	-- Números válidos.
	t.test("numbers are valid", function()
		each(function(_, def)
			expect.truthy(def.baseDamage > 0)
			expect.truthy(def.energyCost >= 0)
			expect.truthy(def.cooldown >= 0)
			expect.truthy(def.range > 0)
		end)
	end)

	-- Nome existe na tabela de strings.
	t.test("displayNameKey exists in pt-BR", function()
		each(function(_, def)
			expect.truthy(ptBR[def.displayNameKey])
		end)
	end)

	-- Todo efeito tem estratégia no servidor (ModuleScript Effects/<kind>).
	t.test("every effect kind has a server strategy", function()
		local effects = ServerScriptService.Server.Domains.Combat.Effects
		for _, kind in TechniqueTypes.EFFECT_KINDS do
			local module = effects:FindFirstChild(kind)
			if not (module and module:IsA("ModuleScript")) then
				error(`falta Effects/{kind}`)
			end
		end
		each(function(_, def)
			expect.truthy(table.find(TechniqueTypes.EFFECT_KINDS, def.effect.kind))
		end)
	end)

	-- Parâmetros de efeito válidos para o tipo.
	t.test("effect parameters are valid for their kind", function()
		each(function(_, def)
			local effect = def.effect
			if effect.kind == "Projectile" then
				expect.truthy((effect.speed or 0) > 0)
				expect.truthy((effect.radius or 0) > 0)
				expect.truthy((effect.count or 0) >= 1)
				expect.truthy((effect.pierce or 0) >= 0)
			elseif effect.kind == "MeleeArea" then
				expect.truthy((effect.radius or 0) > 0)
				expect.truthy((effect.offset or 0) >= 0)
			end
		end)
	end)

	-- Técnicas iniciais de toda classe existem.
	t.test("every class starting technique exists", function()
		for classId, classDef in Classes.defs do
			for _, techniqueId in classDef.startingTechniques do
				if not Techniques[techniqueId] then
					error(`{classId}: técnica inicial desconhecida {techniqueId}`)
				end
			end
		end
	end)
end
