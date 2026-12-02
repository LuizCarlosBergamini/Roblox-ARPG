--!strict
-- Regras da pose do jogador: tempo aceito, plausibilidade contra o servidor, reset e taxa.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PoseRules = require(ReplicatedStorage.Shared.Domains.Movement.PoseRules)

-- Config fixa do teste: independe do balanceamento em Data/.
local CFG =
	{ interval = 0.05, maxSpeed = 40, replicaDelay = 0.2, maxLag = 0.25, slack = 3, resetGap = 1, aimFreshness = 0.25 }
local MAX_REWIND = 0.5

return function(t: any)
	local expect = t.expect

	t.describe("resolveTime", function()
		t.test("keeps a time inside the accepted rewind", function()
			expect.near(PoseRules.resolveTime(99.8, 100, MAX_REWIND) :: number, 99.8)
		end)

		-- Bordas: exatamente no limite do recuo vale; um pouco além é rejeitado.
		t.test("accepts the rewind limit and rejects anything older", function()
			expect.near(PoseRules.resolveTime(99.5, 100, MAX_REWIND) :: number, 99.5)
			expect.equal(PoseRules.resolveTime(99.49, 100, MAX_REWIND), nil)
		end)

		-- Futuro: relógio do cliente adiantado alguns ms vale como "agora".
		t.test("clamps the future to now", function()
			expect.equal(PoseRules.resolveTime(100.2, 100, MAX_REWIND), 100)
			expect.equal(PoseRules.resolveTime(100, 100, MAX_REWIND), 100)
		end)

		t.test("rejects NaN and infinities", function()
			expect.equal(PoseRules.resolveTime(0 / 0, 100, MAX_REWIND), nil)
			expect.equal(PoseRules.resolveTime(math.huge, 100, MAX_REWIND), nil)
			expect.equal(PoseRules.resolveTime(-math.huge, 100, MAX_REWIND), nil)
		end)
	end)

	t.describe("plausible", function()
		local server = Vector3.new(10, 3, 10)

		-- Parado no servidor: só a folga da física, por mais velha que seja a pose.
		t.test("a character standing still allows only the slack", function()
			expect.truthy(PoseRules.plausible(server + Vector3.new(3, 0, 0), server, 0.25, 0, CFG))
			expect.falsy(PoseRules.plausible(server + Vector3.new(3.1, 0, 0), server, 0.25, 0, CFG))
			expect.falsy(PoseRules.plausible(server + Vector3.new(3.1, 0, 0), server, 100, 0, CFG))
		end)

		-- Andando, a pose pode estar adiantada à réplica por velocidade × atraso.
		t.test("a moving character allows speed times the lag", function()
			-- 16 st/s × 0.25 s = 4 + 3 de folga.
			expect.truthy(PoseRules.plausible(server + Vector3.new(7, 0, 0), server, 0.25, 16, CFG))
			expect.falsy(PoseRules.plausible(server + Vector3.new(7.1, 0, 0), server, 0.25, 16, CFG))
		end)

		-- Quanto mais velha a pose, mais o personagem pode ter andado desde então (até maxLag).
		t.test("the allowance grows with the age up to maxLag", function()
			expect.near(PoseRules.maxDrift(0.1, 40, CFG), 3 + 4)
			expect.equal(PoseRules.maxDrift(0.25, 40, CFG), 13)
			expect.equal(PoseRules.maxDrift(0.5, 40, CFG), 13)
			expect.equal(PoseRules.maxDrift(100, 40, CFG), 13)
		end)

		-- A velocidade usada também é limitada (nada de pico absurdo abrir a brecha).
		t.test("the speed is capped at maxSpeed", function()
			expect.equal(PoseRules.maxDrift(0.25, 1e6, CFG), 13)
		end)

		-- Idade negativa (relógio doido) nunca aumenta a tolerância.
		t.test("a negative age grants no extra tolerance", function()
			expect.equal(PoseRules.maxDrift(-5, 40, CFG), CFG.slack)
		end)

		-- Adulteração: uma pose longe do personagem (para "esquivar" do golpe) é recusada.
		t.test("a pose far from the character is refused", function()
			expect.falsy(PoseRules.plausible(server + Vector3.new(40, 0, 0), server, 0.1, 16, CFG))
		end)
	end)

	t.describe("lag and speed of the tolerance", function()
		local WIDE = table.clone(CFG)
		WIDE.maxLag = 0.8

		-- O atraso da réplica cresce com a ida e volta medida, com piso e teto.
		t.test("lagBound follows the round trip within the floor and the cap", function()
			expect.near(PoseRules.lagBound(0, WIDE), 0.2, 1e-9)
			expect.near(PoseRules.lagBound(0.3, WIDE), 0.5, 1e-9)
			expect.near(PoseRules.lagBound(5, WIDE), 0.8, 1e-9)
			expect.near(PoseRules.lagBound(-1, WIDE), 0.2, 1e-9)
			expect.near(PoseRules.lagBound(0 / 0, WIDE), 0.8, 1e-9)
		end)

		-- O bug do Network Simulator (150 ms cada lado): andando a 16 studs/s, a pose ficava ~9
		-- studs à frente do servidor e era recusada com atraso fixo de 0,25 s. Com o atraso da ida e
		-- volta, ela passa.
		t.test("a walking pose at 300 ms round trip is accepted", function()
			local server = Vector3.new(0, 3, 0)
			local lag = PoseRules.lagBound(0.3, WIDE)
			expect.truthy(PoseRules.plausible(server + Vector3.new(9.8, 0, 0), server, 0.6, 16, WIDE, lag))
			expect.falsy(PoseRules.plausible(server + Vector3.new(11.1, 0, 0), server, 0.6, 16, WIDE, lag))
		end)

		-- O lag passado nunca passa do teto da config.
		t.test("the lag argument is capped by maxLag", function()
			expect.equal(PoseRules.maxDrift(5, 40, CFG, 3), PoseRules.maxDrift(5, 40, CFG))
		end)

		-- Começando a andar: o servidor ainda vê o personagem parado (pico 0), mas a tolerância
		-- usa pelo menos a velocidade de andar.
		t.test("allowedSpeed never drops below the walk speed", function()
			expect.equal(PoseRules.allowedSpeed(0, 16), 16)
			expect.equal(PoseRules.allowedSpeed(35, 16), 35)
			expect.equal(PoseRules.allowedSpeed(-3, -1), 0)
		end)
	end)

	t.describe("castOrigin", function()
		local WIDE = table.clone(CFG)
		WIDE.maxLag = 0.8
		local server = Vector3.new(0, 3, 0)

		-- Plausível e sem parede: a técnica sai de onde o cliente estava.
		t.test("a plausible claimed origin is used", function()
			local claimed = server + Vector3.new(7, 0, 0)
			local origin, trusted = PoseRules.castOrigin(claimed, server, 16, 0.5, WIDE, false)
			expect.equal(origin, claimed)
			expect.truthy(trusted)
		end)

		-- Borda: exatamente na tolerância (slack + velocidade × atraso) ainda vale; acima, não.
		t.test("the tolerance edge is inclusive", function()
			local edge = 3 + 16 * 0.5
			local _, atEdge = PoseRules.castOrigin(server + Vector3.new(edge, 0, 0), server, 16, 0.5, WIDE, false)
			local _, beyond =
				PoseRules.castOrigin(server + Vector3.new(edge + 0.01, 0, 0), server, 16, 0.5, WIDE, false)
			expect.truthy(atEdge)
			expect.falsy(beyond)
		end)

		-- Longe demais, sem origem, com parede no meio ou inválida: a posição do servidor.
		t.test("falls back to the server position", function()
			local cases: { { claimed: Vector3?, blocked: boolean } } = {
				{ claimed = server + Vector3.new(40, 0, 0), blocked = false },
				{ claimed = nil, blocked = false },
				{ claimed = server + Vector3.new(2, 0, 0), blocked = true },
				{ claimed = Vector3.new(0 / 0, 3, 0), blocked = false },
				{ claimed = Vector3.new(math.huge, 3, 0), blocked = false },
			}
			for _, case in cases do
				local origin, trusted = PoseRules.castOrigin(case.claimed, server, 16, 0.5, WIDE, case.blocked)
				expect.equal(origin, server)
				expect.falsy(trusted)
			end
		end)

		-- O atraso passado nunca passa do teto maxLag da config.
		t.test("the lag is capped by maxLag", function()
			local _, trusted = PoseRules.castOrigin(server + Vector3.new(20, 0, 0), server, 16, 5, CFG, false)
			expect.falsy(trusted) -- 3 + 16 × 0,25 = 7
		end)
	end)

	t.describe("trackSpeed", function()
		t.test("starts empty", function()
			expect.equal(PoseRules.newSpeedPeak().speed, 0)
		end)

		-- O pico sobe na hora e fica por maxLag mesmo que o personagem pare.
		t.test("the peak rises at once and holds for maxLag", function()
			local peak = PoseRules.newSpeedPeak()
			PoseRules.trackSpeed(peak, 16, 10, CFG)
			PoseRules.trackSpeed(peak, 0, 10.2, CFG)
			expect.equal(peak.speed, 16)
			PoseRules.trackSpeed(peak, 0, 10.25, CFG)
			expect.equal(peak.speed, 16)
		end)

		-- Passado maxLag sem superar, o pico cai para a velocidade atual.
		t.test("the peak drops after maxLag without being exceeded", function()
			local peak = PoseRules.newSpeedPeak()
			PoseRules.trackSpeed(peak, 16, 10, CFG)
			PoseRules.trackSpeed(peak, 2, 10.26, CFG)
			expect.equal(peak.speed, 2)
		end)

		-- Uma velocidade maior renova o pico e o prazo.
		t.test("a higher speed renews the peak", function()
			local peak = PoseRules.newSpeedPeak()
			PoseRules.trackSpeed(peak, 10, 10, CFG)
			PoseRules.trackSpeed(peak, 35, 10.2, CFG)
			PoseRules.trackSpeed(peak, 0, 10.4, CFG)
			expect.equal(peak.speed, 35)
		end)

		-- Valores absurdos (física quebrada) ficam presos em maxSpeed; negativos viram 0.
		t.test("clamps absurd speeds and ignores negatives", function()
			local peak = PoseRules.newSpeedPeak()
			PoseRules.trackSpeed(peak, 1e9, 1, CFG)
			expect.equal(peak.speed, CFG.maxSpeed)
			local other = PoseRules.newSpeedPeak()
			PoseRules.trackSpeed(other, -5, 1, CFG)
			expect.equal(other.speed, 0)
		end)
	end)

	t.describe("needsReset", function()
		t.test("never resets an empty history", function()
			expect.falsy(PoseRules.needsReset(nil, 5, CFG))
		end)

		t.test("resets only when the clock went back by more than the gap", function()
			expect.falsy(PoseRules.needsReset(100, 99.5, CFG))
			expect.falsy(PoseRules.needsReset(100, 99, CFG))
			expect.truthy(PoseRules.needsReset(100, 98.9, CFG))
		end)
	end)

	t.describe("aimPosition", function()
		local server = Vector3.new(0, 3, 0)
		local pose = Vector3.new(6, 3, 2)

		-- Pose que chegou há pouco: o monstro mira nela (mais nova que a réplica do servidor).
		t.test("a fresh pose is used", function()
			expect.equal(PoseRules.aimPosition(pose, 10, server, 10.1, CFG), pose)
			expect.equal(PoseRules.aimPosition(pose, 10, server, 10, CFG), pose)
		end)

		-- Borda incluída: chegou exatamente há aimFreshness ainda vale; depois, a do servidor.
		t.test("the freshness edge is inclusive", function()
			expect.equal(PoseRules.aimPosition(pose, 10, server, 10.25, CFG), pose)
			expect.equal(PoseRules.aimPosition(pose, 10, server, 10.26, CFG), server)
		end)

		-- Sem pose (nunca mandou, personagem novo, teleporte do servidor) ou chegada "no futuro"
		-- (relógio inconsistente): a posição do servidor.
		t.test("falls back to the server position", function()
			expect.equal(PoseRules.aimPosition(nil, nil, server, 10, CFG), server)
			expect.equal(PoseRules.aimPosition(pose, nil, server, 10, CFG), server)
			expect.equal(PoseRules.aimPosition(nil, 10, server, 10, CFG), server)
			expect.equal(PoseRules.aimPosition(pose, 10.5, server, 10, CFG), server)
		end)
	end)

	t.describe("tooSoon", function()
		t.test("the first pose is never too soon", function()
			expect.falsy(PoseRules.tooSoon(nil, 1, CFG))
		end)

		-- Mais rápido que metade do intervalo é descartado (limita a ~40 Hz).
		t.test("drops poses closer than half the interval", function()
			expect.truthy(PoseRules.tooSoon(10, 10.02, CFG))
			expect.falsy(PoseRules.tooSoon(10, 10.025, CFG))
			expect.falsy(PoseRules.tooSoon(10, 10.05, CFG))
		end)
	end)
end
