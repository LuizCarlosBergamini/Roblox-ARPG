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
	Slash = { id = "Slash", energyCost = 5, cooldown = 2, tags = { "Melee", "Attack" } },
}
local SUPPORTS: any = {
	Pricey = { id = "Pricey", requiredTags = {}, modifiers = {}, costMultiplier = 2 },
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

		-- Zona segura (hub) recusa uma técnica pronta, e vence os outros motivos.
		t.test("a safe zone rejects every use before any other reason", function()
			local function use(slot: number, energy: number, busy: boolean, safeZone: boolean?): string
				return (TechniqueRules.canUse(loadout(), {}, slot, energy, 0, busy, DEFS, nil, nil, safeZone))
			end
			expect.equal(use(1, 50, false, true), "SafeZone")
			expect.equal(use(1, 0, true, true), "SafeZone")
			expect.equal(use(2, 50, false, true), "SafeZone")
			expect.equal(use(1, 50, false, false), "Ok")
			expect.equal(use(1, 50, false, nil), "Ok")
		end)

		-- Recarga bloqueia; exatamente no fim, libera.
		t.test("cooldown blocks until exactly its end", function()
			local cooldowns = TechniqueRules.newCooldowns()
			TechniqueRules.commitUse(cooldowns, 1, 10, 1)
			expect.equal(TechniqueRules.canUse(loadout(), cooldowns, 1, 50, 10.99, false, DEFS), "Cooldown")
			expect.equal(TechniqueRules.canUse(loadout(), cooldowns, 1, 50, 11, false, DEFS), "Ok")
		end)

		-- Servidor: o pedido pode chegar até `grace` antes do fim da recarga (jitter da rede). Borda
		-- incluída; antes disso, recarga. Folga negativa conta como zero.
		t.test("the server grace accepts a use that arrives a little early", function()
			local cooldowns = TechniqueRules.newCooldowns()
			TechniqueRules.commitUse(cooldowns, 1, 10, 1)
			expect.equal(TechniqueRules.canUse(loadout(), cooldowns, 1, 50, 10.875, false, DEFS, nil, 0.125), "Ok")
			expect.equal(TechniqueRules.canUse(loadout(), cooldowns, 1, 50, 10.87, false, DEFS, nil, 0.125), "Cooldown")
			expect.equal(TechniqueRules.canUse(loadout(), cooldowns, 1, 50, 10.99, false, DEFS, nil, -1), "Cooldown")
		end)

		-- Energia: faltando bloqueia; exatamente o custo basta.
		t.test("energy below cost blocks, exactly the cost is enough", function()
			expect.equal(TechniqueRules.canUse(loadout(), {}, 1, 9.99, 0, false, DEFS), "Energy")
			expect.equal(TechniqueRules.canUse(loadout(), {}, 1, 10, 0, false, DEFS), "Ok")
		end)
	end)

	t.describe("energy cost", function()
		-- O custo vem da def; custo negativo vira zero.
		t.test("energyCost reads the def and never goes negative", function()
			expect.equal(TechniqueRules.energyCost(DEFS.Bolt), 10)
			expect.equal(TechniqueRules.energyCost({ energyCost = -5 } :: any), 0)
		end)

		-- Desabilitado abaixo do custo; exatamente o custo habilita; custo 0 sempre habilita.
		t.test("canAfford is false below the cost, true at exactly the cost", function()
			expect.equal(TechniqueRules.canAfford(DEFS.Bolt, 9.99), false)
			expect.equal(TechniqueRules.canAfford(DEFS.Bolt, 10), true)
			expect.equal(TechniqueRules.canAfford(DEFS.Bolt, 0), false)
			expect.equal(TechniqueRules.canAfford({ energyCost = 0 } :: any, 0), true)
		end)

		-- O botão e canUse concordam: sem energia para o botão = "Energy" para canUse.
		t.test("canAfford agrees with canUse's Energy reason", function()
			for _, energy in { 0, 9.99, 10, 50 } do
				local result = TechniqueRules.canUse(loadout(), {}, 1, energy, 0, false, DEFS)
				expect.equal(result == "Energy", not TechniqueRules.canAfford(DEFS.Bolt, energy))
			end
		end)

		-- Texto do custo: inteiro arredondado, nunca negativo.
		t.test("formatCost rounds to an integer and clamps at zero", function()
			expect.equal(TechniqueRules.formatCost(8), "8")
			expect.equal(TechniqueRules.formatCost(7.5), "8")
			expect.equal(TechniqueRules.formatCost(7.49), "7")
			expect.equal(TechniqueRules.formatCost(0), "0")
			expect.equal(TechniqueRules.formatCost(-3), "0")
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

		-- Uso aceito cedo pela folga: a recarga seguinte conta do fim da anterior (11), não da
		-- chegada (10.875), então a folga não deixa usar mais vezes. Depois da recarga, conta do uso.
		t.test("a use accepted early does not shorten the next cooldown", function()
			local cooldowns = TechniqueRules.newCooldowns()
			TechniqueRules.commitUse(cooldowns, 1, 10, 1)
			TechniqueRules.commitUse(cooldowns, 1, 10.875, 1)
			expect.equal(cooldowns[1], 12)
			TechniqueRules.commitUse(cooldowns, 1, 20, 1)
			expect.equal(cooldowns[1], 21)
		end)
	end)

	t.describe("cooldownFraction", function()
		-- Começa cheia e vai a zero proporcionalmente.
		t.test("goes from full to empty over the duration", function()
			expect.equal(TechniqueRules.cooldownFraction(4, 4), 1)
			expect.equal(TechniqueRules.cooldownFraction(1, 4), 0.25)
			expect.equal(TechniqueRules.cooldownFraction(0, 4), 0)
		end)

		-- Bug: a HUD dividia pela recarga base; com velocidade de ataque (recarga efetiva 2 s de
		-- uma base 4 s) a barra começava pela metade. Com a duração efetiva começa cheia.
		t.test("uses the effective duration so attack speed still starts full", function()
			local effective = 2
			expect.equal(TechniqueRules.cooldownFraction(effective, effective), 1)
		end)

		-- Bordas: duração zero/negativa, restante negativo ou maior que a duração.
		t.test("zero or negative inputs give zero and overflow clamps to one", function()
			expect.equal(TechniqueRules.cooldownFraction(3, 0), 0)
			expect.equal(TechniqueRules.cooldownFraction(3, -1), 0)
			expect.equal(TechniqueRules.cooldownFraction(-1, 4), 0)
			expect.equal(TechniqueRules.cooldownFraction(9, 4), 1)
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
				{ stat = "ProjectileCount", kind = "Flat", value = 2, source = "test" } :: any,
				{ stat = "AreaOfEffect", kind = "More", value = 0.5, source = "test" },
			})
			expect.equal(TechniqueRules.effectStat(stack, { "Projectile" }, "ProjectileCount", 1), 3)
			expect.equal(TechniqueRules.effectStat(stack, { "Area" }, "AreaOfEffect", 4), 6)
		end)

		-- Bug: o anel do Passo Cintilante ficava no raio base com Área Ampliada. O servidor manda este
		-- raio ao cliente.
		t.test("areaRadius grows with area modifiers and never goes below zero", function()
			local wider = ModifierStack.new({
				{ stat = "AreaOfEffect", kind = "Increased", value = 0.5, source = "test" } :: any,
			})
			expect.equal(TechniqueRules.areaRadius(ModifierStack.new(), { "Area" }, 6), 6)
			expect.equal(TechniqueRules.areaRadius(wider, { "Area" }, 6), 9)
			expect.equal(TechniqueRules.areaRadius(wider, { "Area" }, 0), 0)
			local gone = ModifierStack.new({
				{ stat = "AreaOfEffect", kind = "More", value = -2, source = "test" } :: any,
			})
			expect.equal(TechniqueRules.areaRadius(gone, { "Area" }, 6), 0)
		end)
	end)
	t.describe("supports and attack speed", function()
		-- costMultiplier multiplica o custo; nil = ×1; negativo vira 0.
		t.test("energyCost applies the support cost multiplier", function()
			expect.equal(TechniqueRules.energyCost(DEFS.Bolt, 1.5), 15)
			expect.equal(TechniqueRules.energyCost(DEFS.Bolt, nil), 10)
			expect.equal(TechniqueRules.energyCost(DEFS.Bolt, -1), 0)
		end)

		-- canUse usa o custo com suportes: 10 × 2 = 20.
		t.test("canUse checks energy against the supported cost", function()
			local bar = loadout()
			bar[1].supportSlots = { "Pricey", false }
			expect.equal(TechniqueRules.canUse(bar, {}, 1, 19.99, 0, false, DEFS, SUPPORTS), "Energy")
			expect.equal(TechniqueRules.canUse(bar, {}, 1, 20, 0, false, DEFS, SUPPORTS), "Ok")
		end)

		-- Velocidade de ataque divide a recarga de técnicas Attack.
		t.test("attack speed divides the cooldown of Attack techniques", function()
			local stack = ModifierStack.new({
				{ stat = "AttackSpeed", kind = "Increased", value = 1, source = "test" } :: any,
			})
			expect.equal(TechniqueRules.effectiveCooldown(DEFS.Slash, stack, DEFS.Slash.tags), 1)
			expect.equal(TechniqueRules.effectiveCooldown(DEFS.Slash, ModifierStack.new(), DEFS.Slash.tags), 2)
		end)

		-- Sem a tag Attack, velocidade de ataque não importa.
		t.test("attack speed ignores techniques without the Attack tag", function()
			local stack = ModifierStack.new({
				{ stat = "AttackSpeed", kind = "Increased", value = 1, source = "test" } :: any,
			})
			expect.equal(TechniqueRules.effectiveCooldown(DEFS.Bolt, stack, DEFS.Bolt.tags), 1)
		end)

		-- "Less" de 100%+ de velocidade não divide por zero: piso de 0.1 (recarga ×10).
		t.test("attack speed has a floor so cooldowns never explode", function()
			local stack = ModifierStack.new({
				{ stat = "AttackSpeed", kind = "More", value = -1, source = "test" } :: any,
			})
			expect.near(TechniqueRules.effectiveCooldown(DEFS.Slash, stack, DEFS.Slash.tags), 20)
		end)
	end)

	t.describe("bar auto-fill", function()
		-- Técnica nova entra no primeiro slot vazio, com os slots de suporte pedidos.
		t.test("autoFill uses the first empty slot", function()
			local bar: TechniqueTypes.Loadout = { [1] = TechniqueTypes.newInstance("Bolt", 2) }
			bar[3] = TechniqueTypes.newInstance("Slash", 2)
			expect.equal(TechniqueRules.autoFill(bar, "Orb", 3), 2)
			expect.equal(bar[2].techniqueId, "Orb")
			expect.equal(#bar[2].supportSlots, 3)
			expect.equal(TechniqueRules.autoFill(bar, "Wave", 2), 4)
		end)

		-- Já na barra: não duplica.
		t.test("autoFill never duplicates a technique", function()
			local bar = loadout()
			expect.equal(TechniqueRules.autoFill(bar, "Bolt", 2), nil)
			expect.equal(bar[2], nil)
		end)

		-- Barra cheia: nada muda.
		t.test("autoFill on a full bar does nothing", function()
			local bar: TechniqueTypes.Loadout = {}
			for slot = 1, TechniqueTypes.BAR_SIZE do
				bar[slot] = TechniqueTypes.newInstance(`T{slot}`, 2)
			end
			expect.equal(TechniqueRules.autoFill(bar, "Orb", 2), nil)
			expect.equal(TechniqueRules.slotOf(bar, "Orb"), nil)
		end)

		-- Tirar da barra esvazia o slot; técnica ausente devolve nil.
		t.test("removeTechnique empties its slot", function()
			local bar = loadout()
			expect.equal(TechniqueRules.slotOf(bar, "Bolt"), 1)
			expect.equal(TechniqueRules.removeTechnique(bar, "Bolt"), 1)
			expect.equal(bar[1], nil)
			expect.equal(TechniqueRules.removeTechnique(bar, "Bolt"), nil)
		end)
	end)
end
