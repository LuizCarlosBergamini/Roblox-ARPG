--!strict
-- Coluna de atributos: uma linha por stat da ficha, com formato certo e strings existentes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local StatText = require(ReplicatedStorage.Shared.Domains.Progression.StatText)
local StatAggregator = require(ReplicatedStorage.Shared.Domains.Progression.StatAggregator)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)

return function(t: any)
	local expect = t.expect

	-- Inteiro arredonda; por segundo e porcentagem com até 1 casa, sem ".0".
	t.test("formatValue per format", function()
		expect.equal(StatText.formatValue(99.6, "Integer"), "100")
		expect.equal(StatText.formatValue(0, "Integer"), "0")
		expect.equal(StatText.formatValue(2.25, "PerSecond"), "2.3/s")
		expect.equal(StatText.formatValue(3, "PerSecond"), "3/s")
		expect.equal(StatText.formatValue(0.75, "Percent"), "75%")
		expect.equal(StatText.formatValue(1.05, "Percent"), "105%")
		expect.equal(StatText.formatValue(0.0525, "Percent"), "5.3%")
		expect.equal(StatText.formatValue(-0.1, "Percent"), "-10%")
	end)

	-- Toda linha da ficha (StatAggregator.Sheet) aparece uma vez, com string de rótulo.
	t.test("rows cover every sheet field exactly once with labels", function()
		local sheet = StatAggregator.sheet(ModifierStack.new(), { MaxHealth = 100, MaxEnergy = 50 })
		local seen: { [string]: boolean } = {}
		for _, def in StatText.ROWS do
			expect.falsy(seen[def.stat])
			seen[def.stat] = true
			expect.truthy(ptBR[`stats.{def.stat}`])
		end
		for field in sheet :: { [string]: number } do
			if not seen[field] then
				error(`StatText.ROWS não mostra {field}`)
			end
		end
		expect.equal(#StatText.rows(sheet :: any), #StatText.ROWS)
	end)

	-- Valores vêm da ficha; stat ausente (payload antigo) vira 0.
	t.test("rows format the sheet values and default missing ones to 0", function()
		local rows = StatText.rows({ MaxHealth = 120, FireResistance = 0.4 })
		local byStat: { [string]: string } = {}
		for _, row in rows do
			byStat[row.stat] = row.value
		end
		expect.equal(byStat.MaxHealth, "120")
		expect.equal(byStat.FireResistance, "40%")
		expect.equal(byStat.Armor, "0")
		expect.equal(rows[1].label, ptBR["stats.MaxHealth"])
	end)
end
