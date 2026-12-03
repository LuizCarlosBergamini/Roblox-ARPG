--!strict
-- Linhas da coluna "Atributos" do inventário (lógica pura). Recebe a ficha calculada pelo
-- servidor (StatAggregator.Sheet, via CharacterStats) e só formata: nenhuma conta de jogo aqui.
-- A ordem e o formato de cada linha são dados (ROWS); um stat novo na ficha entra só aqui.
local Strings = require(script.Parent.Parent.Parent.Core.Strings.Strings)

-- Integer: arredonda; PerSecond: "2.5/s"; Percent: fração ×100 com "%" (0.25 → "25%").
-- Multipliers (MoveSpeed, AttackSpeed, CritMultiplier) também são Percent: 1.05 → "105%".
export type Format = "Integer" | "PerSecond" | "Percent"

export type RowDef = { stat: string, format: Format }
export type Row = { stat: string, label: string, value: string }

local ROWS: { RowDef } = {
	{ stat = "MaxHealth", format = "Integer" },
	{ stat = "HealthRegen", format = "PerSecond" },
	{ stat = "LifeLeech", format = "Percent" },
	{ stat = "MaxEnergy", format = "Integer" },
	{ stat = "EnergyRegen", format = "PerSecond" },
	{ stat = "Armor", format = "Integer" },
	{ stat = "PhysicalMitigation", format = "Percent" },
	{ stat = "FireResistance", format = "Percent" },
	{ stat = "IceResistance", format = "Percent" },
	{ stat = "LightningResistance", format = "Percent" },
	{ stat = "ShadowResistance", format = "Percent" },
	{ stat = "CritChance", format = "Percent" },
	{ stat = "CritMultiplier", format = "Percent" },
	{ stat = "AttackSpeed", format = "Percent" },
	{ stat = "MoveSpeed", format = "Percent" },
}
for _, row in ROWS do
	table.freeze(row)
end
table.freeze(ROWS)

local StatText = {}

StatText.ROWS = ROWS

-- Até 1 casa, sem ".0" (12 → "12", 2.25 → "2.3").
local function short(value: number): string
	local rounded = math.floor(value * 10 + 0.5) / 10
	if rounded == math.floor(rounded) then
		return string.format("%d", rounded)
	end
	return string.format("%.1f", rounded)
end

function StatText.formatValue(value: number, format: Format): string
	if format == "Integer" then
		return string.format("%d", math.floor(value + 0.5))
	elseif format == "PerSecond" then
		return `{short(value)}/s`
	end
	return `{short(value * 100)}%`
end

-- Uma linha por ROWS; stat ausente na ficha (payload antigo) aparece como 0.
function StatText.rows(sheet: { [string]: number }): { Row }
	local rows: { Row } = {}
	for _, def in ROWS do
		table.insert(rows, {
			stat = def.stat,
			label = Strings.get(`stats.{def.stat}`),
			value = StatText.formatValue(sheet[def.stat] or 0, def.format),
		})
	end
	return rows
end

return StatText
