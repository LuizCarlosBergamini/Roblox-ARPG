--!strict
-- Reservas e faixas do peso dos golpes (Attributes de ReplicatedStorage.Config.ImpactFeel).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local ImpactRules = require(ReplicatedStorage.Shared.Domains.Combat.ImpactRules)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local ImpactConfig = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Combat.ImpactConfig)

local FRAME = 1 / 30

return function(t: any)
	local expect = t.expect
	local defaults: ImpactConfig.ImpactConfig = (ImpactConfig.fromAttributes({}))

	-- Escolha do usuário depois de testar: 6 quadros (2 a 3 não se notavam).
	t.test("default hitstop is 6 animation frames and ends before the next impact", function()
		expect.near(defaults.rules.hitstopMin, 6 * FRAME, 0.001)
		expect.near(defaults.rules.hitstopMax, 6 * FRAME, 0.001)
		expect.truthy(defaults.rules.cooldown > defaults.rules.hitstopMax)
		expect.truthy(defaults.rules.fullHit > defaults.rules.bigHit)
	end)

	-- A reserva tem que dizer o que queremos sentir: a esfera pesa no monstro comum; o corte repetido não.
	t.test("with the defaults, the heavy melee hit weighs on a Grunt and the basic slash does not", function()
		local health = Monsters.Grunt.maxHealth
		local function freeze(id: string): number
			return ImpactRules.hitstopSeconds(Techniques[id].baseDamage, health, false, defaults.rules)
		end
		expect.truthy(freeze("SpiralCore") > 0)
		expect.truthy(freeze("FlashStep") > 0)
		expect.equal(freeze("GaleSlash"), 0)
	end)

	t.test("Studio values win, and out-of-range ones are clamped and reported", function()
		local raw: { [string]: any } = {}
		for name, spec in ImpactConfig.SPEC do
			raw[name] = spec.default
		end
		local _, none = ImpactConfig.fromAttributes(raw)
		expect.equal(#none, 0)

		raw.BigHit = 0.5
		raw.HitstopMax = 3
		local config, problems = ImpactConfig.fromAttributes(raw)
		expect.equal(config.rules.bigHit, 0.5)
		expect.equal(config.rules.hitstopMax, 0.2)
		expect.equal(#problems, 1)
	end)

	t.test("a minimum above its maximum is swapped and reported", function()
		local config, problems = ImpactConfig.fromAttributes({
			BigHit = 0.9,
			FullHit = 0.4,
			CritBonus = 0.5,
			HitstopMin = 0.15,
			HitstopMax = 0.05,
			HitstopSpeed = 0,
			Cooldown = 0.35,
			ShakeMin = 1.5,
			ShakeMax = 0.5,
			ShakeDuration = 0.3,
			TouchShakeScale = 0.5,
		})
		expect.equal(#problems, 3)
		expect.equal(config.rules.bigHit, 0.4)
		expect.equal(config.rules.fullHit, 0.9)
		expect.equal(config.rules.hitstopMin, 0.05)
		expect.equal(config.rules.hitstopMax, 0.15)
		expect.equal(config.rules.shakeMin, 0.5)
		expect.equal(config.rules.shakeMax, 1.5)
	end)
end
