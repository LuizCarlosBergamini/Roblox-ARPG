--!strict
-- Texto do tooltip: mesmos valores do servidor, porcentagens ×100, ordem das linhas e item
-- com base/raridade fora dos dados.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local ItemText = require(ReplicatedStorage.Shared.Domains.Items.ItemText)

local function item(overrides: { [string]: any }): ItemTypes.ItemInstance
	local result: { [string]: any } = {
		uid = "a",
		baseId = "ShortBlade",
		rarity = "Rare",
		itemLevel = 7,
		affixes = {},
		forgePotential = 22,
		seed = 1,
	}
	for key, value in overrides do
		result[key] = value
	end
	return result :: any
end

return function(t: any)
	local expect = t.expect

	t.describe("formatNumber", function()
		-- Inteiro sem casas; até 2 casas sem zero sobrando; ruído de ponto flutuante some.
		t.test("drops trailing zeros and float noise", function()
			expect.equal(ItemText.formatNumber(12), "12")
			expect.equal(ItemText.formatNumber(0), "0")
			expect.equal(ItemText.formatNumber(2.5), "2.5")
			expect.equal(ItemText.formatNumber(1 / 3), "0.33")
			expect.equal(ItemText.formatNumber(0.07 * 100), "7")
			expect.equal(ItemText.formatNumber(1.999), "2")
		end)
	end)

	t.describe("formatLine", function()
		-- String com "{value}%" mostra a fração ×100; sem "%", o valor cru.
		t.test("percent strings show fractions times 100", function()
			expect.equal(ItemText.formatLine("affix.IncreasedDamage", 0.12), "+12% de dano aumentado")
			expect.equal(ItemText.formatLine("affix.CritChance", 0.015), "+1.5% de chance de crítico")
			expect.equal(ItemText.formatLine("affix.Armor", 10), "+10 de Armadura")
		end)
	end)

	t.describe("describe", function()
		-- Implicit primeiro, depois prefixos e sufixos (mesmo se o save guardar outra ordem).
		t.test("lines are implicits, then prefixes, then suffixes", function()
			local desc = ItemText.describe(item({
				affixes = {
					{ id = "CritChance", tier = 1, roll = 1 },
					{ id = "IncreasedDamage", tier = 1, roll = 0 },
					{ id = "AddedDamage", tier = 2, roll = 1 },
				},
			}))
			expect.equal(#desc.lines, 4)
			expect.deepEqual(desc.lines[1], { text = "+3 de dano por golpe", kind = "Implicit" })
			expect.deepEqual(desc.lines[2], { text = "+5% de dano aumentado", kind = "Prefix" })
			expect.deepEqual(desc.lines[3], { text = "+4 de dano por golpe", kind = "Prefix" })
			expect.deepEqual(desc.lines[4], { text = "+1.5% de chance de crítico", kind = "Suffix" })
		end)

		-- Cabeçalho: nome da base, raridade · slot, requisito, nível do item e potencial.
		t.test("header fields come from the base and rarity data", function()
			local desc = ItemText.describe(item({ baseId = "FocusStaff" }))
			expect.truthy(desc.known)
			expect.equal(desc.name, ptBR["item.base.FocusStaff"])
			expect.equal(desc.rarity, "Rare")
			expect.equal(desc.info, `{ptBR["item.rarity.Rare"]} · {ptBR["item.slot.Weapon"]}`)
			expect.equal(desc.requirement, "Requer nível 3")
			expect.equal(desc.itemLevel, "Nível do item: 7")
			expect.equal(desc.forgePotential, "Potencial de forja: 22")
		end)

		-- Normal sem affixes: só o implicit.
		t.test("normal item shows only the implicit", function()
			local desc = ItemText.describe(item({ rarity = "Normal", baseId = "Bandana" }))
			expect.equal(#desc.lines, 1)
			expect.equal(desc.lines[1].kind, "Implicit")
		end)

		-- Affix fora dos dados é pulado (o save já o tira; aqui só não quebra).
		t.test("unknown affix is skipped", function()
			local desc = ItemText.describe(item({ affixes = { { id = "Nope", tier = 1, roll = 0.5 } } }))
			expect.equal(#desc.lines, 1)
		end)

		-- Base fora dos dados (decisão da fase C): "Item desconhecido", sem slot nem requisito.
		t.test("unknown base is described without slot or requirement", function()
			local desc =
				ItemText.describe(item({ baseId = "Removed", affixes = { { id = "Armor", tier = 1, roll = 0 } } }))
			expect.falsy(desc.known)
			expect.equal(desc.name, ptBR["item.unknown"])
			expect.equal(desc.requirement, nil)
			expect.equal(desc.info, ptBR["item.rarity.Rare"])
			expect.equal(#desc.lines, 1) -- o affix conhecido continua visível
		end)

		-- Raridade fora dos dados vira Normal (cor e nome) em vez de quebrar.
		t.test("unknown rarity falls back to Normal", function()
			local desc = ItemText.describe(item({ rarity = "Mythic" }))
			expect.equal(desc.rarity, "Normal")
			expect.equal(desc.info, `{ptBR["item.rarity.Normal"]} · {ptBR["item.slot.Weapon"]}`)
		end)

		-- Toda string que o tooltip usa existe.
		t.test("tooltip strings exist", function()
			for _, key in { "item.unknown", "item.info", "item.requirement", "item.itemLevel", "item.forgePotential" } do
				expect.truthy(ptBR[key])
			end
		end)
	end)
end
