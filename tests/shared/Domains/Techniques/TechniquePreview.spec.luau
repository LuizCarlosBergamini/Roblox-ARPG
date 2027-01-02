--!strict
-- TechniquePreview: a prévia dos tooltips tem de bater com o que o servidor causa. O spec principal
-- percorre TODA técnica × suporte (sozinho e em pares) dos dados reais e compara com o caminho do
-- servidor (TechniqueService.cast: stack do lançador + extras → SupportResolver → DamageCalculator).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Constants = require(Shared.Core.Constants)
local BeamRules = require(Shared.Domains.Combat.BeamRules)
local DamageCalculator = require(Shared.Domains.Combat.DamageCalculator)
local EffectGeometry = require(Shared.Domains.Techniques.EffectGeometry)
local Supports = require(Shared.Domains.Techniques.Data.Supports)
local Techniques = require(Shared.Domains.Techniques.Data.Techniques)
local SupportResolver = require(Shared.Domains.Techniques.SupportResolver)
local TechniqueModifiers = require(Shared.Domains.Techniques.TechniqueModifiers)
local TechniquePreview = require(Shared.Domains.Techniques.TechniquePreview)
local TechniqueRules = require(Shared.Domains.Techniques.TechniqueRules)
local TechniqueTypes = require(Shared.Domains.Techniques.TechniqueTypes)

-- Defs fixas do teste: independem do balanceamento em Data/.
local BOLT: any = {
	id = "Bolt",
	tags = { "Projectile", "Attack" },
	damageType = "Physical",
	baseDamage = 10,
	energyCost = 10,
	cooldown = 1,
	range = 50,
	castType = "Instant",
	effect = { kind = "Projectile", count = 1, pierce = 0, speed = 80, radius = 1 },
}
local BLAST: any = {
	id = "Blast",
	tags = { "Energy", "Channelled", "Beam" },
	damageType = "Lightning",
	baseDamage = 20,
	energyCost = 20,
	cooldown = 2,
	range = 60,
	castType = "Charge",
	charge = { minTime = 0.25, fullTime = 1.5, minMultiplier = 0.5, maxMultiplier = 1.5, moveSpeedMultiplier = 0.5 },
	effect = { kind = "Beam", width = 3, duration = 0.4, spread = 14, sweepDegrees = 360, repeatDelay = 0.3 },
}
local BURST: any = {
	id = "Burst",
	tags = { "Melee", "Area" },
	damageType = "Physical",
	baseDamage = 30,
	energyCost = 20,
	cooldown = 2,
	range = 10,
	castType = "Instant",
	effect = { kind = "MeleeArea", offset = 4, radius = 7 },
}
local STEP: any = {
	id = "Step",
	tags = { "Movement", "Melee", "Attack", "Area" },
	damageType = "Physical",
	baseDamage = 20,
	energyCost = 10,
	cooldown = 1.5,
	range = 30,
	castType = "Instant",
	effect = { kind = "FlickerStrike", behindOffset = 3, splashRadius = 6, splashDamageMore = -0.5 },
}
local ECHO: any = {
	id = "Echo",
	tags = { "Minion", "Duration" },
	damageType = "Shadow",
	baseDamage = 0,
	energyCost = 35,
	cooldown = 12,
	range = 0,
	castType = "Instant",
	effect = { kind = "Summon", count = 2, duration = 8, formationRadius = 4, damageMore = -0.5 },
}
local SUPPORTS: any = {
	Multi = {
		id = "Multi",
		requiredTags = { "Projectile", "Beam" },
		modifiers = {
			{ stat = "ProjectileCount", kind = "Flat", value = 2, source = "support:Multi" },
			{ stat = "Damage", kind = "More", value = -0.3, source = "support:Multi" },
		},
		costMultiplier = 1.5,
	},
	Heavy = {
		id = "Heavy",
		requiredTags = {},
		modifiers = { { stat = "Damage", kind = "More", value = 0.5, source = "support:Heavy" } },
		costMultiplier = 2,
	},
	Wide = {
		id = "Wide",
		requiredTags = { "Area", "Beam" },
		modifiers = { { stat = "AreaOfEffect", kind = "Increased", value = 0.5, source = "support:Wide" } },
		costMultiplier = 1,
	},
	Twice = {
		id = "Twice",
		requiredTags = { "Channelled" },
		modifiers = { { stat = "RepeatCount", kind = "Flat", value = 1, source = "support:Twice" } },
		costMultiplier = 1,
	},
	Fire = {
		id = "Fire",
		requiredTags = {},
		modifiers = { { stat = "ConvertToFire", kind = "Flat", value = 1, source = "support:Fire" } },
		costMultiplier = 1,
	},
}

