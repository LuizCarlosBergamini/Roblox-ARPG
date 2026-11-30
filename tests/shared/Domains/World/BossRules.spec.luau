--!strict
-- Fase, fúria e rotação do chefe.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BossRules = require(ReplicatedStorage.Shared.Domains.World.BossRules)

-- Config fixa do teste: independe do balanceamento em Data/.
local CONFIG: any = {
	enrageThreshold = 0.5,
	enrageWindupMultiplier = 0.7,
	rotation = { "Slam", "Charge", "Nova" },
	enragedRotation = { "Slam", "Charge", "Slam", "Nova" },
}

return function(t: any)
	local expect = t.expect

	-- Exatamente 50% já é fúria; um pouco acima, não.
	t.test("exactly at the threshold is enraged, just above is not", function()
		expect.equal(BossRules.phaseFor(0.5, CONFIG), "Enraged")
		expect.equal(BossRules.phaseFor(0.5001, CONFIG), "Normal")
		expect.equal(BossRules.phaseFor(1, CONFIG), "Normal")
		expect.equal(BossRules.phaseFor(0, CONFIG), "Enraged")
	end)

	-- Fúria encurta o aviso; fase normal não mexe.
	t.test("enrage shortens windups, normal does not", function()
		expect.equal(BossRules.windupMultiplier("Normal", CONFIG), 1)
		expect.near(BossRules.windupMultiplier("Enraged", CONFIG), 0.7)
	end)

	-- A rotação se repete em ordem.
	t.test("the rotation cycles in order", function()
		local seen = {}
		for index = 1, 6 do
			table.insert(seen, BossRules.attackAt(index, "Normal", CONFIG))
		end
		expect.deepEqual(seen, { "Slam", "Charge", "Nova", "Slam", "Charge", "Nova" })
	end)

	-- Em fúria entra a pancada extra.
	t.test("the enraged rotation has the extra slam", function()
		local seen = {}
		for index = 1, 4 do
			table.insert(seen, BossRules.attackAt(index, "Enraged", CONFIG))
		end
		expect.deepEqual(seen, { "Slam", "Charge", "Slam", "Nova" })
	end)

	-- Índice zero/negativo conta como o primeiro (nunca quebra).
	t.test("index zero or negative is the first attack", function()
		expect.equal(BossRules.attackAt(0, "Normal", CONFIG), "Slam")
		expect.equal(BossRules.attackAt(-4, "Normal", CONFIG), "Slam")
	end)
end
