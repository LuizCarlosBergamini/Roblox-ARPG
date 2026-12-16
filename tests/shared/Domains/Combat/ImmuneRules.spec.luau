--!strict
-- Aviso "Imune": limite de frequência por par atacante/alvo e invariantes do config.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ImmuneConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.ImmuneConfig)
local ImmuneRules = require(ReplicatedStorage.Shared.Domains.Combat.ImmuneRules)

return function(t: any)
	local expect = t.expect

	t.test("the first block is always announced", function()
		expect.truthy(ImmuneRules.shouldNotify(nil, 0, 0.4))
	end)

	t.test("repeated blocks inside the cooldown are not announced again", function()
		expect.falsy(ImmuneRules.shouldNotify(10, 10, 0.4))
		expect.falsy(ImmuneRules.shouldNotify(10, 10.39, 0.4))
	end)

	-- Limite exato: passou o intervalo, avisa de novo.
	t.test("it announces again exactly at the cooldown", function()
		expect.truthy(ImmuneRules.shouldNotify(10, 10.4, 0.4))
		expect.truthy(ImmuneRules.shouldNotify(10, 99, 0.4))
	end)

	t.test("the configured cooldown is positive", function()
		expect.truthy(ImmuneConfig.NOTIFY_COOLDOWN > 0)
	end)
end