local function instanceWith(techniqueId: string, supports: { string }?): TechniqueTypes.TechniqueInstance
	local instance = TechniqueTypes.newInstance(techniqueId, 4)
	local ids: { string } = supports or {}
	for index, id in ids do
		instance.supportSlots[index] = id
	end
	return instance
end

-- Modificadores de jogador variados: dano adicionado e aumentado, crítico e velocidade de ataque.
local function playerMods(): { any }
	return {
		{ stat = "Damage", kind = "Flat", value = 3, source = "item:a" },
		{ stat = "FireDamage", kind = "Flat", value = 4, source = "item:b" },
		{ stat = "Damage", kind = "Increased", value = 0.25, source = "level" },
		{ stat = "CritChance", kind = "Flat", value = 0.4, source = "item:c" },
		{ stat = "AttackSpeed", kind = "Increased", value = 0.5, source = "item:d" },
	}
end

-- O que o servidor faz ao lançar (TechniqueService.cast + estratégia do efeito): stack do
-- lançador + extras → resolve → dano com o DamageCalculator, sem defesas.
local function serverHit(
	def: any,
	instance: any,
	supportDefs: any,
	casterModifiers: { any },
	extra: { any },
	baseDamage: number?,
	rng: Random
): (number, boolean)
	local baseModifiers = table.clone(casterModifiers)
	for _, modifier in extra do
		table.insert(baseModifiers, modifier)
	end
	local resolved = SupportResolver.resolve(def, instance, supportDefs, baseModifiers)
	local result = DamageCalculator.compute({
		baseDamage = baseDamage or def.baseDamage,
		damageType = resolved.damageType,
		tags = def.tags,
		attackerStack = resolved.stack,
		mitigation = 0,
	}, rng)
	return result.amount, result.isCrit
end

