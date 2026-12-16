--!strict
-- Efeitos elementais: só a instância mais forte vale, Burn entrega exatamente o total, a resistência
-- enfraquece Chill/Shock e não Burn. Dados fixos do teste (independem do balanceamento).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local AilmentRules = require(ReplicatedStorage.Shared.Domains.Combat.AilmentRules)
local Ailments = require(ReplicatedStorage.Shared.Domains.Combat.Data.Ailments)

local CONFIG: any = {
	KINDS = { "Burn", "Chill", "Shock" },
	BURN_TICK_INTERVAL = 0.5,
	defs = {
		Burn = { id = "Burn", damageType = "Fire", duration = 3, magnitude = 0.3, resistable = false },
		Chill = { id = "Chill", damageType = "Ice", duration = 2, magnitude = 0.2, resistable = true },
		Shock = { id = "Shock", damageType = "Lightning", duration = 3, magnitude = 0.15, resistable = true },
	},
}

return function(t: any)
	local expect = t.expect

	t.describe("data", function()
		t.test("each element has exactly one effect and every effect has a name", function()
			local seen: { [string]: boolean } = {}
			for _, kind in Ailments.KINDS do
				local def = Ailments.defs[kind]
				expect.equal(def.id, kind)
				expect.truthy(table.find(Constants.DAMAGE_TYPES, def.damageType))
				expect.falsy(seen[def.damageType])
				seen[def.damageType] = true
				expect.truthy(def.duration > 0)
				expect.truthy(def.magnitude > 0)
				expect.truthy(ptBR[def.displayNameKey])
				expect.truthy(ptBR[`tooltip.ailment.{kind}`])
			end
			expect.truthy(Ailments.BURN_TICK_INTERVAL > 0)
		end)

		t.test("Fire, Ice and Lightning cause an effect; Physical and Shadow do not", function()
			expect.equal(AilmentRules.kindFor("Fire"), "Burn")
			expect.equal(AilmentRules.kindFor("Ice"), "Chill")
			expect.equal(AilmentRules.kindFor("Lightning"), "Shock")
			expect.equal(AilmentRules.kindFor("Physical"), nil)
			expect.equal(AilmentRules.kindFor("Shadow"), nil)
		end)

		-- Burn não é enfraquecido pela resistência (ela já descontou o dano do golpe).
		t.test("Burn is the only effect not weakened by resistance", function()
			expect.falsy(Ailments.defs.Burn.resistable)
			expect.truthy(Ailments.defs.Chill.resistable)
			expect.truthy(Ailments.defs.Shock.resistable)
		end)
	end)

	t.describe("magnitudeFromHit", function()
		-- 30% do golpe em 3 s = 10% do golpe por segundo.
		t.test("Burn is 30% of the hit spread over its duration", function()
			expect.near(AilmentRules.magnitudeFromHit("Burn", 100, 0, CONFIG), 10)
		end)

		t.test("Burn ignores resistance", function()
			expect.near(AilmentRules.magnitudeFromHit("Burn", 100, 0.75, CONFIG), 10)
		end)

		t.test("Chill and Shock are fixed fractions, weakened by resistance", function()
			expect.near(AilmentRules.magnitudeFromHit("Chill", 5, 0, CONFIG), 0.2)
			expect.near(AilmentRules.magnitudeFromHit("Shock", 5, 0, CONFIG), 0.15)
			expect.near(AilmentRules.magnitudeFromHit("Chill", 5, 0.5, CONFIG), 0.1)
			expect.near(AilmentRules.magnitudeFromHit("Shock", 5, 0.75, CONFIG), 0.0375)
		end)

		-- Resistência negativa não amplifica (o piso é 0); total (1) anula.
		t.test("resistance is clamped between zero and one", function()
			expect.near(AilmentRules.magnitudeFromHit("Chill", 5, -0.5, CONFIG), 0.2)
			expect.near(AilmentRules.magnitudeFromHit("Chill", 5, 1, CONFIG), 0)
		end)

		t.test("a hit with no damage or an unknown kind causes nothing", function()
			expect.equal(AilmentRules.magnitudeFromHit("Burn", 0, 0, CONFIG), 0)
			expect.equal(AilmentRules.magnitudeFromHit("Burn", -5, 0, CONFIG), 0)
			expect.equal(AilmentRules.magnitudeFromHit("Nope", 100, 0, CONFIG), 0)
		end)
	end)

	t.describe("apply: only the strongest instance counts", function()
		t.test("an inactive effect is applied", function()
			local state = AilmentRules.newState()
			expect.truthy(AilmentRules.apply(state, "Chill", 0.2, 10, 1, CONFIG))
			expect.truthy(AilmentRules.isActive(state, "Chill", 10.5))
			expect.near(AilmentRules.magnitude(state, "Chill", 10.5), 0.2)
		end)

		t.test("a weaker hit does not replace a stronger active effect", function()
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Shock", 0.15, 10, 1, CONFIG)
			expect.falsy(AilmentRules.apply(state, "Shock", 0.1, 11, 2, CONFIG))
			expect.near(AilmentRules.magnitude(state, "Shock", 11.5), 0.15)
			-- A duração também não foi renovada: acaba em 13.
			expect.falsy(AilmentRules.isActive(state, "Shock", 13))
		end)

		t.test("an equal hit renews the duration", function()
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Shock", 0.15, 10, 1, CONFIG)
			expect.truthy(AilmentRules.apply(state, "Shock", 0.15, 12, 1, CONFIG))
			expect.truthy(AilmentRules.isActive(state, "Shock", 14.9))
			expect.falsy(AilmentRules.isActive(state, "Shock", 15))
		end)

		t.test("a stronger hit replaces the active one", function()
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Chill", 0.1, 10, 1, CONFIG)
			expect.truthy(AilmentRules.apply(state, "Chill", 0.2, 10.5, 2, CONFIG))
			expect.near(AilmentRules.magnitude(state, "Chill", 11), 0.2)
			expect.equal((state.Chill :: any).sourceId, 2)
		end)

		-- Depois de acabar, qualquer força entra de novo (o "mais forte" só vale enquanto ativo).
		t.test("a weaker hit applies once the stronger one has expired", function()
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Chill", 0.2, 10, 1, CONFIG)
			expect.truthy(AilmentRules.apply(state, "Chill", 0.05, 12, 1, CONFIG))
			expect.near(AilmentRules.magnitude(state, "Chill", 12.5), 0.05)
		end)

		t.test("zero, negative and unknown kinds are ignored", function()
			local state = AilmentRules.newState()
			expect.falsy(AilmentRules.apply(state, "Chill", 0, 10, 1, CONFIG))
			expect.falsy(AilmentRules.apply(state, "Chill", -1, 10, 1, CONFIG))
			expect.falsy(AilmentRules.apply(state, "Nope", 1, 10, 1, CONFIG))
			expect.falsy(AilmentRules.any(state))
		end)

		t.test("different effects are independent", function()
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Chill", 0.2, 10, 1, CONFIG)
			AilmentRules.apply(state, "Shock", 0.15, 10, 1, CONFIG)
			AilmentRules.apply(state, "Burn", 5, 10, 1, CONFIG)
			expect.truthy(AilmentRules.isActive(state, "Chill", 10.1))
			expect.truthy(AilmentRules.isActive(state, "Shock", 10.1))
			expect.truthy(AilmentRules.isActive(state, "Burn", 10.1))
		end)
	end)

	t.describe("effects on stats", function()
		t.test("Shock is the extra damage while active, zero after", function()
			local state = AilmentRules.newState()
			expect.equal(AilmentRules.shockMore(state, 10), 0)
			AilmentRules.apply(state, "Shock", 0.15, 10, 1, CONFIG)
			expect.near(AilmentRules.shockMore(state, 12.9), 0.15)
			expect.equal(AilmentRules.shockMore(state, 13), 0)
		end)

		t.test("Chill slows movement while active, none after", function()
			local state = AilmentRules.newState()
			expect.equal(AilmentRules.chillMultiplier(state, 10), 1)
			AilmentRules.apply(state, "Chill", 0.2, 10, 1, CONFIG)
			expect.near(AilmentRules.chillMultiplier(state, 11), 0.8)
			expect.equal(AilmentRules.chillMultiplier(state, 12), 1)
		end)

		t.test("a slow is never negative", function()
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Chill", 3, 10, 1, CONFIG)
			expect.equal(AilmentRules.chillMultiplier(state, 11), 0)
		end)
	end)

	t.describe("step", function()
		-- A queimadura entrega exatamente o total (30% do golpe), qualquer que seja o passo.
		local function burnTotal(steps: { number }): number
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Burn", AilmentRules.magnitudeFromHit("Burn", 200, 0, CONFIG), 100, 7, CONFIG)
			local total = 0
			for _, now in steps do
				total += AilmentRules.step(state, now, CONFIG).burn
			end
			expect.falsy(AilmentRules.any(state))
			return total
		end

		t.test("burn delivers 30% of the hit in total with even steps", function()
			local steps: { number } = {}
			for index = 1, 40 do
				table.insert(steps, 100 + index * 0.1)
			end
			expect.near(burnTotal(steps), 60, 1e-9)
		end)

		t.test("burn delivers the same total with uneven and late steps", function()
			expect.near(burnTotal({ 100.016, 100.3, 100.51, 101.9, 102.4, 107 }), 60, 1e-9)
			expect.near(burnTotal({ 500 }), 60, 1e-9)
		end)

		-- Sai a cada 0.5 s (não todo quadro).
		t.test("burn is delivered at the tick interval, not every frame", function()
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Burn", 10, 100, 7, CONFIG)
			expect.equal(AilmentRules.step(state, 100.1, CONFIG).burn, 0)
			expect.equal(AilmentRules.step(state, 100.4, CONFIG).burn, 0)
			expect.near(AilmentRules.step(state, 100.5, CONFIG).burn, 5)
			expect.equal(AilmentRules.step(state, 100.6, CONFIG).burn, 0)
		end)

		t.test("the step reports the source and the end of the burn", function()
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Burn", 10, 100, 42, CONFIG)
			local final = AilmentRules.step(state, 104, CONFIG)
			expect.equal(final.burnSourceId, 42)
			expect.deepEqual(final.ended, { "Burn" })
			expect.equal(AilmentRules.step(state, 105, CONFIG).burn, 0)
		end)

		t.test("Chill and Shock end exactly at their duration", function()
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Chill", 0.2, 10, 1, CONFIG)
			AilmentRules.apply(state, "Shock", 0.15, 10, 1, CONFIG)
			expect.equal(#AilmentRules.step(state, 11.9, CONFIG).ended, 0)
			expect.deepEqual(AilmentRules.step(state, 12, CONFIG).ended, { "Chill" })
			expect.deepEqual(AilmentRules.step(state, 13, CONFIG).ended, { "Shock" })
			expect.falsy(AilmentRules.any(state))
		end)

		-- Substituir a queimadura por uma mais forte: o que a antiga devia sai antes (o serviço chama
		-- step antes de apply); o total das duas fecha sem sobrar nem faltar.
		t.test("flushing before replacing a burn loses nothing", function()
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Burn", 10, 100, 1, CONFIG)
			local total = AilmentRules.step(state, 100.5, CONFIG).burn
			total += AilmentRules.step(state, 100.8, CONFIG).burn -- ainda não é hora
			AilmentRules.apply(state, "Burn", 20, 100.8, 2, CONFIG)
			for index = 1, 10 do
				total += AilmentRules.step(state, 100.8 + index * 0.5, CONFIG).burn
			end
			expect.near(total, 5 + 20 * 3, 1e-9)
		end)

		t.test("clear removes everything and lists what was active", function()
			local state = AilmentRules.newState()
			AilmentRules.apply(state, "Shock", 0.15, 10, 1, CONFIG)
			AilmentRules.apply(state, "Burn", 5, 10, 1, CONFIG)
			expect.deepEqual(AilmentRules.clear(state), { "Burn", "Shock" })
			expect.falsy(AilmentRules.any(state))
		end)
	end)
end
