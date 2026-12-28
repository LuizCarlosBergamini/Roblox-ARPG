--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Domains = ReplicatedStorage.Shared.Domains
local AnimationRules = require(Domains.Techniques.AnimationRules)
local TechniqueAnimations = require(Domains.Techniques.Data.TechniqueAnimations)
local Techniques = require(Domains.Techniques.Data.Techniques)

return function(t: any)
	local expect = t.expect

	t.describe("variants", function()
		t.test("alternate and wrap around", function()
			expect.equal(AnimationRules.pickVariant(nil, 2), 1)
			expect.equal(AnimationRules.pickVariant(1, 2), 2)
			expect.equal(AnimationRules.pickVariant(2, 2), 1)
			expect.equal(AnimationRules.pickVariant(1, 1), 1)
			expect.equal(AnimationRules.pickVariant(7, 2), 2) -- lista encurtada: continua válida
			expect.equal(AnimationRules.pickVariant(1, 0), 0)
		end)
	end)

	t.describe("playback speed", function()
		t.test("is normal while the clip fits the cooldown", function()
			expect.equal(AnimationRules.playbackSpeed(0.4, 0.45), 1)
			expect.equal(AnimationRules.playbackSpeed(0.4, 0.4), 1)
			expect.equal(AnimationRules.playbackSpeed(0.7, 12), 1) -- nunca mais lento
		end)
		t.test("rises with attack speed, up to the cap", function()
			expect.near(AnimationRules.playbackSpeed(0.4, 0.2), 2, 1e-6)
			expect.equal(AnimationRules.playbackSpeed(0.4, 0.01), AnimationRules.MAX_SPEED)
		end)
		t.test("survives a zero or negative cooldown and an unloaded clip", function()
			expect.equal(AnimationRules.playbackSpeed(0.4, 0), 1)
			expect.equal(AnimationRules.playbackSpeed(0.4, -1), 1)
			expect.equal(AnimationRules.playbackSpeed(0, 0.45), 1)
		end)
	end)

	t.describe("legs layer", function()
		t.test("plays only when standing still on the ground", function()
			expect.truthy(AnimationRules.legsLayerPlays(0, 0, true))
			expect.truthy(AnimationRules.legsLayerPlays(AnimationRules.STILL_SPEED, 0, true))
			expect.falsy(AnimationRules.legsLayerPlays(AnimationRules.STILL_SPEED + 0.01, 0, true))
			expect.falsy(AnimationRules.legsLayerPlays(16, 1, true))
			expect.falsy(AnimationRules.legsLayerPlays(0, 1, true)) -- andando contra a parede
			expect.falsy(AnimationRules.legsLayerPlays(0, 0, false))
		end)
	end)

	t.describe("hand over to the next clip", function()
		t.test("happens just before the end, or when the clip already ended", function()
			expect.falsy(AnimationRules.handsOver(0.25, 0.1, true))
			expect.truthy(AnimationRules.handsOver(0.25, 0.25 - AnimationRules.HAND_OVER, true))
			expect.truthy(AnimationRules.handsOver(0.25, 0, false))
		end)
		-- Bug: a duração vale 0 até o clipe carregar, e a primeira carga pulava direto para o laço.
		t.test("waits while the clip is still loading", function()
			expect.falsy(AnimationRules.handsOver(0, 0, true))
		end)
	end)

	t.describe("hold (hitstop)", function()
		t.test("waits for the hit pose, holds on it, and is dropped in the recovery", function()
			local length = 0.5
			local recovery = length * AnimationRules.RECOVERY
			expect.equal(AnimationRules.holdPhase(length, 0), "Wait")
			expect.equal(AnimationRules.holdPhase(length, AnimationRules.HIT_POSE - 0.001), "Wait")
			expect.equal(AnimationRules.holdPhase(length, AnimationRules.HIT_POSE), "Hold")
			expect.equal(AnimationRules.holdPhase(length, recovery), "Hold")
			expect.equal(AnimationRules.holdPhase(length, recovery + 0.001), "Late")
		end)
		t.test("waits while the clip is still loading", function()
			expect.equal(AnimationRules.holdPhase(0, 0), "Wait")
			expect.equal(AnimationRules.holdPhase(0, 0.3), "Wait")
		end)
		-- O clipe mais curto que golpeia (SlashA/B, 0,37 s) ainda tem espaço para a congelada.
		t.test("the shortest strike clip has room for the hold", function()
			expect.truthy(0.37 * AnimationRules.RECOVERY - AnimationRules.HIT_POSE >= 0.1)
		end)
	end)

	t.describe("data", function()
		t.test("every technique has its clips and no unknown technique is listed", function()
			for id, def in Techniques do
				local clips = TechniqueAnimations[id]
				if not clips then
					error(`{id}: sem clipes em TechniqueAnimations`)
				end
				expect.truthy(#clips.cast > 0)
				expect.equal(clips.chargeStart ~= nil, def.castType == "Charge")
				expect.equal(clips.chargeLoop ~= nil, def.castType == "Charge")
				expect.equal(clips.strike ~= nil, def.effect.kind == "FlickerStrike")
			end
			for id in TechniqueAnimations do
				expect.truthy(Techniques[id])
			end
		end)
		t.test("clip names are unique per technique; an unknown one has none", function()
			for id in TechniqueAnimations do
				local seen: { [string]: boolean } = {}
				for _, name in AnimationRules.clipNames(id) do
					expect.falsy(seen[name])
					seen[name] = true
				end
			end
			expect.equal(#AnimationRules.clipNames("CelestialCannon"), 3)
			expect.equal(#AnimationRules.clipNames("Nope"), 0)
		end)
	end)
end