return function(t: any)
	local expect = t.expect

	t.describe("fixtures with fixed numbers", function()
		t.test("a plain projectile shows its own numbers", function()
			local preview = TechniquePreview.compute(BOLT, instanceWith("Bolt"), SUPPORTS, nil)
			expect.near(preview.hitDamage, 10)
			expect.near(preview.critDamage, 10 * Constants.BASE_CRIT_MULTIPLIER)
			expect.near(preview.critChance, Constants.BASE_CRIT_CHANCE)
			expect.equal(preview.hitCount, 1)
			expect.near(preview.totalDamage, 10)
			expect.near(preview.energyCost, 10)
			expect.near(preview.cooldown, 1)
			expect.equal(preview.damageType, "Physical")
			expect.equal(preview.projectileCount, 1)
			expect.equal(preview.pierce, 0)
			expect.falsy(preview.spiral)
			expect.equal(preview.charge, nil)
		end)

		t.test("Multiplicar-like support adds hits, weakens each and raises the cost", function()
			local preview = TechniquePreview.compute(BOLT, instanceWith("Bolt", { "Multi" }), SUPPORTS, nil)
			expect.equal(preview.hitCount, 3)
			expect.near(preview.hitDamage, 7)
			expect.near(preview.totalDamage, 21)
			expect.near(preview.energyCost, 15)
			expect.deepEqual(preview.activeSupports, { "Multi" })
		end)

		t.test("an incompatible support is inactive and changes nothing", function()
			local plain = TechniquePreview.compute(BURST, instanceWith("Burst"), SUPPORTS, nil)
			local preview = TechniquePreview.compute(BURST, instanceWith("Burst", { "Twice" }), SUPPORTS, nil)
			expect.deepEqual(preview.inactiveSupports, { "Twice" })
			expect.near(preview.hitDamage, plain.hitDamage)
			expect.near(preview.energyCost, plain.energyCost)
		end)

		t.test("player modifiers count: added, increased, crit and attack speed", function()
			local preview = TechniquePreview.compute(BOLT, instanceWith("Bolt"), SUPPORTS, playerMods())
			-- (10 + 3) × 1.25; o dano de Fogo adicionado não vale para golpe Físico.
			expect.near(preview.hitDamage, 16.25)
			expect.near(preview.critChance, 0.45)
			expect.near(preview.cooldown, 1 / 1.5)
		end)

		t.test("typed added damage only applies once the hit is of that type", function()
			local fire = TechniquePreview.compute(BOLT, instanceWith("Bolt", { "Fire" }), SUPPORTS, playerMods())
			expect.equal(fire.damageType, "Fire")
			-- (10 + 3 + 4) × 1.25
			expect.near(fire.hitDamage, 21.25)
		end)

		t.test("a charged technique shows the damage at minimum and full charge", function()
			local preview = TechniquePreview.compute(BLAST, instanceWith("Blast"), SUPPORTS, nil)
			local charge = preview.charge :: TechniquePreview.ChargePreview
			expect.near(charge.minDamage, 10)
			expect.near(charge.maxDamage, 30)
			expect.near(charge.minTime, 0.25)
			expect.near(charge.fullTime, 1.5)
			expect.near(TechniquePreview.headlineDamage(preview), 30)
		end)

		t.test("a given charge multiplier is applied like the server does on release", function()
			local preview = TechniquePreview.compute(BLAST, instanceWith("Blast"), SUPPORTS, nil, 1.5)
			expect.near(preview.hitDamage, 30)
			-- As pontas da carga não dependem do multiplicador pedido.
			expect.near((preview.charge :: any).minDamage, 10)
			expect.near((preview.charge :: any).maxDamage, 30)
		end)

		t.test("beam supports multiply the hit count and widen it", function()
			local preview =
				TechniquePreview.compute(BLAST, instanceWith("Blast", { "Multi", "Twice", "Wide" }), SUPPORTS, nil)
			expect.equal(preview.beamCount, 3)
			expect.equal(preview.beamRepeats, 1)
			expect.equal(preview.hitCount, 6)
			expect.near(preview.width :: number, 4.5)
			expect.near(preview.widthEnd :: number, 4.5)
			expect.near((preview.charge :: any).maxDamage, 21)
			expect.near(TechniquePreview.headlineDamage(preview), 126)
		end)

		t.test("a widening beam shows both widths, and area scales both", function()
			local widening: any = table.clone(BLAST)
			widening.effect = table.clone(BLAST.effect)
			widening.effect.widthEndMultiplier = 2
			local plain = TechniquePreview.compute(widening, instanceWith("Blast"), SUPPORTS, nil)
			expect.near(plain.width :: number, 3)
			expect.near(plain.widthEnd :: number, 6)
			local wide = TechniquePreview.compute(widening, instanceWith("Blast", { "Wide" }), SUPPORTS, nil)
			expect.near(wide.width :: number, 4.5)
			expect.near(wide.widthEnd :: number, 9)
		end)

		t.test("the melee radius follows area of effect", function()
			local plain = TechniquePreview.compute(BURST, instanceWith("Burst"), SUPPORTS, nil)
			local wide = TechniquePreview.compute(BURST, instanceWith("Burst", { "Wide" }), SUPPORTS, nil)
			expect.near(plain.radius :: number, 7)
			expect.near(wide.radius :: number, 10.5)
		end)

		t.test("flicker strike shows the splash damage and radius", function()
			local preview = TechniquePreview.compute(STEP, instanceWith("Step", { "Wide" }), SUPPORTS, nil)
			local splash = preview.splash :: TechniquePreview.SplashPreview
			expect.near(preview.hitDamage, 20)
			expect.near(splash.damage, 10)
			expect.near(splash.radius, 9)
			expect.equal(preview.hitCount, 1)
		end)

		t.test("the echo shows clones, duration and clone damage, never a hit", function()
			local preview = TechniquePreview.compute(ECHO, instanceWith("Echo", { "Heavy" }), SUPPORTS, nil)
			local echo = preview.echo :: TechniquePreview.EchoPreview
			expect.equal(echo.count, 2)
			expect.near(echo.duration, 8)
			expect.near(echo.cloneDamage, 0.5)
			expect.deepEqual(echo.sharedSupports, { "Heavy" })
			expect.equal(preview.hitCount, 0)
			expect.near(preview.totalDamage, 0)
		end)

		t.test("computing does not touch the instance or the modifier list", function()
			local instance = instanceWith("Bolt", { "Multi" })
			local mods = playerMods()
			TechniquePreview.compute(BOLT, instance, SUPPORTS, mods, nil)
			TechniquePreview.compute(BLAST, instanceWith("Blast"), SUPPORTS, mods, 1.2)
			expect.deepEqual(instance.supportSlots, { "Multi", false, false, false } :: { any })
			expect.equal(#mods, 5)
		end)
	end)

	t.describe("supportEffect", function()
		t.test("before is without the support and after is with it", function()
			local effect = TechniquePreview.supportEffect(BOLT, instanceWith("Bolt"), "Multi", SUPPORTS, nil)
			local result = effect :: TechniquePreview.SupportEffect
			expect.truthy(result.compatible)
			expect.near(result.before.totalDamage, 10)
			expect.near(result.after.totalDamage, 21)
			expect.near(result.after.energyCost, 15)
		end)

		t.test("a support already equipped gives the same answer", function()
			local free = TechniquePreview.supportEffect(BOLT, instanceWith("Bolt"), "Multi", SUPPORTS, nil)
			local equipped =
				TechniquePreview.supportEffect(BOLT, instanceWith("Bolt", { "Multi" }), "Multi", SUPPORTS, nil)
			expect.near((equipped :: any).before.totalDamage, (free :: any).before.totalDamage)
			expect.near((equipped :: any).after.totalDamage, (free :: any).after.totalDamage)
		end)

		t.test("other equipped supports count on both sides", function()
			local effect =
				TechniquePreview.supportEffect(BOLT, instanceWith("Bolt", { "Heavy" }), "Multi", SUPPORTS, nil)
			expect.near((effect :: any).before.totalDamage, 15)
			expect.near((effect :: any).after.totalDamage, 31.5)
		end)

		t.test("an incompatible support is flagged and changes nothing", function()
			local effect = TechniquePreview.supportEffect(BURST, instanceWith("Burst"), "Twice", SUPPORTS, nil)
			expect.falsy((effect :: any).compatible)
			expect.near((effect :: any).before.hitDamage, (effect :: any).after.hitDamage)
		end)

		t.test("an unknown support gives nothing", function()
			expect.equal(TechniquePreview.supportEffect(BOLT, instanceWith("Bolt"), "Nope", SUPPORTS, nil), nil)
		end)
	end)

	t.describe("matches the server (real data)", function()
		local techniqueIds: { string } = {}
		for id in Techniques do
			table.insert(techniqueIds, id)
		end
		table.sort(techniqueIds)
		local supportIds: { string } = {}
		for id in Supports do
			table.insert(supportIds, id)
		end
		table.sort(supportIds)

		-- Sem suporte, um suporte, e todos os pares de suportes diferentes.
		local builds: { { string } } = { {} }
		for _, first in supportIds do
			table.insert(builds, { first })
			for _, second in supportIds do
				if first < second then
					table.insert(builds, { first, second })
				end
			end
		end

		local function describeBuild(techniqueId: string, build: { string }): string
			return `{techniqueId} + [{table.concat(build, ", ")}]`
		end

		-- ESPEC PRINCIPAL: para toda técnica × suporte, o dano da prévia é o do servidor.
		t.test("hit damage equals the server's for every technique x support build", function()
			for _, modifiers in { {}, playerMods() } do
				for _, techniqueId in techniqueIds do
					local def = Techniques[techniqueId]
					for _, build in builds do
						local instance = instanceWith(techniqueId, build)
						local preview = TechniquePreview.compute(def, instance, Supports, modifiers)
						local rng = Random.new(7)
						local amount, isCrit = serverHit(def, instance, Supports, modifiers, {}, nil, rng)
						local shown = if isCrit then preview.critDamage else preview.hitDamage
						local label = describeBuild(techniqueId, build)
						if math.abs(shown - amount) > 1e-6 then
							error(`{label}: prévia {shown}, servidor {amount}`)
						end
					end
				end
			end
		end)

		t.test("cost and cooldown equal the server's for every build", function()
			for _, techniqueId in techniqueIds do
				local def = Techniques[techniqueId]
				for _, build in builds do
					local instance = instanceWith(techniqueId, build)
					local preview = TechniquePreview.compute(def, instance, Supports, playerMods())
					local resolved = SupportResolver.resolve(def, instance, Supports, playerMods())
					local label = describeBuild(techniqueId, build)
					expect.equal(preview.energyCost, TechniqueRules.energyCost(def, resolved.costMultiplier))
					if preview.cooldown ~= TechniqueRules.effectiveCooldown(def, resolved.stack, resolved.tags) then
						error(`{label}: recarga diferente`)
					end
				end
			end
		end)

		t.test("a charged hit equals the server's at every charge multiplier", function()
			local def = Techniques.CelestialCannon
			for _, build in builds do
				for _, multiplier in { 0.5, 0.9, 1, 1.5 } do
					local instance = instanceWith("CelestialCannon", build)
					local preview = TechniquePreview.compute(def, instance, Supports, playerMods(), multiplier)
					local amount, isCrit = serverHit(
						def,
						instance,
						Supports,
						playerMods(),
						{ TechniqueModifiers.charge(multiplier) },
						nil,
						Random.new(3)
					)
					local shown = if isCrit then preview.critDamage else preview.hitDamage
					if math.abs(shown - amount) > 1e-6 then
						error(
							`{describeBuild("CelestialCannon", build)} x{multiplier}: prévia {shown}, servidor {amount}`
						)
					end
				end
			end
		end)

		t.test("the charge range is the damage at minimum and full charge", function()
			local def = Techniques.CelestialCannon
			local params = def.charge :: TechniqueTypes.ChargeParams
			for _, build in builds do
				local instance = instanceWith("CelestialCannon", build)
				local resolved = SupportResolver.resolve(def, instance, Supports)
				local charge = TechniquePreview.compute(def, instance, Supports, nil).charge
				if resolved.castType == "Charge" then
					local low = TechniquePreview.compute(def, instance, Supports, nil, params.minMultiplier)
					local high = TechniquePreview.compute(def, instance, Supports, nil, params.maxMultiplier)
					expect.truthy(charge)
					expect.near((charge :: any).minDamage, low.hitDamage, 1e-6)
					expect.near((charge :: any).maxDamage, high.hitDamage, 1e-6)
				else
					expect.equal(charge, nil)
				end
			end
		end)

		t.test("the flicker splash equals the server's splash hit", function()
			local def = Techniques.FlashStep
			local effect = def.effect
			for _, build in builds do
				local instance = instanceWith("FlashStep", build)
				local preview = TechniquePreview.compute(def, instance, Supports, playerMods())
				local amount, isCrit = serverHit(
					def,
					instance,
					Supports,
					playerMods(),
					{ TechniqueModifiers.flickerSplash(effect.splashDamageMore or 0) },
					nil,
					Random.new(5)
				)
				local splash = preview.splash :: TechniquePreview.SplashPreview
				local resolved = SupportResolver.resolve(def, instance, Supports, playerMods())
				local crit = resolved.stack:evaluate({ "CritMultiplier" }, def.tags, Constants.BASE_CRIT_MULTIPLIER)
				local shown = if isCrit then splash.damage * math.max(1, crit) else splash.damage
				if math.abs(shown - amount) > 1e-6 then
					error(`{describeBuild("FlashStep", build)}: explosão {shown}, servidor {amount}`)
				end
			end
		end)

		t.test("hit counts equal the server's loops", function()
			for _, techniqueId in techniqueIds do
				local def = Techniques[techniqueId]
				for _, build in builds do
					local instance = instanceWith(techniqueId, build)
					local preview = TechniquePreview.compute(def, instance, Supports, nil)
					local resolved = SupportResolver.resolve(def, instance, Supports)
					local expected = 0
					if def.effect.kind == "Projectile" then
						expected = #EffectGeometry.projectilePlan(def, resolved.stack, Vector3.zAxis).directions
					elseif def.effect.kind == "Beam" then
						local shape = EffectGeometry.beamShape(def, resolved.stack)
						expected = #BeamRules.directions(Vector3.zAxis, shape.count, def.effect.spread or 0)
							* (shape.repeats + 1)
					elseif def.effect.kind == "MeleeArea" or def.effect.kind == "FlickerStrike" then
						expected = 1
					end
					if preview.hitCount ~= expected then
						error(`{describeBuild(techniqueId, build)}: {preview.hitCount} acertos, servidor {expected}`)
					end
				end
			end
		end)

		t.test("the echo never shows a hit, whatever the supports", function()
			for _, build in builds do
				local preview =
					TechniquePreview.compute(Techniques.PhantomEcho, instanceWith("PhantomEcho", build), Supports, nil)
				expect.equal(preview.hitCount, 0)
				expect.truthy(preview.echo)
			end
		end)
	end)
end
