--!strict
-- Invariantes dos dados de monstros.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)

return function(t: any)
	local expect = t.expect

	local function each(check: (id: string, def: any) -> ())
		for id, def in Monsters do
			local ok, err = pcall(check :: (string, any) -> any, id, def)
			if not ok then
				error(`{id}: {err}`)
			end
		end
	end

	-- Números positivos e mitigação dentro do teto.
	t.test("numbers are positive and mitigation is within the cap", function()
		each(function(id, def)
			expect.equal(def.id, id)
			expect.truthy(def.level >= 1 and def.level <= Constants.MAX_LEVEL)
			expect.truthy(def.maxHealth > 0)
			expect.truthy(def.moveSpeed > 0)
			expect.truthy(def.aggroRange > 0)
			expect.truthy(def.mitigation >= 0 and def.mitigation <= Constants.MITIGATION_CAP)
			expect.truthy(def.bodyRadius > 0)
		end)
	end)

	-- Coleira maior que o aggro: senão o monstro desistiria antes de alcançar quem o puxou.
	t.test("leash radius is larger than every aggro range", function()
		each(function(_, def)
			expect.truthy(MonsterConfig.LEASH_RADIUS > def.aggroRange)
			expect.truthy(MonsterConfig.ACTIVATION_RADIUS >= def.aggroRange)
		end)
	end)

	-- Ataque coerente: aviso > 0, alcance ≤ aggro, recarga cobre aviso.
	t.test("attack timings and ranges are coherent", function()
		each(function(_, def)
			local attack = def.attack
			expect.truthy(attack.windup > 0)
			expect.truthy(attack.recovery >= 0)
			expect.truthy(attack.cooldown >= attack.windup)
			expect.truthy(attack.range > 0 and attack.range <= def.aggroRange)
			expect.truthy(attack.radius > 0)
			expect.truthy(attack.baseDamage > 0)
		end)
	end)

	-- Tipo de dano, tags e nome válidos.
	t.test("damage type, tags and name are valid", function()
		each(function(_, def)
			expect.truthy(table.find(Constants.DAMAGE_TYPES, def.attack.damageType))
			for _, tag in def.attack.tags do
				expect.truthy(table.find(Constants.TAGS, tag))
			end
			expect.truthy(ptBR[def.displayNameKey])
			expect.truthy(#def.templateName > 0)
		end)
	end)
end
