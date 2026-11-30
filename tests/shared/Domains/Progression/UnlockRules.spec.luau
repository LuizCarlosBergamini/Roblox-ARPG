--!strict
-- Desbloqueio por pontos: pontos derivados, nível mínimo, kit inicial, devolução e respec total.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UnlockRules = require(ReplicatedStorage.Shared.Domains.Progression.UnlockRules)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)

-- Dados fixos do teste: independem do balanceamento em Data/.
local DEFS: any = {
	techniques = {
		Slash = { unlock = { level = 1, cost = 1 } },
		Orb = { unlock = { level = 1, cost = 1 } },
		Beam = { unlock = { level = 3, cost = 1 } },
		Clone = { unlock = { level = 4, cost = 2 } },
	},
	supports = {
		Multi = { unlock = { level = 2, cost = 1 } },
		Wide = { unlock = { level = 2, cost = 1 } },
	},
}
local CLASS = {
	startingTechniques = { "Slash" },
	startingSupports = {},
	startingPoints = 1,
	supportSlotsPerTechnique = 2,
}

local function newKit(): UnlockRules.Kit
	return {
		ownedTechniques = { "Slash" },
		ownedSupports = {},
		loadout = { [1] = TechniqueTypes.newInstance("Slash", 2) },
	}
end

