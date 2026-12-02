--!strict
-- Checagem de deslocamento do servidor: andar normal passa, teleporte não, rolamento tem folga.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Movement = ReplicatedStorage.Shared.Domains.Movement
local MovementCheck = require(Movement.MovementCheck)
local DodgeRules = require(Movement.DodgeRules)

-- Valores fixos do teste: independem do balanceamento em Data/.
local CFG = { interval = 0.5, speedTolerance = 1.5, slack = 2, teleportGrace = 0.75 }
local DODGE =
	{ duration = 0.4, distance = 14, cooldown = 0.75, perfectWindow = 0.2, latencyGrace = 0.1, collisionGrace = 0.3 }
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
			DodgeRules.start(state, 10.2, DODGE)
			expect.truthy(MovementCheck.rolledDuring(state, 10, 10.5, DODGE))
			DodgeRules.start(state, 9.7, DODGE) -- termina em 10.1, cruza o início
			expect.truthy(MovementCheck.rolledDuring(state, 10, 10.5, DODGE))
			DodgeRules.start(state, 10.55, DODGE) -- servidor soube um pouco depois do fim do intervalo
			expect.truthy(MovementCheck.rolledDuring(state, 10, 10.5, DODGE))
		end)

		-- Rolamento que acabou bem antes, ou começou bem depois, não conta.
		t.test("a roll well before or well after does not count", function()
			local state = DodgeRules.newState()
			DodgeRules.start(state, 9, DODGE) -- acabou em 9.4 (+0.1 de folga) < 10
			expect.falsy(MovementCheck.rolledDuring(state, 10, 10.5, DODGE))
			DodgeRules.start(state, 11, DODGE) -- depois de 10.5 + 0.1
			expect.falsy(MovementCheck.rolledDuring(state, 10, 10.5, DODGE))
		end)
	end)
	-- Bug: o Passo Relâmpago move o personagem no servidor, mas o cliente (dono da física) ainda
	-- mandava a posição de antes; a checagem via "voltar" como teleporte e desfazia o golpe.
	t.describe("server teleport grace", function()
		local from = Vector3.new(0, 0, 0)
		local destination = Vector3.new(25, 0, 0)
		local teleport = { from = from, at = 10 }

		t.test("stale position near the origin is accepted right after the teleport", function()
			local origins = MovementCheck.origins(destination, teleport, 10.2, CFG)
			expect.truthy(MovementCheck.isValidFromAny(origins, from, 0.5, SPEED, false, CFG, DODGE))
			expect.truthy(MovementCheck.isValidFromAny(origins, destination, 0.5, SPEED, false, CFG, DODGE))
		end)

		t.test("grace window edges are inclusive and end after teleportGrace", function()
			expect.truthy(MovementCheck.inTeleportGrace(teleport, 10, CFG))
			expect.truthy(MovementCheck.inTeleportGrace(teleport, 10.75, CFG))
			expect.falsy(MovementCheck.inTeleportGrace(teleport, 10.76, CFG))
			expect.falsy(MovementCheck.inTeleportGrace(teleport, 9.9, CFG))
			expect.falsy(MovementCheck.inTeleportGrace(nil, 10, CFG))
		end)

		t.test("after the window only the last valid position counts", function()
			local origins = MovementCheck.origins(destination, teleport, 11, CFG)
			expect.equal(#origins, 1)
			expect.falsy(MovementCheck.isValidFromAny(origins, from, 0.5, SPEED, false, CFG, DODGE))
		end)

		t.test("a jump far from both origins is still rejected during the window", function()
			local origins = MovementCheck.origins(destination, teleport, 10.2, CFG)
			local elsewhere = Vector3.new(0, 0, 60)
			expect.falsy(MovementCheck.isValidFromAny(origins, elsewhere, 0.5, SPEED, false, CFG, DODGE))
		end)

		t.test("no origins means nothing is valid", function()
			expect.falsy(MovementCheck.isValidFromAny({}, from, 0.5, SPEED, false, CFG, DODGE))
		end)
	end)
end
