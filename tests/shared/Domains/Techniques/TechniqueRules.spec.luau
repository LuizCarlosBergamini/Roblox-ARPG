--!strict
-- Regras de uso de técnica: slot, recarga, energia, ocupado e valores de efeito via stack.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Techniques = ReplicatedStorage.Shared.Domains.Techniques
local TechniqueRules = require(Techniques.TechniqueRules)
local TechniqueTypes = require(Techniques.TechniqueTypes)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)

-- Defs fixas do teste: independem do balanceamento em Data/.
local DEFS: any = {
	Bolt = { id = "Bolt", energyCost = 10, cooldown = 1, tags = { "Projectile" } },
}

local function loadout(): TechniqueTypes.Loadout
	return { [1] = TechniqueTypes.newInstance("Bolt", 2) }
end

return function(t: any)
	local expect = t.expect

	t.describe("canUse", function()
		-- Caminho feliz.
		t.test("a ready technique with enough energy is Ok", function()
			local result, def = TechniqueRules.canUse(loadout(), TechniqueRules.newCooldowns(), 1, 50, 0, false, DEFS)
			expect.equal(result, "Ok")
			expect.equal(def and def.id, "Bolt")
		end)

		-- Slot vazio e técnica desconhecida.
		t.test("an empty slot or unknown technique is rejected", function()
			expect.equal(TechniqueRules.canUse(loadout(), {}, 2, 50, 0, false, DEFS), "EmptySlot")
			local unknown = { [1] = TechniqueTypes.newInstance("Nope", 2) }
			expect.equal(TechniqueRules.canUse(unknown, {}, 1, 50, 0, false, DEFS), "UnknownTechnique")
		end)

		-- Rolando bloqueia.
		t.test("busy (rolling) blocks", function()
			expect.equal(TechniqueRules.canUse(loadout(), {}, 1, 50, 0, true, DEFS), "Busy")
		end)

		-- Recarga bloqueia; exatamente no fim, libera.
		t.test("cooldown blocks until exactly its end", function()
			local cooldowns = TechniqueRules.newCooldowns()
			TechniqueRules.commitUse(cooldowns, 1, 10, 1)
			expect.equal(TechniqueRules.canUse(loadout(), cooldowns, 1, 50, 10.99, false, DEFS), "Cooldown")
			expect.equal(TechniqueRules.canUse(loadout(), cooldowns, 1, 50, 11, false, DEFS), "Ok")
		end)

		-- Energia: faltando bloqueia; exatamente o custo basta.
		t.test("energy below cost blocks, exactly the cost is enough", function()
			expect.equal(TechniqueRules.canUse(loadout(), {}, 1, 9.99, 0, false, DEFS), "Energy")
			expect.equal(TechniqueRules.canUse(loadout(), {}, 1, 10, 0, false, DEFS), "Ok")
		end)
	end)

	t.describe("cooldowns", function()
		-- Recarga é por slot.
		t.test("cooldowns are per slot", function()
			local cooldowns = TechniqueRules.newCooldowns()
			TechniqueRules.commitUse(cooldowns, 1, 0, 2)
			expect.equal(TechniqueRules.cooldownRemaining(cooldowns, 1, 0.5), 1.5)
			expect.equal(TechniqueRules.cooldownRemaining(cooldowns, 2, 0.5), 0)
		end)

		-- Restante nunca fica negativo; recarga negativa vira zero.
		t.test("remaining never goes negative and negative cooldown is zero", function()
			local cooldowns = TechniqueRules.newCooldowns()
			TechniqueRules.commitUse(cooldowns, 1, 5, -3)
			expect.equal(TechniqueRules.cooldownRemaining(cooldowns, 1, 5), 0)
			TechniqueRules.commitUse(cooldowns, 2, 5, 1)
			expect.equal(TechniqueRules.cooldownRemaining(cooldowns, 2, 100), 0)
		end)
	end)

	t.describe("effectStat", function()
		-- Stack vazio devolve a base.
		t.test("an empty stack returns the base", function()
			expect.equal(TechniqueRules.effectStat(ModifierStack.new(), { "Projectile" }, "ProjectileCount", 1), 1)
		end)

		-- Modifiers mudam o efeito (é assim que suportes vão agir).
		t.test("Flat and More modifiers change the effect value", function()
			local stack = ModifierStack.new({
				{ stat = "ProjectileCount", kind = "Flat", value = 2, source = "test" },
				{ stat = "AreaOfEffect", kind = "More", value = 0.5, source = "test" },
			})
			expect.equal(TechniqueRules.effectStat(stack, { "Projectile" }, "ProjectileCount", 1), 3)
			expect.equal(TechniqueRules.effectStat(stack, { "Area" }, "AreaOfEffect", 4), 6)
		end)
	end)
end
