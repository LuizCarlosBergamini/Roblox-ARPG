--!strict
-- Invariantes dos dados de desbloqueio, das classes e da curva (§9.11: dados também são regra).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local Classes = require(ReplicatedStorage.Shared.Domains.Progression.Data.Classes)
local UnlockRules = require(ReplicatedStorage.Shared.Domains.Progression.UnlockRules)
local SaveSchema = require(ReplicatedStorage.Shared.Domains.Player.SaveSchema)
local Supports = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Supports)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)

local DEFS: UnlockRules.Defs = { techniques = Techniques :: any, supports = Supports :: any }

local function isInteger(value: any): boolean
	return type(value) == "number" and math.floor(value) == value
end

return function(t: any)
	local expect = t.expect

	-- Todo desbloqueio tem nível inteiro em 1..MAX_LEVEL e custo inteiro ≥ 0.
	t.test("every unlock has a level in 1..MAX_LEVEL and a cost >= 0", function()
		for _, list in { Techniques :: any, Supports :: any } do
			for id, def in list do
				local unlock = def.unlock
				if type(unlock) ~= "table" then
					error(`{id}: falta unlock`)
				end
				if not isInteger(unlock.level) or unlock.level < 1 or unlock.level > Constants.MAX_LEVEL then
					error(`{id}: nível de desbloqueio inválido {tostring(unlock.level)}`)
				end
				if not isInteger(unlock.cost) or unlock.cost < 0 then
					error(`{id}: custo inválido {tostring(unlock.cost)}`)
				end
			end
		end
	end)

	-- Toda técnica tem descrição traduzida (a tela de desbloqueios mostra).
	t.test("every technique description is translated", function()
		for id, def in Techniques do
			if not ptBR[def.descriptionKey] then
				error(`{id}: falta {def.descriptionKey}`)
			end
		end
	end)

	-- Kit inicial: existe, é desbloqueável no nível 1 e a classe começa com pontos ≥ 0.
	t.test("class starting kits exist, are level 1 and start with points >= 0", function()
		for classId, classDef in Classes.defs do
			expect.truthy(isInteger(classDef.startingPoints) and classDef.startingPoints >= 0)
			for _, id in classDef.startingTechniques do
				local def = Techniques[id]
				if not def or def.unlock.level ~= 1 then
					error(`{classId}: técnica inicial {id} inválida ou acima do nível 1`)
				end
			end
			for _, id in classDef.startingSupports do
				local def = Supports[id]
				if not def or def.unlock.level ~= 1 then
					error(`{classId}: suporte inicial {id} inválido ou acima do nível 1`)
				end
			end
		end
	end)

	-- Ganho por nível: números ≥ 0 (nível nunca tira stat).
	t.test("perLevel stats are non-negative numbers", function()
		for classId, classDef in Classes.defs do
			for stat, value in classDef.perLevel do
				if type(value) ~= "number" or value < 0 or value ~= value then
					error(`{classId}.perLevel.{stat} inválido`)
				end
			end
		end
	end)

	-- Toda classe fica mais forte a cada nível: dano, vida e energia.
	t.test("every class gains damage, health and energy per level", function()
		for classId, classDef in Classes.defs do
			for _, stat in { "Damage", "MaxHealth", "MaxEnergy" } do
				if not ((classDef.perLevel[stat] or 0) > 0) then
					error(`{classId}.perLevel.{stat} deveria ser > 0`)
				end
			end
		end
	end)

	-- Curva e pontos por nível válidos.
	t.test("the XP curve and points per level are valid", function()
		local curve = Constants.XP_CURVE
		expect.truthy(curve.base > 0)
		expect.truthy(curve.linear >= 0)
		expect.truthy(curve.quadratic >= 0)
		expect.truthy(isInteger(Constants.POINTS_PER_LEVEL) and Constants.POINTS_PER_LEVEL >= 0)
	end)

	-- Combinação de referência do MVP (Eco Fantasma + Canhão Celeste) alcançável no nível 4
	-- por um personagem novo, com os dados reais.
	t.test("a new Fighter can own Phantom Echo + Celestial Cannon at level 4", function()
		local classDef = Classes.defs.Fighter
		local character = SaveSchema.newCharacter("c1", classDef)
		local kit: UnlockRules.Kit = {
			ownedTechniques = character.techniques.owned,
			ownedSupports = character.ownedSupports,
			loadout = SaveSchema.toLoadout(character),
		}
		expect.equal(UnlockRules.unlock(kit, 3, classDef, DEFS, "Technique", "PhantomEcho"), "LevelTooLow")
		expect.equal(UnlockRules.unlock(kit, 4, classDef, DEFS, "Technique", "CelestialCannon"), "Ok")
		expect.equal(UnlockRules.unlock(kit, 4, classDef, DEFS, "Technique", "PhantomEcho"), "Ok")
		expect.truthy(UnlockRules.availablePoints(4, kit, classDef, DEFS) >= 0)
	end)

	-- Com todos os pontos até o nível máximo dá para ter tudo (nada fica inalcançável).
	t.test("everything is affordable by MAX_LEVEL", function()
		for _, classDef in Classes.defs do
			local total = 0
			for _, list in { Techniques :: any, Supports :: any } do
				for _, def in list do
					total += def.unlock.cost
				end
			end
			expect.truthy(UnlockRules.earnedPoints(Constants.MAX_LEVEL, classDef) >= total)
		end
	end)
end
