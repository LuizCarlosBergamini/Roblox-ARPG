--!strict
-- Invariantes dos dados de áreas (Data/Areas).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local Areas = require(ReplicatedStorage.Shared.Domains.World.Data.Areas)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)

return function(t: any)
	local expect = t.expect

	local function each(check: (id: string, def: any) -> ())
		for id, def in Areas.defs do
			local ok, err = pcall(check :: (string, any) -> any, id, def)
			if not ok then
				error(`{id}: {err}`)
			end
		end
	end

	local function validLevel(level: number): boolean
		return level >= 1 and level <= Constants.MAX_LEVEL and level == math.floor(level)
	end

	t.test("there is at least one area and the default area exists", function()
		expect.truthy(next(Areas.defs) ~= nil)
		expect.truthy(Areas.defs[Areas.DEFAULT_AREA])
	end)

	t.test("id matches the key and the name has a string", function()
		each(function(id, def)
			expect.equal(def.id, id)
			expect.truthy(ptBR[def.displayNameKey])
		end)
	end)

	-- Todo pacote: monstros que existem e não são chefes, contagem inteira ≥ 1, chance de raro
	-- em [0, 1] e nível final dentro de 1..MAX_LEVEL.
	t.test("packs reference existing non-boss monsters with valid counts, chances and levels", function()
		each(function(_, def)
			expect.truthy(next(def.packs) ~= nil)
			for packId, pack in def.packs do
				expect.truthy(#pack.monsters > 0)
				for _, entry in pack.monsters do
					local monster = Monsters[entry.id]
					if not monster then
						error(`{packId}: monstro desconhecido {entry.id}`)
					end
					expect.truthy(monster.behavior ~= "Boss")
					expect.truthy(entry.count >= 1 and entry.count == math.floor(entry.count))
				end
				expect.truthy(pack.rareChance >= 0 and pack.rareChance <= 1)
				expect.truthy(validLevel(def.level + pack.levelOffset))
			end
		end)
	end)

	t.test("the boss exists, is a boss and has a valid level", function()
		each(function(_, def)
			local boss = def.boss
			if not boss then
				return
			end
			local monster = Monsters[boss.monsterId]
			expect.truthy(monster)
			expect.equal(monster.behavior, "Boss")
			expect.truthy(validLevel(def.level + boss.levelOffset))
			expect.truthy(boss.resetDelay > 0)
		end)
	end)

	-- Ato 1: cada área começa acima do pacote mais forte da anterior, e só a última tem chefe, acima
	-- de tudo (o jogador nunca encontra um trecho mais fácil ao avançar).
	t.test("the act gets harder from area to area and ends with the boss", function()
		local strongest = 0
		for _, id in { "Area1", "Area2", "Area3" } do
			local def = Areas.defs[id]
			local top = 0
			for _, pack in def.packs do
				local level = def.level + pack.levelOffset
				expect.truthy(level > strongest)
				top = math.max(top, level)
			end
			strongest = top
			expect.equal(def.boss ~= nil, id == "Area3")
			if def.boss then
				expect.truthy(def.level + def.boss.levelOffset > top)
			end
		end
	end)

	t.test("level is valid and delays are positive", function()
		each(function(_, def)
			expect.truthy(validLevel(def.level))
		end)
		expect.truthy(Areas.TICK > 0)
		expect.truthy(Areas.ARENA_RETURN_MARGIN >= 0)
		expect.truthy(Areas.ENTRANCE_SPREAD >= 0)
		expect.truthy(Areas.CHECKPOINT_RADIUS > 0)
	end)

	-- Chance de mod elemental nos raros: válida, e mais comum no bambuzal e no santuário que no pátio.
	t.test("the elemental mod chance is valid and grows after the first area", function()
		each(function(_, def)
			for _, pack in def.packs do
				expect.truthy(pack.elementalChance >= 0 and pack.elementalChance <= 1)
			end
		end)
		local function chanceOf(id: string): number
			local first = nil
			for _, pack in Areas.defs[id].packs do
				if first == nil then
					first = pack.elementalChance
				end
				expect.equal(pack.elementalChance, first)
			end
			return first :: number
		end
		expect.truthy(chanceOf("Area2") > chanceOf("Area1"))
		expect.truthy(chanceOf("Area3") >= chanceOf("Area2"))
	end)

	-- Renascimento: atraso positivo, e o raio livre maior que o aggro de qualquer monstro do pacote
	-- (ninguém vê o pacote aparecer).
	t.test("every pack respawns after a delay and only when nobody is close", function()
		each(function(_, def)
			for packId, pack in def.packs do
				expect.truthy(pack.respawnDelay > 0)
				for _, entry in pack.monsters do
					local aggro = Monsters[entry.id].aggroRange
					if pack.respawnClearRadius <= aggro then
						error(
							`{packId}: raio livre {pack.respawnClearRadius} não passa do aggro {aggro} de {entry.id}`
						)
					end
				end
			end
		end)
	end)
end
