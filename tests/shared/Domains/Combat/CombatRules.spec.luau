--!strict
-- Regras de combate: aplicar dano, morte, times, fração de vida.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatRules = require(ReplicatedStorage.Shared.Domains.Combat.CombatRules)

return function(t: any)
	local expect = t.expect

	-- Dano reduz a vida; não mata se sobrar vida.
	t.test("damage reduces health without killing", function()
		local health, died = CombatRules.applyDamage(100, 30)
		expect.equal(health, 70)
		expect.falsy(died)
	end)

	-- Golpe exato e golpe excessivo matam, vida nunca negativa.
	t.test("exact and overkill hits kill and health never goes negative", function()
		local exact, diedExact = CombatRules.applyDamage(30, 30)
		local over, diedOver = CombatRules.applyDamage(30, 999)
		expect.equal(exact, 0)
		expect.truthy(diedExact)
		expect.equal(over, 0)
		expect.truthy(diedOver)
	end)

	-- Quem já está morto não "morre de novo".
	t.test("an already dead target does not die again", function()
		local health, died = CombatRules.applyDamage(0, 10)
		expect.equal(health, 0)
		expect.falsy(died)
	end)

	-- Dano negativo não cura.
	t.test("negative damage never heals", function()
		expect.equal((CombatRules.applyDamage(50, -20)), 50)
	end)

	-- Sem PvP, sem fogo amigo.
	t.test("only different teams can hit each other", function()
		expect.truthy(CombatRules.canHit("Players", "Monsters"))
		expect.truthy(CombatRules.canHit("Monsters", "Players"))
		expect.falsy(CombatRules.canHit("Players", "Players"))
		expect.falsy(CombatRules.canHit("Monsters", "Monsters"))
	end)

	-- Fração limitada a 0..1 e segura com max 0.
	t.test("healthFraction clamps and handles max 0", function()
		expect.equal(CombatRules.healthFraction(50, 100), 0.5)
		expect.equal(CombatRules.healthFraction(150, 100), 1)
		expect.equal(CombatRules.healthFraction(-5, 100), 0)
		expect.equal(CombatRules.healthFraction(10, 0), 0)
	end)
end