return function(t: any)
	local expect = t.expect

	t.describe("points", function()
		-- Nível 1: só os pontos iniciais; o kit inicial é de graça.
		t.test("level 1 has the starting points and the starting kit is free", function()
			expect.equal(UnlockRules.availablePoints(1, newKit(), CLASS, DEFS, 1), 1)
		end)

		-- Cada nível dá pontos; desbloqueios descontam o custo.
		t.test("each level adds points and unlocks subtract their cost", function()
			local kit = newKit()
			expect.equal(UnlockRules.availablePoints(5, kit, CLASS, DEFS, 1), 5)
			table.insert(kit.ownedTechniques, "Clone")
			table.insert(kit.ownedSupports, "Multi")
			expect.equal(UnlockRules.availablePoints(5, kit, CLASS, DEFS, 1), 2)
			expect.equal(UnlockRules.availablePoints(5, kit, CLASS, DEFS, 2), 6)
		end)

		-- Dados mudaram (custo subiu): pontos ficam negativos e nada é tirado do jogador.
		t.test("points can go negative after a data change and block new unlocks", function()
			local kit = newKit()
			table.insert(kit.ownedTechniques, "Clone") -- custa 2, só há 1 ponto no nível 1
			expect.equal(UnlockRules.availablePoints(1, kit, CLASS, DEFS, 1), -1)
			expect.equal(UnlockRules.canUnlock(1, kit, CLASS, DEFS, "Technique", "Orb", 1), "NoPoints")
			-- Subir de nível paga a dívida: nível 3 → 3 pontos − 2 = 1 livre.
			expect.equal(UnlockRules.canUnlock(3, kit, CLASS, DEFS, "Technique", "Orb", 1), "Ok")
			expect.truthy(table.find(kit.ownedTechniques, "Clone"))
		end)

		-- Ids que sumiram dos dados não contam.
		t.test("unknown owned ids cost nothing", function()
			local kit = newKit()
			table.insert(kit.ownedSupports, "Gone")
			expect.equal(UnlockRules.spentPoints(kit, CLASS, DEFS), 0)
		end)
	end)

	t.describe("unlock", function()
		-- Caminho feliz: técnica vai para o primeiro slot vazio da barra.
		t.test("a technique unlock is owned and auto-filled into the bar", function()
			local kit = newKit()
			expect.equal(UnlockRules.unlock(kit, 1, CLASS, DEFS, "Technique", "Orb", 1), "Ok")
			expect.truthy(table.find(kit.ownedTechniques, "Orb"))
			expect.equal(kit.loadout[2].techniqueId, "Orb")
			expect.equal(#kit.loadout[2].supportSlots, 2)
		end)

		-- Suporte desbloqueado fica possuído, sem encaixar.
		t.test("a support unlock is owned but not equipped", function()
			local kit = newKit()
			expect.equal(UnlockRules.unlock(kit, 2, CLASS, DEFS, "Support", "Multi", 1), "Ok")
			expect.deepEqual(kit.ownedSupports, { "Multi" })
			expect.deepEqual(kit.loadout[1].supportSlots, { false, false } :: { any })
		end)

		-- Nível: um abaixo bloqueia, exatamente o nível libera.
		t.test("the level requirement edge", function()
			expect.equal(UnlockRules.canUnlock(2, newKit(), CLASS, DEFS, "Technique", "Beam", 1), "LevelTooLow")
			expect.equal(UnlockRules.canUnlock(3, newKit(), CLASS, DEFS, "Technique", "Beam", 1), "Ok")
		end)

		-- Sem pontos bloqueia (e o kit não muda).
		t.test("no points blocks and leaves the kit untouched", function()
			local kit = newKit()
			expect.equal(UnlockRules.unlock(kit, 1, CLASS, DEFS, "Technique", "Orb", 1), "Ok")
			expect.equal(UnlockRules.unlock(kit, 2, CLASS, DEFS, "Support", "Multi", 0), "NoPoints")
			expect.deepEqual(kit.ownedSupports, {})
		end)

		-- Custo maior que os pontos livres bloqueia; exatamente o custo basta.
		t.test("the cost edge", function()
			-- Nível 4: 4 pontos. Clone custa 2.
			local kit = newKit()
			table.insert(kit.ownedSupports, "Multi")
			table.insert(kit.ownedSupports, "Wide")
			expect.equal(UnlockRules.canUnlock(4, kit, CLASS, DEFS, "Technique", "Clone", 1), "Ok")
			table.insert(kit.ownedTechniques, "Orb")
			expect.equal(UnlockRules.canUnlock(4, kit, CLASS, DEFS, "Technique", "Clone", 1), "NoPoints")
		end)

		-- Já possuído (inclusive o kit inicial) e desconhecido.
		t.test("owned and unknown are refused", function()
			expect.equal(UnlockRules.unlock(newKit(), 9, CLASS, DEFS, "Technique", "Slash", 1), "AlreadyOwned")
			expect.equal(UnlockRules.unlock(newKit(), 9, CLASS, DEFS, "Technique", "Nope", 1), "Unknown")
			expect.equal(UnlockRules.unlock(newKit(), 9, CLASS, DEFS, "Weapon", "Slash", 1), "Unknown")
		end)

		-- Barra cheia: a técnica fica possuída, fora da barra.
		t.test("a full bar keeps the technique owned but off the bar", function()
			local kit = newKit()
			for slot = 2, TechniqueTypes.BAR_SIZE do
				kit.loadout[slot] = TechniqueTypes.newInstance(`Filler{slot}`, 2)
			end
			expect.equal(UnlockRules.unlock(kit, 1, CLASS, DEFS, "Technique", "Orb", 1), "Ok")
			expect.truthy(table.find(kit.ownedTechniques, "Orb"))
			for slot = 1, TechniqueTypes.BAR_SIZE do
				expect.truthy(kit.loadout[slot].techniqueId ~= "Orb")
			end
		end)
	end)

	t.describe("status", function()
		-- Estado de cada cartão.
		t.test("reports Starting, Owned, Available, LevelTooLow, NoPoints and Unknown", function()
			local kit = newKit()
			table.insert(kit.ownedTechniques, "Orb")
			expect.equal(UnlockRules.status(2, kit, CLASS, DEFS, "Technique", "Slash", 1), "Starting")
			expect.equal(UnlockRules.status(2, kit, CLASS, DEFS, "Technique", "Orb", 1), "Owned")
			expect.equal(UnlockRules.status(2, kit, CLASS, DEFS, "Support", "Multi", 1), "Available")
			expect.equal(UnlockRules.status(2, kit, CLASS, DEFS, "Technique", "Beam", 1), "LevelTooLow")
			expect.equal(UnlockRules.status(1, kit, CLASS, DEFS, "Technique", "Orb", 1), "Owned")
			expect.equal(UnlockRules.status(2, kit, CLASS, DEFS, "Support", "Multi", 0), "NoPoints")
			expect.equal(UnlockRules.status(2, kit, CLASS, DEFS, "Support", "Nope", 1), "Unknown")
		end)

		-- Ordem dos cartões: nível, custo, id.
		t.test("sortedIds orders by level, cost and id", function()
			expect.deepEqual(UnlockRules.sortedIds(DEFS, "Technique"), { "Orb", "Slash", "Beam", "Clone" })
			expect.deepEqual(UnlockRules.sortedIds(DEFS, "Support"), { "Multi", "Wide" })
			expect.deepEqual(UnlockRules.sortedIds(DEFS, "Weapon"), {})
		end)
	end)

	t.describe("refund", function()
		-- Técnica devolvida sai dos possuídos e da barra; o ponto volta.
		t.test("a refunded technique leaves the owned list and the bar", function()
			local kit = newKit()
			UnlockRules.unlock(kit, 1, CLASS, DEFS, "Technique", "Orb", 1)
			expect.equal(UnlockRules.availablePoints(1, kit, CLASS, DEFS, 1), 0)
			expect.equal(UnlockRules.refund(kit, CLASS, "Technique", "Orb"), "Ok")
			expect.falsy(table.find(kit.ownedTechniques, "Orb"))
			expect.equal(kit.loadout[2], nil)
			expect.equal(UnlockRules.availablePoints(1, kit, CLASS, DEFS, 1), 1)
		end)

		-- Suporte devolvido sai de todo slot em que estava.
		t.test("a refunded support is unequipped everywhere", function()
			local kit = newKit()
			UnlockRules.unlock(kit, 2, CLASS, DEFS, "Support", "Multi", 1)
			kit.loadout[1].supportSlots[2] = "Multi"
			expect.equal(UnlockRules.refund(kit, CLASS, "Support", "Multi"), "Ok")
			expect.deepEqual(kit.ownedSupports, {})
			expect.deepEqual(kit.loadout[1].supportSlots, { false, false } :: { any })
		end)

		-- Kit inicial não sai; o que não é possuído não é devolvido.
		t.test("the starting kit and unowned items are refused", function()
			local kit = newKit()
			expect.equal(UnlockRules.refund(kit, CLASS, "Technique", "Slash"), "StartingKit")
			expect.equal(kit.loadout[1].techniqueId, "Slash")
			expect.equal(UnlockRules.refund(kit, CLASS, "Technique", "Orb"), "NotOwned")
			expect.equal(UnlockRules.refund(kit, CLASS, "Weapon", "Orb"), "Unknown")
		end)

		-- Devolver tudo: fica só o kit inicial, com os suportes desencaixados.
		t.test("refundAll keeps only the starting kit", function()
			local kit = newKit()
			UnlockRules.unlock(kit, 5, CLASS, DEFS, "Technique", "Orb", 1)
			UnlockRules.unlock(kit, 5, CLASS, DEFS, "Technique", "Beam", 1)
			UnlockRules.unlock(kit, 5, CLASS, DEFS, "Support", "Multi", 1)
			kit.loadout[1].supportSlots[1] = "Multi"
			expect.equal(UnlockRules.refundAll(kit, CLASS), 3)
			expect.deepEqual(kit.ownedTechniques, { "Slash" })
			expect.deepEqual(kit.ownedSupports, {})
			expect.equal(kit.loadout[1].techniqueId, "Slash")
			expect.deepEqual(kit.loadout[1].supportSlots, { false, false } :: { any })
			expect.equal(kit.loadout[2], nil)
			expect.equal(kit.loadout[3], nil)
			expect.equal(UnlockRules.availablePoints(5, kit, CLASS, DEFS, 1), 5)
		end)

		-- Devolver tudo sem nada desbloqueado não muda nada; kit inicial fora da barra volta.
		t.test("refundAll with nothing unlocked is a no-op and restores the starting technique", function()
			local kit = newKit()
			kit.loadout[1] = nil
			expect.equal(UnlockRules.refundAll(kit, CLASS), 0)
			expect.deepEqual(kit.ownedTechniques, { "Slash" })
			expect.equal(kit.loadout[1].techniqueId, "Slash")
		end)
	end)
end
