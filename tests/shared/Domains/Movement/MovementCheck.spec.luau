--!strict
-- Checagem de deslocamento do servidor: andar normal passa, teleporte não, rolamento tem folga.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Movement = ReplicatedStorage.Shared.Domains.Movement
local MovementCheck = require(Movement.MovementCheck)
local DodgeRules = require(Movement.DodgeRules)

-- Valores fixos do teste: independem do balanceamento em Data/.
local CFG = { interval = 0.5, speedTolerance = 1.5, slack = 2 }
local DODGE = { duration = 0.4, distance = 14, cooldown = 0.75, perfectWindow = 0.2, latencyGrace = 0.1 }
local SPEED = 16

return function(t: any)
	local expect = t.expect

	t.describe("allowedDistance", function()
		-- andar × tolerância + folga; rolamento soma a distância dele.
		t.test("walking times tolerance plus slack, plus a roll when rolled", function()
			expect.equal(MovementCheck.allowedDistance(0.5, SPEED, false, CFG, DODGE), 16 * 0.5 * 1.5 + 2)
			expect.equal(MovementCheck.allowedDistance(0.5, SPEED, true, CFG, DODGE), 16 * 0.5 * 1.5 + 2 + 14)
		end)

		-- dt zero ou negativo e velocidade negativa não viram distância negativa.
		t.test("zero or negative dt and speed only leave the slack", function()
			expect.equal(MovementCheck.allowedDistance(0, SPEED, false, CFG, DODGE), 2)
			expect.equal(MovementCheck.allowedDistance(-1, SPEED, false, CFG, DODGE), 2)
			expect.equal(MovementCheck.allowedDistance(0.5, -10, false, CFG, DODGE), 2)
		end)
	end)

	t.describe("isValid", function()
		local origin = Vector3.zero

		-- Exatamente no limite passa; um pouco além, não.
		t.test("the exact limit is valid, just beyond is not", function()
			local limit = 16 * 0.5 * 1.5 + 2
			expect.truthy(MovementCheck.isValid(origin, Vector3.new(limit, 0, 0), 0.5, SPEED, false, CFG, DODGE))
			expect.falsy(MovementCheck.isValid(origin, Vector3.new(limit + 0.01, 0, 0), 0.5, SPEED, false, CFG, DODGE))
		end)

		-- Teleporte longe é pego; com rolamento, um rolamento a mais é aceito.
		t.test("a teleport is caught and a roll adds exactly its distance", function()
			expect.falsy(MovementCheck.isValid(origin, Vector3.new(0, 0, 40), 0.5, SPEED, false, CFG, DODGE))
			expect.truthy(MovementCheck.isValid(origin, Vector3.new(0, 0, 24), 0.5, SPEED, true, CFG, DODGE))
			expect.falsy(MovementCheck.isValid(origin, Vector3.new(0, 0, 40), 0.5, SPEED, true, CFG, DODGE))
		end)

		-- Só o plano XZ conta: cair de um penhasco não é teleporte.
		t.test("height is ignored", function()
			expect.truthy(MovementCheck.isValid(origin, Vector3.new(0, -200, 0), 0.5, SPEED, false, CFG, DODGE))
		end)
	end)

	t.describe("rolledDuring", function()
		-- Sem rolamento nunca.
		t.test("never rolled means false", function()
			expect.falsy(MovementCheck.rolledDuring(DodgeRules.newState(), 0, 10, DODGE))
		end)

		-- Rolamento dentro do intervalo, cruzando o início, ou logo depois (latência) conta.
		t.test("a roll inside, overlapping the start, or within latency grace counts", function()
			local state = DodgeRules.newState()
			DodgeRules.start(state, 10.2)
			expect.truthy(MovementCheck.rolledDuring(state, 10, 10.5, DODGE))
			DodgeRules.start(state, 9.7) -- termina em 10.1, cruza o início
			expect.truthy(MovementCheck.rolledDuring(state, 10, 10.5, DODGE))
			DodgeRules.start(state, 10.55) -- servidor soube um pouco depois do fim do intervalo
			expect.truthy(MovementCheck.rolledDuring(state, 10, 10.5, DODGE))
		end)

		-- Rolamento que acabou bem antes, ou começou bem depois, não conta.
		t.test("a roll well before or well after does not count", function()
			local state = DodgeRules.newState()
			DodgeRules.start(state, 9) -- acabou em 9.4 (+0.1 de folga) < 10
			expect.falsy(MovementCheck.rolledDuring(state, 10, 10.5, DODGE))
			DodgeRules.start(state, 11) -- depois de 10.5 + 0.1
			expect.falsy(MovementCheck.rolledDuring(state, 10, 10.5, DODGE))
		end)
	end)
end
