--!strict
-- Invariantes dos dados de classes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local Classes = require(ReplicatedStorage.Shared.Domains.Progression.Data.Classes)
local Supports = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Supports)

return function(t: any)
	local expect = t.expect

	-- A classe padrão existe.
	t.test("the default class exists", function()
		expect.truthy(Classes.defs[Classes.DEFAULT_CLASS])
	end)

	-- Stats base presentes e positivos.
	t.test("base stats are positive", function()
		for id, def in Classes.defs do
			for _, stat in { "MaxHealth", "MaxEnergy", "EnergyRegen" } do
				local value = def.baseStats[stat]
				expect.falsy(type(value) ~= "number" or value <= 0, `{id}.{stat} inválido`)
			end
		end
	end)

	-- Entre 1 e BAR_SIZE técnicas iniciais; slots de suporte de 0 a 4 (§3).
	t.test("starting techniques fit the bar and support slots are 0..4", function()
		for _, def in Classes.defs do
			expect.truthy(#def.startingTechniques >= 1)
			expect.truthy(#def.startingTechniques <= TechniqueTypes.BAR_SIZE)
			expect.truthy(def.supportSlotsPerTechnique >= 0 and def.supportSlotsPerTechnique <= 4)
		end
	end)

	-- Campos do escopo completo já existem; nome traduzido.
	t.test("awakenings exists and the name is translated", function()
		for _, def in Classes.defs do
			expect.equal(type(def.awakenings), "table")
			expect.truthy(ptBR[def.displayNameKey])
		end
	end)
	-- Suportes iniciais existem e não se repetem.
	t.test("starting supports exist and are unique", function()
		for classId, def in Classes.defs do
			local seen, invalid = {}, {}
			for _, supportId in def.startingSupports do
				if not Supports[supportId] or seen[supportId] then
					table.insert(invalid, `{classId}: {supportId}`)
				end
				seen[supportId] = true
			end
			-- A lista pode ser vazia; a falha mostra os ids inválidos ou repetidos.
			expect.equal(table.concat(invalid, ", "), "")
		end
	end)
end
