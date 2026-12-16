--!strict
-- Modelo da tela da forja: linhas (+/↑), seleção, lista filtrada de shards, prévia de custo e
-- desmanchar. Usa as mesmas regras do servidor (ForgeRules), então o que a tela libera passa.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local InventoryRules = require(ReplicatedStorage.Shared.Domains.Items.InventoryRules)
local Materials = require(ReplicatedStorage.Shared.Domains.Items.Materials)
local Rarities = require(ReplicatedStorage.Shared.Domains.Items.Data.Rarities)
local ForgeTypes = require(ReplicatedStorage.Shared.Domains.Forge.ForgeTypes)
local ForgeView = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Forge.ForgeView)

local function tiers(): { ItemTypes.AffixTier }
	local result: { ItemTypes.AffixTier } = {}
	for index = 1, 7 do
		table.insert(result, { min = index, max = index, levelReq = 1, dropOnly = if index > 5 then true else nil })
	end
	return result
end

local function affix(id: string, slotType: ItemTypes.AffixSlotType, slots: { string }): ItemTypes.AffixDef
	return {
		id = id,
		slotType = slotType,
		stat = "Damage",
		kind = "Flat",
		allowedSlots = slots,
		weight = 1,
		displayKey = "x",
		tiers = tiers(),
	}
end

local CTX: ForgeTypes.ForgeContext = {
	defs = {
		bases = { Sword = { id = "Sword", slot = "Weapon", displayNameKey = "x", levelReq = 1, implicits = {} } },
		affixes = {
			P1 = affix("P1", "Prefix", { "Weapon" }),
			P2 = affix("P2", "Prefix", { "Weapon" }),
			S1 = affix("S1", "Suffix", { "Weapon" }),
			HelmOnly = affix("HelmOnly", "Suffix", { "Helmet" }),
		},
		rarities = Rarities,
	},
	config = {
		costByTargetTier = {
			{ min = 1, max = 2 },
			{ min = 2, max = 3 },
			{ min = 3, max = 4 },
			{ min = 4, max = 5 },
			{ min = 5, max = 6 },
		},
		tierPoints = { 0, 2, 5, 9, 14, 20, 27 },
		maxForgeTier = 5,
		shardsPerCraft = 1,
		maxForgeRarity = "Rare",
		salvageMinShards = 1,
	},
	characterLevel = math.huge,
}

local function item(rolls: { ItemTypes.AffixRoll }, potential: number?): ItemTypes.ItemInstance
	return {
		uid = "u",
		baseId = "Sword",
		rarity = if #rolls == 0 then "Normal" else "Rare",
		itemLevel = 1,
		affixes = rolls,
		forgePotential = potential or 20,
		seed = 1,
	}
end

local function shards(amounts: { [string]: number }): Materials.Materials
	local result: Materials.Materials = {}
	for affixId, amount in amounts do
		result[Materials.shardKey(affixId)] = amount
	end
	return result
end

local function rowsOf(model: ForgeView.Model, slotType: string): { ForgeView.Row }
	local result: { ForgeView.Row } = {}
	for _, row in model.rows do
		if row.slotType == slotType then
			table.insert(result, row)
		end
	end
	return result
end

