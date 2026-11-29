--!strict
-- SupportResolver: compatibilidade, custo, stack por lançamento, conversão e overrides.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Techniques = ReplicatedStorage.Shared.Domains.Techniques
local SupportResolver = require(Techniques.SupportResolver)
local TechniqueTypes = require(Techniques.TechniqueTypes)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)

-- Defs fixas do teste: independem do balanceamento em Data/.
local BOLT: any = {
	id = "Bolt",
	tags = { "Projectile" },
	damageType = "Physical",
	baseDamage = 10,
	energyCost = 10,
	cooldown = 1,
	castType = "Instant",
}
local SUPPORTS: any = {
	More = {
		id = "More",
		requiredTags = { "Projectile" },
		modifiers = { { stat = "ProjectileCount", kind = "Flat", value = 2, source = "support:More" } },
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
		requiredTags = { "Area" },
		modifiers = { { stat = "AreaOfEffect", kind = "Increased", value = 0.5, source = "support:Wide" } },
		costMultiplier = 3,
	},
	Fire = {
		id = "Fire",
		requiredTags = {},
		modifiers = { { stat = "ConvertToFire", kind = "Flat", value = 1, source = "support:Fire" } },
		costMultiplier = 1,
	},
	HalfIce = {
		id = "HalfIce",
		requiredTags = {},
		modifiers = { { stat = "ConvertToIce", kind = "Flat", value = 0.5, source = "support:HalfIce" } },
		costMultiplier = 1,
	},
	Sustain = {
		id = "Sustain",
		requiredTags = {},
		modifiers = {},
		costMultiplier = 1,
		overrides = { castType = "Channel", echoMode = "ReplayLast" },
	},
	NoMinion = {
		id = "NoMinion",
		requiredTags = {},
		excludedTags = { "Projectile" },
		modifiers = {},
		costMultiplier = 1,
	},
}

local function withSupports(ids: { string | false }): TechniqueTypes.TechniqueInstance
	local instance = TechniqueTypes.newInstance("Bolt", #ids)
	instance.supportSlots = ids
	return instance
end

return function(t: any)
	local expect = t.expect

	-- Sem suportes: a técnica sai igual à def, custo ×1.
	t.test("no supports resolves to the base technique", function()
		local resolved = SupportResolver.resolve(BOLT, withSupports({ false, false }), SUPPORTS)
		expect.equal(resolved.damageType, "Physical")
		expect.equal(resolved.castType, "Instant")
		expect.equal(resolved.echoMode, "Mirror")
		expect.equal(resolved.costMultiplier, 1)
		expect.equal(#resolved.activeSupports, 0)
		expect.equal(resolved.stack:evaluate({ "ProjectileCount" }, BOLT.tags, 1), 1)
	end)

	-- Incompatível ou desconhecido não faz nada e é reportado.
	t.test("incompatible and unknown supports are ignored and reported", function()
		local resolved = SupportResolver.resolve(BOLT, withSupports({ "Wide", "Ghost" }), SUPPORTS)
		expect.equal(#resolved.activeSupports, 0)
		expect.deepEqual(resolved.inactiveSupports, { "Wide", "Ghost" })
		expect.equal(resolved.costMultiplier, 1)
		expect.equal(resolved.stack:evaluate({ "AreaOfEffect" }, BOLT.tags, 4), 4)
	end)

	-- Tag excluída impede a compatibilidade.
	t.test("an excluded tag makes a support incompatible", function()
		expect.falsy(SupportResolver.isCompatible(SUPPORTS.NoMinion, BOLT))
		expect.truthy(SupportResolver.isCompatible(SUPPORTS.Heavy, BOLT))
	end)

	-- Multiplicadores de custo se multiplicam (1.5 × 2 = 3).
	t.test("cost multipliers multiply", function()
		local instance = withSupports({ "More", "Heavy" })
		expect.equal(SupportResolver.resolve(BOLT, instance, SUPPORTS).costMultiplier, 3)
		expect.equal(SupportResolver.costMultiplier(instance, BOLT, SUPPORTS), 3)
	end)

	-- Modifiers dos suportes entram no stack: +2 projéteis, +50% More de dano.
	t.test("support modifiers reach the per-cast stack", function()
		local resolved = SupportResolver.resolve(BOLT, withSupports({ "More", "Heavy" }), SUPPORTS)
		expect.equal(resolved.stack:evaluate({ "ProjectileCount" }, BOLT.tags, 1), 3)
		expect.equal(resolved.stack:evaluate({ "Damage" }, BOLT.tags, 10), 15)
		expect.deepEqual(resolved.activeSupports, { "More", "Heavy" })
		expect.equal(#resolved.supportModifiers, 2)
	end)

	-- O stack do lançador (base) nunca é alterado; os modifiers base entram na lista única.
	t.test("base modifiers are merged without mutating the caster stack", function()
		local casterStack = ModifierStack.new({
			{ stat = "Damage", kind = "Increased", value = 1, source = "item:x" } :: any,
		})
		local resolved = SupportResolver.resolve(BOLT, withSupports({ "Heavy" }), SUPPORTS, casterStack.modifiers)
		expect.equal(#casterStack.modifiers, 1)
		expect.equal(resolved.stack:evaluate({ "Damage" }, BOLT.tags, 10), 30) -- 10 × 2 × 1.5
	end)

	-- Repetir o mesmo suporte em dois slots só conta uma vez.
	t.test("a duplicated support counts once", function()
		local resolved = SupportResolver.resolve(BOLT, withSupports({ "Heavy", "Heavy" }), SUPPORTS)
		expect.equal(resolved.costMultiplier, 2)
		expect.equal(#resolved.activeSupports, 1)
	end)

	-- Conversão de 100% troca o tipo de dano; abaixo de 100% mantém o base.
	t.test("full conversion changes the damage type, partial keeps the base", function()
		expect.equal(SupportResolver.resolve(BOLT, withSupports({ "Fire" }), SUPPORTS).damageType, "Fire")
		expect.equal(SupportResolver.resolve(BOLT, withSupports({ "HalfIce" }), SUPPORTS).damageType, "Physical")
	end)

	-- Overrides de comportamento (hook do escopo futuro) são aplicados.
	t.test("behavior overrides replace castType and echoMode", function()
		local resolved = SupportResolver.resolve(BOLT, withSupports({ "Sustain" }), SUPPORTS)
		expect.equal(resolved.castType, "Channel")
		expect.equal(resolved.echoMode, "ReplayLast")
	end)

	-- Custo negativo nos dados nunca gera custo negativo.
	t.test("a negative cost multiplier clamps to zero", function()
		local supports: any = {
			Bad = { id = "Bad", requiredTags = {}, modifiers = {}, costMultiplier = -2 },
		}
		expect.equal(SupportResolver.costMultiplier(withSupports({ "Bad" }), BOLT, supports), 0)
	end)
end
