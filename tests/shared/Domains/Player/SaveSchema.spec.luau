--!strict
-- Save: modelo, migração 0→1, personagem ativo por realm e limpeza contra os dados atuais.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
end
