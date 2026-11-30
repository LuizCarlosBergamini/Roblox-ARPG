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
		end)
	end)

	t.test("level is valid and delays are positive", function()
		each(function(_, def)
			expect.truthy(validLevel(def.level))
			expect.truthy(def.resetDelay > 0)
		end)
		expect.truthy(Areas.TICK > 0)
		expect.truthy(Areas.ARENA_RETURN_MARGIN >= 0)
		expect.truthy(Areas.ENTRANCE_SPREAD >= 0)
		expect.truthy(Areas.CHECKPOINT_RADIUS > 0)
	end)
end
