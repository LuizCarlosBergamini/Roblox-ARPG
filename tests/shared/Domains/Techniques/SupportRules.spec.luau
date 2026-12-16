--!strict
-- SupportRules: encaixe único por build (move), posse, compatibilidade, slots variáveis.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Techniques = ReplicatedStorage.Shared.Domains.Techniques
local SupportRules = require(Techniques.SupportRules)
local TechniqueTypes = require(Techniques.TechniqueTypes)

local DEFS: any = {
	Bolt = { id = "Bolt", tags = { "Projectile" } },
	Burst = { id = "Burst", tags = { "Area", "Melee" } },
}
local SUPPORTS: any = {
	Multi = { id = "Multi", requiredTags = { "Projectile" }, modifiers = {}, costMultiplier = 1 },
	Wide = { id = "Wide", requiredTags = { "Area" }, modifiers = {}, costMultiplier = 1 },
	Heavy = { id = "Heavy", requiredTags = {}, modifiers = {}, costMultiplier = 1 },
}
local ALL = { "Multi", "Wide", "Heavy" }

local function loadout(): TechniqueTypes.Loadout
	return {
		[1] = TechniqueTypes.newInstance("Bolt", 2),
		[2] = TechniqueTypes.newInstance("Burst", 2),
	}
end

return function(t: any)
	local expect = t.expect

	-- Encaixe simples.
	t.test("equips an owned, compatible support", function()
		local bar = loadout()
		local result, moved = SupportRules.equip(bar, ALL, 1, 2, "Multi", DEFS, SUPPORTS)
		expect.equal(result, "Ok")
		expect.equal(moved, nil)
		expect.equal(bar[1].supportSlots[2], "Multi")
	end)

	-- Encaixar um suporte já usado o move (nunca fica duas vezes).
	t.test("equipping a support used elsewhere moves it", function()
		local bar = loadout()
		SupportRules.equip(bar, ALL, 1, 1, "Heavy", DEFS, SUPPORTS)
		local result, moved = SupportRules.equip(bar, ALL, 2, 2, "Heavy", DEFS, SUPPORTS)
		expect.equal(result, "Ok")
		expect.deepEqual(moved, { techniqueSlot = 1, supportSlot = 1 })
		expect.equal(bar[1].supportSlots[1], false)
		expect.equal(bar[2].supportSlots[2], "Heavy")
	end)

	-- Re-encaixar no mesmo lugar não é "mover".
	t.test("re-equipping in the same slot is a no-op", function()
		local bar = loadout()
		SupportRules.equip(bar, ALL, 1, 1, "Heavy", DEFS, SUPPORTS)
		local result, moved = SupportRules.equip(bar, ALL, 1, 1, "Heavy", DEFS, SUPPORTS)
		expect.equal(result, "Ok")
		expect.equal(moved, nil)
		expect.equal(bar[1].supportSlots[1], "Heavy")
	end)

	-- Substituir: o suporte antigo do slot sai.
	t.test("equipping over an occupied slot replaces it", function()
		local bar = loadout()
		SupportRules.equip(bar, ALL, 1, 1, "Heavy", DEFS, SUPPORTS)
		SupportRules.equip(bar, ALL, 1, 1, "Multi", DEFS, SUPPORTS)
		expect.equal(bar[1].supportSlots[1], "Multi")
		expect.equal(SupportRules.find(bar, "Heavy"), nil)
	end)

	-- Recusas: não possuído, incompatível, desconhecido; nada muda.
	t.test("rejects unowned, incompatible and unknown supports without changes", function()
		local bar = loadout()
		expect.equal(SupportRules.equip(bar, { "Wide" }, 1, 1, "Multi", DEFS, SUPPORTS), "NotOwned")
		expect.equal(SupportRules.equip(bar, ALL, 1, 1, "Wide", DEFS, SUPPORTS), "Incompatible")
		expect.equal(SupportRules.equip(bar, ALL, 1, 1, "Ghost", DEFS, SUPPORTS), "UnknownSupport")
		expect.equal(bar[1].supportSlots[1], false)
	end)

	-- Slots: o limite vem da instância (2 aqui, 4 com mais slots), nunca fixo.
	t.test("slot bounds come from the technique instance", function()
		local bar = loadout()
		expect.equal(SupportRules.equip(bar, ALL, 1, 3, "Multi", DEFS, SUPPORTS), "InvalidSlot")
		expect.equal(SupportRules.equip(bar, ALL, 1, 0, "Multi", DEFS, SUPPORTS), "InvalidSlot")
		expect.equal(SupportRules.equip(bar, ALL, 3, 1, "Multi", DEFS, SUPPORTS), "InvalidSlot")
		bar[1] = TechniqueTypes.newInstance("Bolt", 4)
		expect.equal(SupportRules.equip(bar, ALL, 1, 4, "Multi", DEFS, SUPPORTS), "Ok")
	end)

	-- Desencaixar.
	t.test("unequip empties the slot and validates bounds", function()
		local bar = loadout()
		SupportRules.equip(bar, ALL, 1, 1, "Heavy", DEFS, SUPPORTS)
		expect.equal(SupportRules.unequip(bar, 1, 1), "Ok")
		expect.equal(bar[1].supportSlots[1], false)
		expect.equal(SupportRules.unequip(bar, 1, 9), "InvalidSlot")
	end)

	-- "Afeta:" no painel usa a mesma compatibilidade.
	t.test("affectedSlots lists the bar slots a support affects", function()
		local bar = loadout()
		expect.deepEqual(SupportRules.affectedSlots(SUPPORTS.Multi, bar, DEFS), { 1 })
		expect.deepEqual(SupportRules.affectedSlots(SUPPORTS.Heavy, bar, DEFS), { 1, 2 })
		expect.deepEqual(SupportRules.affectedSlots(SUPPORTS.Wide, {}, DEFS), {})
	end)

	-- Save corrompido: remove desconhecidos, não possuídos, incompatíveis e repetidos.
	t.test("sanitize removes invalid and duplicated supports", function()
		local bar = loadout()
		bar[1].supportSlots = { "Multi", "Ghost" }
		bar[2].supportSlots = { "Multi", "Wide" }
		local removed = SupportRules.sanitize(bar, { "Multi" }, DEFS, SUPPORTS)
		expect.equal(removed, 3)
		expect.deepEqual(bar[1].supportSlots, { "Multi", false } :: { any })
		expect.deepEqual(bar[2].supportSlots, { false, false } :: { any })
	end)

	-- Tela de desbloqueios: técnicas afetadas, na ordem de desbloqueio, com ou sem barra.
	t.test("affectedTechniques lists every compatible technique by unlock level then id", function()
		local defs: any = {
			Zed = { id = "Zed", tags = { "Projectile" }, unlock = { level = 3, cost = 1 } },
			Bolt = { id = "Bolt", tags = { "Projectile" }, unlock = { level = 1, cost = 1 } },
			Arc = { id = "Arc", tags = { "Projectile" }, unlock = { level = 3, cost = 1 } },
			Burst = { id = "Burst", tags = { "Area" }, unlock = { level = 1, cost = 1 } },
		}
		expect.deepEqual(SupportRules.affectedTechniques(SUPPORTS.Multi, defs), { "Bolt", "Arc", "Zed" })
		expect.deepEqual(SupportRules.affectedTechniques(SUPPORTS.Wide, defs), { "Burst" })
		-- Sem tags exigidas, vale para todas.
		expect.equal(#SupportRules.affectedTechniques(SUPPORTS.Heavy, defs), 4)
		expect.deepEqual(SupportRules.affectedTechniques(SUPPORTS.Multi, {}), {})
	end)
end
