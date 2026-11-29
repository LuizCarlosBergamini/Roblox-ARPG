--!strict
-- Velocidade de andar: multiplicadores por fonte se multiplicam e nunca ficam negativos.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SpeedRules = require(ReplicatedStorage.Shared.Domains.Movement.SpeedRules)

return function(t: any)
	local expect = t.expect

	-- Sem fontes, velocidade base.
	t.test("no multipliers keeps the base speed", function()
		expect.equal(SpeedRules.walkSpeed(16, {}), 16)
	end)

	-- Fontes se multiplicam.
	t.test("multipliers from several sources multiply", function()
		expect.near(SpeedRules.walkSpeed(16, { charge = 0.5, chill = 0.5 }), 4)
	end)

	-- Negativo vira zero (nunca anda para trás).
	t.test("negative values clamp to zero", function()
		expect.equal(SpeedRules.walkSpeed(16, { bad = -2 }), 0)
		expect.equal(SpeedRules.walkSpeed(-5, {}), 0)
	end)
end
