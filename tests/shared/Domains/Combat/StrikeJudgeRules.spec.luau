--!strict
-- Julgamento de golpe de monstro pelo relógio de quem viu: espera a pose, timeout, projétil e acerto.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StrikeJudgeRules = require(ReplicatedStorage.Shared.Domains.Combat.StrikeJudgeRules)

local TIMEOUT = 0.5

return function(t: any)
	local expect = t.expect

	t.describe("decide", function()
		-- A pose já cobre o instante do golpe: julga pelo histórico, mesmo sem esperar nada.
		t.test("uses the history once the newest pose covers the strike", function()
			expect.equal(StrikeJudgeRules.decide(10.2, 10, 20, 20, TIMEOUT), "UseHistory")
		end)

		-- Borda: pose exatamente em T já cobre.
		t.test("a pose exactly at the strike time covers it", function()
			expect.equal(StrikeJudgeRules.decide(10, 10, 20, 20, TIMEOUT), "UseHistory")
		end)

		-- Pose ainda antes de T: espera.
		t.test("waits while the newest pose is before the strike", function()
			expect.equal(StrikeJudgeRules.decide(9.9, 10, 20, 20.2, TIMEOUT), "Wait")
		end)

		-- Nenhuma pose (cliente sem monstros desenhados): espera e depois cai na posição do servidor.
		t.test("waits without any pose, then falls back to the server position", function()
			expect.equal(StrikeJudgeRules.decide(nil, 10, 20, 20.49, TIMEOUT), "Wait")
			expect.equal(StrikeJudgeRules.decide(nil, 10, 20, 20.5, TIMEOUT), "UseServer")
		end)

		-- Pose que nunca alcança T (cliente lento ou adulterado): no timeout, usa o servidor.
		t.test("a pose that never reaches the strike times out to the server position", function()
			expect.equal(StrikeJudgeRules.decide(9, 10, 20, 21, TIMEOUT), "UseServer")
		end)

		-- Uma pose que cobre T vence o timeout (mesmo se a checagem só roda depois dele).
		t.test("a covering pose beats the timeout", function()
			expect.equal(StrikeJudgeRules.decide(10.1, 10, 20, 25, TIMEOUT), "UseHistory")
		end)
	end)

	t.describe("simLimit", function()
		-- Sem jogadores ameaçados: simula até agora.
		t.test("without watched players the projectile runs up to now", function()
			expect.equal(StrikeJudgeRules.simLimit({}, 100, TIMEOUT), 100)
		end)

		-- Espera o jogador mais atrasado.
		t.test("waits for the most behind player", function()
			expect.near(StrikeJudgeRules.simLimit({ 99.9, 99.7, 99.95 }, 100, TIMEOUT), 99.7)
		end)

		-- Nunca atrás do timeout, mesmo com pose velha ou ausente (-inf).
		t.test("never goes further back than the timeout", function()
			expect.near(StrikeJudgeRules.simLimit({ 90 }, 100, TIMEOUT), 99.5)
			expect.near(StrikeJudgeRules.simLimit({ -math.huge }, 100, TIMEOUT), 99.5)
		end)

		-- Nunca no futuro: pose adiantada não empurra a simulação além de agora.
		t.test("never goes beyond now", function()
			expect.equal(StrikeJudgeRules.simLimit({ 105 }, 100, TIMEOUT), 100)
		end)
	end)

	t.describe("shouldLand", function()
		local base = { attackerAlive = true, targetAlive = true, sameTarget = true, inside = true }

		t.test("lands when everything holds", function()
			expect.truthy(StrikeJudgeRules.shouldLand(base))
		end)

		-- Na dúvida, a favor do jogador: qualquer condição falsa derruba o golpe.
		t.test("any false condition cancels the hit", function()
			for _, key in { "attackerAlive", "targetAlive", "sameTarget", "inside" } do
				local check = table.clone(base) :: any
				check[key] = false
				expect.falsy(StrikeJudgeRules.shouldLand(check))
			end
		end)
	end)
end
