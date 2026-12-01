--!strict
-- Save: modelo, migração 0→1, personagem ativo por realm e limpeza contra os dados atuais.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ItemFactory = require(ReplicatedStorage.Shared.Domains.Items.ItemFactory)
local SaveSchema = require(ReplicatedStorage.Shared.Domains.Player.SaveSchema)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)

local TECHNIQUES: any = {
	Bolt = { id = "Bolt", tags = { "Projectile" } },
	Burst = { id = "Burst", tags = { "Area" } },
}
local SUPPORTS: any = {
	Multi = { id = "Multi", requiredTags = { "Projectile" }, modifiers = {}, costMultiplier = 1 },
	Wide = { id = "Wide", requiredTags = { "Area" }, modifiers = {}, costMultiplier = 1 },
}
local CLASS = {
	id = "Fighter",
	startingTechniques = { "Bolt", "Burst" },
	startingSupports = { "Multi", "Wide" },
	supportSlotsPerTechnique = 2,
}

local function item(uid: string, baseId: string): any
	return ItemFactory.create({ uid = uid, baseId = baseId, rarity = "Rare", itemLevel = 20, seed = 7 })
end

return function(t: any)
	local expect = t.expect

	-- Modelo: versão atual e campos do topo.
	t.test("the template is at the current version with empty realms", function()
		local data = SaveSchema.template()
		expect.equal(data.dataVersion, SaveSchema.VERSION)
		expect.deepEqual(data.realms, {})
		expect.deepEqual(data.transmog, {})
	end)

	-- Save sem versão (v0) migra para a atual mantendo o que já existia.
	t.test("an unversioned save migrates to the current version", function()
		local data: any = { realms = { permanent = { kept = true } } }
		expect.truthy(SaveSchema.migrate(data))
		expect.equal(data.dataVersion, SaveSchema.VERSION)
		expect.truthy(data.realms.permanent.kept)
		expect.deepEqual(data.transmog, {})
	end)

	-- Save atual não muda.
	t.test("a current save is left unchanged", function()
		local data = SaveSchema.template()
		expect.falsy(SaveSchema.migrate(data))
	end)

	-- Save de versão futura é recusado (nunca sobrescrever o que não entendemos).
	t.test("a save from a newer version is refused", function()
		expect.throws(function()
			SaveSchema.migrate({ dataVersion = SaveSchema.VERSION + 1 })
		end, "mais novo")
	end)

	-- Primeiro acesso cria realm e personagem da classe; o segundo devolve o mesmo.
	t.test("ensureActiveCharacter creates once and then reuses", function()
		local data = SaveSchema.template()
		local first, created = SaveSchema.ensureActiveCharacter(data, "permanent", CLASS)
		expect.truthy(created)
		expect.equal(first.classId, "Fighter")
		expect.equal(data.realms.permanent.activeCharacterId, first.id)
		local again, createdAgain = SaveSchema.ensureActiveCharacter(data, "permanent", CLASS)
		expect.falsy(createdAgain)
		expect.equal(again, first)
	end)

	-- Personagem novo: barra densa de BAR_SIZE, técnicas iniciais, slots da classe.
	t.test("a new character has a dense bar with the class loadout", function()
		local character = SaveSchema.newCharacter("c1", CLASS)
		expect.equal(#character.techniques.bar, TechniqueTypes.BAR_SIZE)
		local first: any = character.techniques.bar[1]
		expect.truthy(first and first.techniqueId == "Bolt" and #first.supportSlots == 2)
		expect.equal(character.techniques.bar[3], false)
		expect.deepEqual(character.ownedSupports, { "Multi", "Wide" })
		local loadout = SaveSchema.toLoadout(character)
		expect.equal(loadout[2].techniqueId, "Burst")
		expect.equal(loadout[3], nil)
	end)

	-- Limpeza: técnica/suporte que sumiu dos dados, repetidos e slots demais.
	t.test("sanitize drops unknown entries, duplicates and extra slots", function()
		local character = SaveSchema.newCharacter("c1", CLASS)
		character.techniques.owned = { "Bolt", "Bolt", "Gone", "Burst" }
		character.ownedSupports = { "Multi", "Ghost", "Multi" }
		local bolt = character.techniques.bar[1] :: TechniqueTypes.TechniqueInstance
		bolt.supportSlots = { "Multi", false, false, false, "Multi" } -- 5 > máximo 4
		character.techniques.bar[2] = TechniqueTypes.newInstance("Gone", 2)
		local burst = TechniqueTypes.newInstance("Burst", 2)
		burst.supportSlots = { "Multi", "Wide" } -- Multi incompatível e repetido; Wide não possuído
		character.techniques.bar[3] = burst

		local fixes = SaveSchema.sanitize(character, TECHNIQUES, SUPPORTS)
		expect.truthy(fixes > 0)
		expect.deepEqual(character.techniques.owned, { "Bolt", "Burst" })
		expect.deepEqual(character.ownedSupports, { "Multi" })
		expect.equal(#bolt.supportSlots, TechniqueTypes.MAX_SUPPORT_SLOTS)
		expect.equal(bolt.supportSlots[1], "Multi")
		expect.equal(character.techniques.bar[2], false)
		expect.deepEqual(burst.supportSlots, { false, false } :: { any })
	end)

	-- Save limpo: nenhuma correção.
	t.test("sanitize reports zero fixes for a clean character", function()
		local character = SaveSchema.newCharacter("c1", CLASS)
		expect.equal(SaveSchema.sanitize(character, TECHNIQUES, SUPPORTS), 0)
	end)

	-- Nível fora da faixa é corrigido.
	t.test("sanitize clamps the level", function()
		local character = SaveSchema.newCharacter("c1", CLASS)
		character.level = 999
		SaveSchema.sanitize(character, TECHNIQUES, SUPPORTS)
		expect.equal(character.level, 100)
	end)
	-- Loadout de runtime é cópia: mexer nele não muda o save até writeLoadout.
	t.test("toLoadout copies and writeLoadout writes back densely", function()
		local character = SaveSchema.newCharacter("c1", CLASS)
		local loadout = SaveSchema.toLoadout(character)
		loadout[1].supportSlots[1] = "Multi"
		local saved = character.techniques.bar[1] :: TechniqueTypes.TechniqueInstance
		expect.equal(saved.supportSlots[1], false)
		loadout[2] = nil :: any
		SaveSchema.writeLoadout(character, loadout)
		local written = character.techniques.bar[1] :: TechniqueTypes.TechniqueInstance
		expect.equal(written.supportSlots[1], "Multi")
		expect.equal(character.techniques.bar[2], false)
		expect.equal(#character.techniques.bar, TechniqueTypes.BAR_SIZE)
		loadout[1].supportSlots[1] = false
		expect.equal(written.supportSlots[1], "Multi")
	end)

	-- v1 → v2: quem tinha tudo de graça volta ao kit inicial; nível e XP ficam; a barra perde
	-- as técnicas não possuídas e todos os suportes.
	t.test("v1 to v2 resets the owned kit and keeps level and XP", function()
		local instance = function(id: string, supports: { any }): any
			return { techniqueId = id, level = 1, xp = 0, supportSlots = supports, allocatedNodes = {} }
		end
		local data: any = {
			dataVersion = 1,
			transmog = {},
			realms = {
				permanent = {
					activeCharacterId = "c1",
					nextCharacterNumber = 2,
					stash = {},
					materials = {},
					characters = {
						c1 = {
							id = "c1",
							classId = "Fighter",
							level = 7,
							xp = 33,
							techniques = {
								owned = { "GaleSlash", "SpiralCore", "CelestialCannon" },
								bar = {
									instance("SpiralCore", { "Multiply", false }),
									instance("GaleSlash", { "Spiral", "Multiply" }),
									instance("CelestialCannon", { false, false }),
									false,
									false,
								},
							},
							ownedSupports = { "Spiral", "Multiply" },
							equipment = {},
							inventory = {},
							passives = {},
						},
					},
				},
			},
		}
		expect.truthy(SaveSchema.migrate(data))
		expect.equal(data.dataVersion, SaveSchema.VERSION)
		local character = data.realms.permanent.characters.c1
		expect.equal(character.level, 7)
		expect.equal(character.xp, 33)
		expect.deepEqual(character.techniques.owned, { "GaleSlash" })
		expect.deepEqual(character.ownedSupports, {})
		local bar = character.techniques.bar
		expect.equal(bar[1], false)
		expect.equal(bar[2].techniqueId, "GaleSlash")
		expect.deepEqual(bar[2].supportSlots, { false, false })
		expect.equal(bar[3], false)
		expect.equal(#bar, TechniqueTypes.BAR_SIZE)
	end)

	-- v1 → v2 tolera save malformado (sem realms com personagens, personagem sem técnicas).
	t.test("v1 to v2 tolerates malformed saves", function()
		local data: any = {
			dataVersion = 1,
			transmog = {},
			realms = { a = "lixo", b = { characters = { c1 = { classId = "Unknown" }, c2 = 5 } } },
		}
		expect.truthy(SaveSchema.migrate(data))
		local c1 = data.realms.b.characters.c1
		expect.deepEqual(c1.techniques.owned, { "GaleSlash" })
		expect.deepEqual(c1.ownedSupports, {})
	end)

	-- Kit inicial que falta é devolvido (e a técnica entra no primeiro slot vazio).
	t.test("ensureStartingKit restores a missing starting kit", function()
		local character = SaveSchema.newCharacter("c1", CLASS)
		character.techniques.owned = { "Burst" }
		character.techniques.bar[1] = false
		character.ownedSupports = {}
		expect.equal(SaveSchema.ensureStartingKit(character, CLASS), 3)
		expect.truthy(table.find(character.techniques.owned, "Bolt"))
		expect.deepEqual(character.ownedSupports, { "Multi", "Wide" })
		local first = character.techniques.bar[1] :: TechniqueTypes.TechniqueInstance
		expect.equal(first.techniqueId, "Bolt")
		expect.equal(SaveSchema.ensureStartingKit(character, CLASS), 0)
	end)

	-- Técnica inicial possuída mas fora da barra não é duplicada na barra.
	t.test("ensureStartingKit does not touch an owned starting technique", function()
		local character = SaveSchema.newCharacter("c1", CLASS)
		character.techniques.bar[1] = false
		expect.equal(SaveSchema.ensureStartingKit(character, CLASS), 0)
		expect.equal(character.techniques.bar[1], false)
	end)

	-- writeOwned grava cópias.
	t.test("writeOwned stores copies", function()
		local character = SaveSchema.newCharacter("c1", CLASS)
		local techniques = { "Bolt" }
		SaveSchema.writeOwned(character, techniques, {})
		table.insert(techniques, "Burst")
		expect.deepEqual(character.techniques.owned, { "Bolt" })
		expect.deepEqual(character.ownedSupports, {})
	end)

	-- XP inválido no save vira 0.
	t.test("sanitize fixes negative or NaN XP", function()
		for _, bad in { -10, 0 / 0, "x" :: any } do
			local character = SaveSchema.newCharacter("c1", CLASS)
			character.xp = bad
			SaveSchema.sanitize(character, TECHNIQUES, SUPPORTS)
			expect.equal(character.xp, 0)
		end
	end)

	t.describe("items (schema 3)", function()
		local function character(): any
			local c: any = SaveSchema.newCharacter("c1", CLASS)
			return c
		end

		-- Personagem novo nasce com inventário denso do tamanho atual e equipamento vazio.
		t.test("a new character has a dense empty inventory", function()
			local c = character()
			expect.equal(#c.inventory, Constants.INVENTORY_SIZE)
			for cell = 1, Constants.INVENTORY_SIZE do
				expect.equal(c.inventory[cell], false)
			end
			expect.deepEqual(c.equipment, {})
		end)

		-- v2 -> v3: inventário vazio vira 30 células `false`; o que já havia nas células fica.
		t.test("v2 to v3 pads the inventory and keeps existing items", function()
			local kept = item("a", "ShortBlade")
			local data: any = {
				dataVersion = 2,
				transmog = {},
				realms = {
					permanent = {
						characters = { c1 = { classId = "Fighter", inventory = { kept }, equipment = {} } },
					},
				},
			}
			expect.truthy(SaveSchema.migrate(data))
			expect.equal(data.dataVersion, 3)
			local inventory = data.realms.permanent.characters.c1.inventory
			expect.equal(#inventory, 30)
			expect.equal(inventory[1].uid, "a")
			expect.equal(inventory[2], false)
			expect.equal(inventory[30], false)
		end)

		-- v2 -> v3 tolera save malformado (inventário/equipamento que não são tabelas).
		t.test("v2 to v3 tolerates malformed characters", function()
			local data: any = {
				dataVersion = 2,
				transmog = {},
				realms = {
					a = "lixo",
					b = { characters = { c1 = { inventory = 5, equipment = "x" }, c2 = 7 } },
				},
			}
			expect.truthy(SaveSchema.migrate(data))
			local c1 = data.realms.b.characters.c1
			expect.equal(#c1.inventory, 30)
			expect.deepEqual(c1.equipment, {})
		end)

		-- Save limpo não muda; item válido sai idêntico.
		t.test("sanitizeItems leaves a clean save alone", function()
			local c = character()
			c.inventory[3] = item("a", "ShortBlade")
			c.equipment.Helmet = item("b", "Bandana")
			expect.equal(SaveSchema.sanitizeItems(c, {}), 0)
			expect.equal(c.inventory[3].uid, "a")
			expect.equal(c.equipment.Helmet.uid, "b")
			expect.equal(#c.inventory, Constants.INVENTORY_SIZE)
		end)

		-- Inventário/equipamento que não são tabelas viram vazios.
		t.test("sanitizeItems recovers from non-table fields", function()
			local c = character()
			c.inventory = 5
			c.equipment = "x"
			SaveSchema.sanitizeItems(c, {})
			expect.equal(#c.inventory, Constants.INVENTORY_SIZE)
			expect.deepEqual(c.equipment, {})
		end)

		-- Base ou raridade que sumiram dos dados: o item FICA (inutilizável, nada é apagado).
		-- Affix desconhecido: só o affix some. Só lixo (não é item) é descartado.
		t.test("sanitizeItems keeps unknown base/rarity items and drops only the unknown affix", function()
			local c = character()
			local badBase = item("a", "ShortBlade")
			badBase.baseId = "Gone"
			local badAffix = item("b", "ShortBlade")
			badAffix.affixes[1] = { id = "Gone", tier = 1, roll = 0.5 }
			local badRarity = item("c", "ShortBlade")
			badRarity.rarity = "Mythic"
			c.inventory[1] = badBase
			c.inventory[2] = badAffix
			c.inventory[3] = badRarity
			c.inventory[4] = "lixo"
			local keptAffixes = #badAffix.affixes - 1
			local equippedGone = item("d", "ShortBlade")
			equippedGone.baseId = "Gone"
			c.equipment.Weapon = equippedGone -- base desconhecida equipada: sai do slot, não do jogo
			expect.equal(SaveSchema.sanitizeItems(c, {}), 3) -- lixo + 1 affix + base desconhecida equipada
			expect.equal(c.equipment.Weapon, nil)
			expect.equal(c.inventory[4].uid, "d")
			expect.equal(c.inventory[1].baseId, "Gone")
			expect.equal(c.inventory[3].rarity, "Mythic")
			expect.equal(c.inventory[2].uid, "b")
			expect.equal(#c.inventory[2].affixes, keptAffixes)
			for _, roll in c.inventory[2].affixes do
				expect.truthy(roll.id ~= "Gone")
			end
		end)

		-- Tier e roll fora da faixa são presos; NaN vira o valor de reserva.
		t.test("sanitizeItems clamps tier and roll", function()
			local c = character()
			local weapon = item("a", "ShortBlade")
			expect.truthy(#weapon.affixes >= 2)
			weapon.affixes = {
				{ id = weapon.affixes[1].id, tier = 99, roll = 5 },
				{ id = weapon.affixes[2].id, tier = -3, roll = 0 / 0 },
			}
			c.inventory[1] = weapon
			SaveSchema.sanitizeItems(c, {})
			local cleaned = c.inventory[1]
			expect.equal(cleaned.affixes[1].roll, 1)
			expect.truthy(cleaned.affixes[1].tier < 99)
			expect.equal(cleaned.affixes[2].tier, 1)
			expect.equal(cleaned.affixes[2].roll, 0)
		end)

		-- uid repetido: o equipado vence, as cópias somem.
		t.test("sanitizeItems removes duplicate uids", function()
			local c = character()
			c.equipment.Weapon = item("same", "ShortBlade")
			c.inventory[1] = item("same", "ShortBlade")
			c.inventory[2] = item("same", "Bandana")
			c.inventory[3] = item("other", "Bandana")
			expect.equal(SaveSchema.sanitizeItems(c, {}), 2)
			expect.equal(c.equipment.Weapon.uid, "same")
			expect.equal(c.inventory[1], false)
			expect.equal(c.inventory[2], false)
			expect.equal(c.inventory[3].uid, "other")
		end)

		-- Equipado no slot errado vai para o inventário (primeira célula livre).
		t.test("sanitizeItems moves wrong-slot equipment to the inventory", function()
			local c = character()
			c.inventory[1] = item("a", "Bandana")
			c.equipment.Weapon = item("b", "Bandana") -- elmo no slot de arma
			expect.equal(SaveSchema.sanitizeItems(c, {}), 1)
			expect.equal(c.equipment.Weapon, nil)
			expect.equal(c.inventory[2].uid, "b")
		end)

		-- Slot errado com inventário cheio: o item vai para o baú (nada se perde, e o inventário
		-- nunca estoura).
		t.test("sanitizeItems sends wrong-slot equipment to the stash when the inventory is full", function()
			local c = character()
			for cell = 1, Constants.INVENTORY_SIZE do
				c.inventory[cell] = item(`i{cell}`, "ShortBlade")
			end
			c.equipment.Weapon = item("b", "Bandana")
			local stash: { any } = {}
			expect.equal(SaveSchema.sanitizeItems(c, stash), 2) -- slot errado + sem espaço
			expect.equal(c.equipment.Weapon, nil)
			expect.equal(#c.inventory, Constants.INVENTORY_SIZE)
			expect.equal(#stash, 1)
			expect.equal(stash[1].uid, "b")
			expect.equal(SaveSchema.sanitizeItems(c, stash), 0)
			expect.equal(#stash, 1)
		end)

		-- Inventário maior que o atual: células a mais com item vão para a primeira livre;
		-- inventário menor é completado com `false`.
		t.test("sanitizeItems adjusts the inventory to the current size", function()
			local c = character()
			c.inventory = { false, item("a", "ShortBlade") }
			c.inventory[Constants.INVENTORY_SIZE + 5] = item("far", "Bandana")
			SaveSchema.sanitizeItems(c, {})
			expect.equal(#c.inventory, Constants.INVENTORY_SIZE)
			expect.equal(c.inventory[2].uid, "a")
			expect.equal(c.inventory[1].uid, "far")
			expect.equal(c.inventory[Constants.INVENTORY_SIZE], false)
		end)

		-- Slot de equipamento desconhecido (slot removido dos dados): o item volta ao inventário.
		t.test("sanitizeItems moves an item from an unknown slot to the inventory", function()
			local c = character()
			c.equipment.Amulet = item("a", "Bandana")
			SaveSchema.sanitizeItems(c, {})
			expect.equal(c.equipment.Amulet, nil)
			expect.equal(c.inventory[1].uid, "a")
		end)

		-- Os campos opcionais do futuro (§3) sobrevivem; com tipo errado são descartados.
		t.test("sanitizeItems keeps valid optional fields and drops invalid ones", function()
			local c = character()
			local good = item("a", "ShortBlade")
			good.uniqueId = "u"
			good.appearanceId = "ap"
			good.legendaryPotential = 3
			local bad = item("b", "ShortBlade")
			bad.uniqueId = 5
			bad.appearanceId = {}
			c.inventory[1] = good
			c.inventory[2] = bad
			SaveSchema.sanitizeItems(c, {})
			expect.equal(c.inventory[1].uniqueId, "u")
			expect.equal(c.inventory[1].appearanceId, "ap")
			expect.equal(c.inventory[1].legendaryPotential, 3)
			expect.equal(c.inventory[2].uniqueId, nil)
			expect.equal(c.inventory[2].appearanceId, nil)
		end)
	end)
end
