--!strict
-- Invariantes das constantes globais (CLAUDE.md §10).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)

local EXPECTED_TAGS = {
	"Projectile",
	"Area",
	"Melee",
	"Energy",
	"Minion",
	"Duration",
	"Channelled",
	"Beam",
	"Movement",
	"Buff",
	"Defense",
	"Conversion",
	"Transformation",
	"Zone",
	"Attack",
}
local EXPECTED_DAMAGE_TYPES = { "Physical", "Fire", "Ice", "Lightning", "Shadow" }

return function(t: any)
	local expect = t.expect

	local function hasNoDuplicates(list: { string }): boolean
		local seen = {}
		for _, value in list do
			if seen[value] then
				return false
			end
			seen[value] = true
		end
		return true
	end

	-- As 15 tags do §10 existem, sem duplicatas.
	t.test("TAGS has exactly the 15 tags from the design", function()
		expect.equal(#Constants.TAGS, #EXPECTED_TAGS)
		for _, tag in EXPECTED_TAGS do
			expect.truthy(table.find(Constants.TAGS, tag :: any))
		end
		expect.truthy(hasNoDuplicates(Constants.TAGS :: any))
	end)

	-- Os 5 tipos de dano existem, sem duplicatas.
	t.test("DAMAGE_TYPES has exactly the 5 damage types", function()
		expect.equal(#Constants.DAMAGE_TYPES, #EXPECTED_DAMAGE_TYPES)
		for _, damageType in EXPECTED_DAMAGE_TYPES do
			expect.truthy(table.find(Constants.DAMAGE_TYPES, damageType :: any))
		end
		expect.truthy(hasNoDuplicates(Constants.DAMAGE_TYPES :: any))
	end)

	-- Constantes de crítico e mitigação em faixas válidas.
	t.test("crit and mitigation constants are in valid ranges", function()
		expect.truthy(Constants.BASE_CRIT_CHANCE >= 0 and Constants.BASE_CRIT_CHANCE <= 1)
		expect.truthy(Constants.BASE_CRIT_MULTIPLIER >= 1)
		expect.truthy(Constants.MITIGATION_CAP > 0 and Constants.MITIGATION_CAP < 1)
	end)

	-- Nível máximo do escopo completo.
	t.test("MAX_LEVEL is 100", function()
		expect.equal(Constants.MAX_LEVEL, 100)
	end)

	-- O raio de replicação visual cobre com folga tudo que a câmera mostra (zoom máximo ~100 studs).
	t.test("VFX replication radius comfortably covers the camera view", function()
		expect.truthy(Constants.VFX_REPLICATION_RADIUS >= 150)
	end)

	-- Defesa e sustento em faixas válidas (decisões Q11/Q12 do plano dos dias 9–10).
	t.test("defense and sustain constants are in valid ranges", function()
		expect.truthy(Constants.ARMOR_K > 0)
		expect.equal(Constants.RESISTANCE_CAP, 0.75)
		expect.truthy(Constants.RESISTANCE_CAP <= Constants.MITIGATION_CAP)
		expect.equal(Constants.LEECH_CAP_PER_SEC, 0.1)
		expect.truthy(Constants.LEECH_WINDOW > 0)
		expect.truthy(Constants.HEALTH_REGEN_INTERVAL > 0 and Constants.HEALTH_REGEN_INTERVAL <= 1)
		expect.truthy(Constants.MOVE_SPEED_CAP >= 1)
	end)
end