return function(t: any)
	local expect = t.expect

	t.describe("rows", function()
		t.test("a Normal item shows two empty prefix and two empty suffix rows with +", function()
			local model = ForgeView.build(item({}), shards({ P1 = 1 }), nil, CTX)
			expect.equal(#model.rows, 4)
			for _, row in model.rows do
				expect.equal(row.affixIndex, nil)
				expect.equal(row.action, "Add")
			end
			expect.equal(model.rows[1].slotType, "Prefix")
			expect.equal(model.rows[4].slotType, "Suffix")
		end)

		t.test("affix rows show tier, shard count and ↑; a full type has no empty row", function()
			local it = item({ { id = "P1", tier = 2, roll = 0 }, { id = "P2", tier = 5, roll = 0 } })
			local model = ForgeView.build(it, shards({ P1 = 3 }), nil, CTX)
			local prefixes = rowsOf(model, "Prefix")
			expect.equal(#prefixes, 2)
			expect.equal(prefixes[1].affixIndex, 1)
			expect.equal(prefixes[1].tier, 2)
			expect.equal(prefixes[1].shards, 3)
			expect.equal(prefixes[1].action, "Upgrade")
			expect.equal(prefixes[1].blocked, nil)
			-- T5 é o teto da forja: sem botão, com o motivo.
			expect.equal(prefixes[2].action, "None")
			expect.equal(prefixes[2].blocked, "MaxTier")
			expect.equal(#rowsOf(model, "Suffix"), 2)
		end)

		t.test("upgrade without shards or potential stays clickable but shows why", function()
			local it = item({ { id = "P1", tier = 1, roll = 0 } })
			local noShard = ForgeView.build(it, {}, nil, CTX)
			expect.equal(rowsOf(noShard, "Prefix")[1].blocked, "NotEnoughShards")
			local noPotential =
				ForgeView.build(item({ { id = "P1", tier = 1, roll = 0 } }, 0), shards({ P1 = 1 }), nil, CTX)
			expect.equal(rowsOf(noPotential, "Prefix")[1].blocked, "NoPotential")
			expect.equal(rowsOf(noPotential, "Prefix")[1].action, "Upgrade")
		end)

		t.test("an empty row with no affix left to add has no + button", function()
			-- Só S1 serve de sufixo numa arma (HelmOnly é de capacete): com S1 no item, a outra
			-- linha de sufixo fica sem ação.
			local model = ForgeView.build(item({ { id = "S1", tier = 1, roll = 0 } }), {}, nil, CTX)
			local suffixes = rowsOf(model, "Suffix")
			expect.equal(suffixes[2].action, "None")
			expect.equal(suffixes[2].blocked, "NoAffixSlot")
		end)
	end)

	t.describe("selection", function()
		t.test("+ opens the shard list of that type only, with counts, nothing to forge yet", function()
			local it = item({})
			local selection = ForgeView.toggleRow(nil, ForgeView.build(it, {}, nil, CTX).rows[1])
			local model = ForgeView.build(it, shards({ P1 = 2, S1 = 1 }), selection, CTX)
			local list = model.shardList :: { any }
			expect.equal(#list, 2) -- P1 e P2; S1 é sufixo
			expect.equal(list[1].affixId, "P1")
			expect.equal(list[1].count, 2)
			expect.equal(list[2].count, 0)
			expect.falsy(model.canForge)
			expect.equal(model.forgeError, "MissingAffix")
			expect.truthy(model.rows[1].selected)
			expect.falsy(model.rows[2].selected)
		end)

		t.test("picking a shard builds the request and the cost preview of tier 1", function()
			local it = item({})
			local selection = ForgeView.pickShard({ kind = "Add", slotType = "Prefix" }, "P1")
			local model = ForgeView.build(it, shards({ P1 = 1 }), selection, CTX)
			expect.deepEqual(model.request, { op = "AddAffix", affixId = "P1" })
			expect.deepEqual(model.cost, { min = 1, max = 2 })
			expect.truthy(model.canForge)
		end)

		t.test("picking a shard the player does not have cannot forge", function()
			local selection = ForgeView.pickShard({ kind = "Add", slotType = "Prefix" }, "P2")
			local model = ForgeView.build(item({}), shards({ P1 = 1 }), selection, CTX)
			expect.falsy(model.canForge)
			expect.equal(model.forgeError, "NotEnoughShards")
		end)

		t.test("↑ previews the next tier's cost, capped by the potential left", function()
			local it = item({ { id = "P1", tier = 2, roll = 0 } }, 3)
			local selection = ForgeView.toggleRow(nil, rowsOf(ForgeView.build(it, {}, nil, CTX), "Prefix")[1])
			local model = ForgeView.build(it, shards({ P1 = 1 }), selection, CTX)
			expect.deepEqual(model.request, { op = "UpgradeAffix", affixIndex = 1 })
			expect.deepEqual(model.cost, { min = 3, max = 3 }) -- T3 custa 3–4, só restam 3
			expect.truthy(model.canForge)
		end)

		t.test("the same button again clears the selection", function()
			local row = ForgeView.build(item({}), {}, nil, CTX).rows[1]
			local selection = ForgeView.toggleRow(nil, row)
			expect.equal(ForgeView.toggleRow(selection, row), nil)
		end)

		t.test("a selection that no longer fits the item is dropped", function()
			local it = item({ { id = "P1", tier = 1, roll = 0 } })
			local gone = ForgeView.build(it, {}, { kind = "Upgrade", affixIndex = 3 }, CTX)
			expect.equal(gone.selection, nil)
			expect.equal(gone.request, nil)
			-- O shard escolhido já está no item: a lista continua aberta, sem escolha.
			local present = ForgeView.build(it, {}, { kind = "Add", slotType = "Prefix", affixId = "P1" }, CTX)
			expect.deepEqual(present.selection, { kind = "Add", slotType = "Prefix" })
		end)

		t.test("after a craft an upgrade stays selected and an add closes", function()
			expect.deepEqual(
				ForgeView.afterCraft({ kind = "Upgrade", affixIndex = 2 }),
				{ kind = "Upgrade", affixIndex = 2 }
			)
			expect.equal(ForgeView.afterCraft({ kind = "Add", slotType = "Prefix", affixId = "P1" }), nil)
		end)
	end)

	t.describe("salvage", function()
		t.test("a Normal item cannot be salvaged", function()
			local model = ForgeView.build(item({}), {}, nil, CTX)
			expect.falsy(model.canSalvage)
			expect.equal(model.salvage, nil)
		end)

		t.test("salvage gives from 1 to the number of affixes, even with no potential", function()
			local rolls = { { id = "P1", tier = 1, roll = 0 }, { id = "S1", tier = 1, roll = 0 } }
			local model = ForgeView.build(item(rolls, 0), {}, nil, CTX)
			expect.truthy(model.canSalvage)
			expect.deepEqual(model.salvage, { min = 1, max = 2 })
		end)
	end)

	t.describe("pending request", function()
		-- Bug: cliques rápidos passavam do limite de chamadas, o servidor descartava o pedido sem responder
		-- e os botões da forja ficavam desabilitados até fechar a tela.
		t.test("expires without a reply", function()
			local pending: ForgeView.Pending = { uid = "u", sentAt = 10 }
			expect.truthy(ForgeView.isPending(pending, 10))
			expect.truthy(ForgeView.isPending(pending, 10 + ForgeView.REPLY_TIMEOUT - 0.01))
			expect.falsy(ForgeView.isPending(pending, 10 + ForgeView.REPLY_TIMEOUT))
			expect.falsy(ForgeView.isPending(nil, 10))
		end)

		-- A resposta libera; a de outro item (atrasada) não mexe no pedido atual.
		t.test("only a reply about the same item settles it", function()
			local pending: ForgeView.Pending = { uid = "u", sentAt = 10 }
			expect.equal(ForgeView.afterReply(pending, "u"), nil)
			expect.equal(ForgeView.afterReply(pending, "other"), pending)
			expect.equal(ForgeView.afterReply(nil, "u"), nil)
		end)
	end)

	t.describe("resolveItem", function()
		local function state(): InventoryRules.State
			local s = InventoryRules.new(3)
			s.inventory[2] = item({})
			s.equipment.Weapon = {
				uid = "w",
				baseId = "Sword",
				rarity = "Normal",
				itemLevel = 1,
				affixes = {},
				forgePotential = 1,
				seed = 1,
			}
			return s
		end

		t.test("an item in the bag goes to the forge", function()
			local found = ForgeView.resolveItem(state(), "u")
			expect.equal((found :: any).uid, "u")
		end)

		t.test("an equipped item is refused, an unknown uid too", function()
			expect.equal(select(2, ForgeView.resolveItem(state(), "w")), "ItemEquipped")
			expect.equal(select(2, ForgeView.resolveItem(state(), "zz")), "UnknownItem")
			expect.equal(ForgeView.resolveItem(state(), nil), nil)
		end)
	end)

	t.describe("forge level", function()
		local function at(level: number): ForgeTypes.ForgeContext
			return { defs = CTX.defs, config = CTX.config, characterLevel = level }
		end

		t.test("the model shows the item's forge level and the character cap", function()
			local model = ForgeView.build(item({ { id = "P1", tier = 3, roll = 0.5 } }), {}, nil, at(12))
			expect.equal(model.forgeLevel, 5)
			expect.equal(model.levelCap, 12)
		end)

		t.test("without a character level there is no cap to show", function()
			local model = ForgeView.build(item({ { id = "P1", tier = 3, roll = 0.5 } }), {}, nil, CTX)
			expect.equal(model.levelCap, nil)
		end)

		-- A linha de subir fica apagada (ainda clicável) e diz que nível exige.
		t.test("a level-blocked upgrade row says which level it needs", function()
			local model = ForgeView.build(
				item({ { id = "P1", tier = 3, roll = 0.5 } }),
				{ [Materials.shardKey("P1")] = 3 },
				nil,
				at(5)
			)
			local row = model.rows[1]
			expect.equal(row.action, "Upgrade")
			expect.equal(row.blocked, "ForgeLevelTooHigh")
			expect.equal(row.levelNeeded, 9)
		end)

		t.test("an upgrade within the level has no level block", function()
			local model = ForgeView.build(
				item({ { id = "P1", tier = 3, roll = 0.5 } }),
				{ [Materials.shardKey("P1")] = 3 },
				nil,
				at(9)
			)
			expect.equal(model.rows[1].blocked, nil)
			expect.equal(model.rows[1].levelNeeded, nil)
		end)

		-- Escolher a linha bloqueada: o botão Forjar não libera e a prévia diz o nível.
		t.test("choosing a level-blocked upgrade cannot forge and reports the level", function()
			local model = ForgeView.build(
				item({ { id = "P1", tier = 3, roll = 0.5 } }),
				{ [Materials.shardKey("P1")] = 3 },
				{ kind = "Upgrade", affixIndex = 1 },
				at(5)
			)
			expect.falsy(model.canForge)
			expect.equal(model.forgeError, "ForgeLevelTooHigh")
			expect.equal(model.levelNeeded, 9)
		end)
	end)
end
