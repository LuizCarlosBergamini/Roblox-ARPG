--!strict
-- Modifiers do jogador (nível + equipamento): os mesmos no servidor e na previsão do cliente.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage.Shared.Core.Types)
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local PlayerModifiers = require(ReplicatedStorage.Shared.Domains.Progression.PlayerModifiers)
local SupportResolver = require(ReplicatedStorage.Shared.Domains.Techniques.SupportResolver)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)

local CLASS = { perLevel = { MaxHealth = 10, Damage = 1 } }

-- Dados do teste: independem do balanceamento em Data/.
local DEFS: ItemTypes.ItemDefs = {
	bases = {
		Wraps = {
			id = "Wraps",
			slot = "Gloves",
			displayNameKey = "x",
			levelReq = 1,
			implicits = { { stat = "AttackSpeed", kind = "Increased", value = 0.25, displayKey = "x" } },
		},
	},
	affixes = {},
	rarities = {},
}

local WRAPS: ItemTypes.ItemInstance = {
	uid = "wraps",
	baseId = "Wraps",
	rarity = "Normal",
	itemLevel = 1,
	affixes = {},
	forgePotential = 0,
	seed = 1,
}

local function technique(tags: { Types.Tag }): TechniqueTypes.TechniqueDef
	return { id = "Test", tags = tags, damageType = "Physical", castType = "Instant", cooldown = 2 } :: any
end

local function cooldown(def: TechniqueTypes.TechniqueDef, modifiers: { Types.Modifier }): number
	local resolved = SupportResolver.resolve(def, TechniqueTypes.newInstance("Test", 2), {}, modifiers)
	return TechniqueRules.effectiveCooldown(def, resolved.stack, resolved.tags)
end

return function(t: any)
	local expect = t.expect

	-- Nível 1 sem equipamento: nada.
	t.test("level 1 without equipment gives nothing", function()
		expect.deepEqual(PlayerModifiers.build(CLASS, 1, {}, DEFS), {})
	end)

	-- Juntas = as duas listas que o servidor põe no stack, cada uma com a sua fonte.
	t.test("build is the level list plus the equipment list, each with its source", function()
		local equipment = { Gloves = WRAPS }
		local level = PlayerModifiers.fromLevel(CLASS, 4)
		local gear = PlayerModifiers.fromEquipment(equipment, DEFS)
		local all = PlayerModifiers.build(CLASS, 4, equipment, DEFS)
		expect.equal(#level, 2)
		expect.equal(#gear, 1)
		expect.equal(#all, 3)
		for index, modifier in level do
			expect.equal(modifier.source, PlayerModifiers.LEVEL_SOURCE)
			expect.deepEqual(all[index], modifier)
		end
		expect.equal(gear[1].source, PlayerModifiers.EQUIPMENT_SOURCE)
		expect.deepEqual(all[3], gear[1])
	end)

	-- Bug: o cliente previa a recarga sem o equipamento e segurava o botão pela recarga base, então
	-- velocidade de ataque nos itens não fazia nada.
	t.test("attack speed from gear shortens the cooldown of Attack techniques only", function()
		local modifiers = PlayerModifiers.build(CLASS, 1, { Gloves = WRAPS }, DEFS)
		expect.near(cooldown(technique({ "Melee", "Attack" }), modifiers), 1.6)
		expect.near(cooldown(technique({ "Energy", "Beam" }), modifiers), 2)
		expect.near(cooldown(technique({ "Melee", "Attack" }), {}), 2)
	end)
end
