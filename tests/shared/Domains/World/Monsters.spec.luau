--!strict
-- Invariantes dos dados de monstros (Monsters, MonsterMods, MonsterRarity, MonsterLevels).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)
local MonsterLevels = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterLevels)
local MonsterMods = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterMods)
local MonsterRarity = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterRarity)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)

local BEHAVIORS = { "Melee", "Ranged", "Lunge", "Boss" }
local SHAPES = { "Circle", "Line", "Projectile", "Nova" }
-- Stats que o monstro lê do próprio stack (MonsterScaling) ou o DamageCalculator lê no golpe.
local MONSTER_STATS = { "MaxHealth", "MoveSpeed", "AttackSpeed", "Mitigation", "Damage" }
for _, damageType in Constants.DAMAGE_TYPES do
	table.insert(MONSTER_STATS, damageType .. "Damage")
	-- Mods elementais convertem o golpe do monstro (MonsterService.strike lê ConvertTo<Tipo>).
	table.insert(MONSTER_STATS, "ConvertTo" .. damageType)
end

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

	local function eachAttack(check: (def: any, attack: any) -> ())
		each(function(_, def)
			for _, attack in def.attacks do
				local ok, err = pcall(check :: (any, any) -> any, def, attack)
				if not ok then
					error(`{attack.id}: {err}`)
				end
			end
		end)
	end

	-- Números positivos e mitigação dentro do teto.
	t.test("numbers are positive and mitigation is within the cap", function()
		each(function(id, def)
			expect.equal(def.id, id)
			expect.truthy(table.find(BEHAVIORS, def.behavior))
			expect.truthy(def.level >= 1 and def.level <= Constants.MAX_LEVEL)
			expect.truthy(def.maxHealth > 0)
			expect.truthy(def.moveSpeed > 0)
			expect.truthy(def.aggroRange > 0)
			expect.truthy(def.mitigation >= 0 and def.mitigation <= Constants.MITIGATION_CAP)
			expect.truthy(def.bodyRadius > 0)
			expect.truthy(def.rootHeight == nil or def.rootHeight > 0)
			expect.truthy(def.xpReward > 0)
			expect.truthy(#def.attacks > 0)
		end)
	end)

	-- Coleira maior que o aggro: senão o monstro desistiria antes de alcançar quem o puxou.
	t.test("leash radius is larger than every aggro range", function()
		each(function(_, def)
			expect.truthy(MonsterConfig.LEASH_RADIUS > def.aggroRange)
			expect.truthy(MonsterConfig.ACTIVATION_RADIUS >= def.aggroRange)
		end)
	end)

	-- Ids de ataque únicos dentro do monstro (a rotação do chefe usa o id).
	t.test("attack ids are unique within each monster", function()
		each(function(_, def)
			local seen: { [string]: boolean } = {}
			for _, attack in def.attacks do
				expect.truthy(type(attack.id) == "string" and #attack.id > 0)
				expect.falsy(seen[attack.id])
				seen[attack.id] = true
			end
		end)
	end)

	-- Ataque coerente: aviso > 0, alcance ≤ aggro, recarga cobre aviso.
	t.test("attack timings and ranges are coherent", function()
		eachAttack(function(def, attack)
			expect.truthy(table.find(SHAPES, attack.shape))
			expect.truthy(attack.windup > 0)
			expect.truthy(attack.recovery >= 0)
			expect.truthy(attack.cooldown >= attack.windup)
			expect.truthy(attack.range > 0 and attack.range <= def.aggroRange)
			expect.truthy(attack.radius > 0)
			expect.truthy(attack.baseDamage > 0)
		end)
	end)

	-- Cada forma tem os campos de que precisa.
	t.test("each shape has the fields it needs", function()
		eachAttack(function(_, attack)
			if attack.shape == "Line" then
				expect.truthy(attack.length and attack.length > 0)
			elseif attack.shape == "Projectile" or attack.shape == "Nova" then
				expect.truthy(attack.length and attack.length > 0)
				expect.truthy(attack.speed and attack.speed > 0)
				expect.truthy(type(attack.vfxId) == "string" and #attack.vfxId > 0)
				-- O cliente decide pelo id quem desenha: não pode ser o de uma técnica.
				expect.falsy(Techniques[attack.vfxId])
			end
			if attack.shape == "Nova" then
				expect.truthy(attack.count and attack.count >= 2 and attack.count == math.floor(attack.count))
			end
			-- Projétil precisa alcançar onde o monstro começa a atirar.
			if attack.shape ~= "Circle" then
				expect.truthy(attack.length >= attack.range)
			end
		end)
	end)

	-- Avanço só em faixa, dentro da faixa avisada e com velocidade.
	t.test("lunges are Line attacks that stay inside the telegraph", function()
		eachAttack(function(_, attack)
			if attack.lunge ~= nil then
				expect.equal(attack.shape, "Line")
				expect.truthy(attack.lunge > 0 and attack.lunge <= attack.length)
				expect.truthy(attack.dashSpeed and attack.dashSpeed > 0)
				-- O avanço termina antes de o monstro voltar a agir.
				expect.truthy(attack.lunge / attack.dashSpeed <= attack.recovery)
			end
		end)
	end)

	-- À distância: distância preferida > 0 e dentro do alcance do primeiro ataque.
	t.test("ranged monsters keep a preferred range inside their attack range", function()
		each(function(_, def)
			if def.behavior == "Ranged" then
				expect.truthy(def.preferredRange and def.preferredRange > 0)
				expect.truthy(def.preferredRange <= def.attacks[1].range)
			end
		end)
	end)

	-- Chefe: fúria entre 0 e 1, avisos só encurtam, rotações não vazias com ataques existentes.
	t.test("bosses have a valid rotation and enrage", function()
		each(function(_, def)
			if def.behavior ~= "Boss" then
				expect.equal(def.boss, nil)
				return
			end
			local boss = def.boss
			expect.truthy(boss)
			expect.truthy(boss.enrageThreshold > 0 and boss.enrageThreshold < 1)
			expect.truthy(boss.enrageWindupMultiplier > 0 and boss.enrageWindupMultiplier <= 1)
			for _, rotation in { boss.rotation, boss.enragedRotation } do
				expect.truthy(#rotation > 0)
				for _, attackId in rotation do
					local found = false
					for _, attack in def.attacks do
						found = found or attack.id == attackId
					end
					if not found then
						error(`rotação cita ataque inexistente: {attackId}`)
					end
				end
			end
		end)
	end)

	-- Tipo de dano, tags e nome válidos.
	t.test("damage type, tags and name are valid", function()
		eachAttack(function(_, attack)
			expect.truthy(table.find(Constants.DAMAGE_TYPES, attack.damageType))
			for _, tag in attack.tags do
				expect.truthy(table.find(Constants.TAGS, tag))
			end
		end)
		each(function(_, def)
			expect.truthy(ptBR[def.displayNameKey])
			expect.truthy(#def.templateName > 0)
		end)
	end)

	t.describe("MonsterMods", function()
		-- Todo mod tem nome, ao menos um Modifier, fonte própria e stats que o monstro lê.
		t.test("every mod has a name and valid modifiers", function()
			for id, mod in MonsterMods do
				expect.equal(mod.id, id)
				expect.truthy(ptBR[mod.displayNameKey])
				expect.truthy(#mod.modifiers > 0)
				for _, modifier in mod.modifiers do
					expect.equal(modifier.source, `monsterMod:{id}`)
					if not table.find(MONSTER_STATS, modifier.stat) then
						error(`{id}: stat que o monstro não lê: {modifier.stat}`)
					end
					expect.truthy(modifier.kind == "Flat" or modifier.kind == "Increased" or modifier.kind == "More")
					expect.truthy(modifier.value > 0)
				end
			end
		end)
	end)

	t.describe("MonsterRarity", function()
		-- Normal sem mods nem bônus; nenhuma raridade pede mais mods do que existem.
		t.test("Normal has no mods or modifiers and mod counts fit the pool", function()
			local normal = MonsterRarity.defs[MonsterRarity.NORMAL]
			expect.equal(normal.modCount, 0)
			expect.equal(#normal.modifiers, 0)
			expect.equal(normal.xpMultiplier, 1)
			local modTotal = 0
			for _ in MonsterMods do
				modTotal += 1
			end
			for id, rarity in MonsterRarity.defs do
				expect.equal(rarity.id, id)
				expect.truthy(ptBR[rarity.displayNameKey])
				expect.truthy(rarity.modCount >= 0 and rarity.modCount <= modTotal)
				expect.truthy(rarity.xpMultiplier >= 1)
				for _, modifier in rarity.modifiers do
					expect.truthy(table.find(MONSTER_STATS, modifier.stat))
				end
			end
		end)

		-- Raro: 2 mods e o triplo da vida (More +200%), como decidido no plano.
		t.test("Rare has two mods and triple health", function()
			local rare = MonsterRarity.defs[MonsterRarity.RARE]
			expect.equal(rare.modCount, 2)
			local more = 1
			for _, modifier in rare.modifiers do
				if modifier.stat == "MaxHealth" and modifier.kind == "More" then
					more *= 1 + modifier.value
				end
			end
			expect.near(more, 3)
		end)

		-- Chance padrão de raro é uma probabilidade.
		t.test("the default rare chance is a probability", function()
			expect.truthy(MonsterRarity.DEFAULT_RARE_CHANCE >= 0 and MonsterRarity.DEFAULT_RARE_CHANCE <= 1)
		end)
	end)

	-- Crescimento por nível positivo (monstros nunca ficam mais fracos subindo de nível).
	t.test("level growth is positive", function()
		expect.truthy(MonsterLevels.healthGrowth > 0)
		expect.truthy(MonsterLevels.damageGrowth > 0)
	end)
end
