--!strict
-- Invariantes dos mods de monstro, em especial os elementais (Flamejante, Congelante, Eletrizado).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local Ailments = require(ReplicatedStorage.Shared.Domains.Combat.Data.Ailments)
local MonsterMods = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterMods)
local SupportResolver = require(ReplicatedStorage.Shared.Domains.Techniques.SupportResolver)
local MonsterScaling = require(ReplicatedStorage.Shared.Domains.World.MonsterScaling)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)

local ELEMENTAL: { [string]: string } = { Burning = "Fire", Frozen = "Ice", Charged = "Lightning" }

return function(t: any)
	local expect = t.expect

	t.test("every mod has a name and a source that names it", function()
		for id, def in MonsterMods do
			expect.equal(def.id, id)
			expect.truthy(ptBR[def.displayNameKey])
			for _, modifier in def.modifiers do
				expect.equal(modifier.source, `monsterMod:{id}`)
			end
		end
	end)

	t.test("the elemental mods are the group Elemental, one per element that causes an effect", function()
		local seen: { [string]: boolean } = {}
		for id, damageType in ELEMENTAL do
			local def = MonsterMods[id]
			expect.truthy(def)
			expect.equal(def.group, "Elemental")
			expect.falsy(seen[damageType])
			seen[damageType] = true
			-- O elemento do mod tem um efeito (senão o mod não faria nada além de trocar a cor).
			local causes = false
			for _, kind in Ailments.KINDS do
				if Ailments.defs[kind].damageType == damageType then
					causes = true
				end
			end
			expect.truthy(causes)
		end
		-- Nenhum outro mod é elemental.
		for id, def in MonsterMods do
			if ELEMENTAL[id] == nil then
				expect.equal(def.group, nil)
			end
		end
	end)

	-- O golpe físico do monstro vira o elemento do mod (ConvertTo<Tipo>, a conta dos suportes), com
	-- um pouco mais de dano.
	t.test("an elemental mod converts the monster's hit and adds a little damage", function()
		local grunt = Monsters.Grunt
		local attack = grunt.attacks[1]
		expect.equal(attack.damageType, "Physical")
		for id, damageType in ELEMENTAL do
			local stack = MonsterScaling.build(grunt, 1, "Rare", { id })
			expect.equal(SupportResolver.convertedDamageType(stack, attack.tags, attack.damageType), damageType)
			local damage = stack:evaluate({ "Damage" }, attack.tags, 10)
			expect.truthy(damage > 10 and damage < 13)
		end
		-- Sem o mod, o tipo do golpe não muda.
		local plain = MonsterScaling.build(grunt, 1, "Normal", {})
		expect.equal(SupportResolver.convertedDamageType(plain, attack.tags, attack.damageType), "Physical")
	end)
end
