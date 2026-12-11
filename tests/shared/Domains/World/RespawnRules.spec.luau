--!strict
-- Opções da tela de morte, validação da escolha e ativação de checkpoint.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RespawnRules = require(ReplicatedStorage.Shared.Domains.World.RespawnRules)

return function(t: any)
	local expect = t.expect

	t.describe("options", function()
		t.test("outside a boss fight only the checkpoint is offered", function()
			expect.deepEqual(RespawnRules.options(false), { "Checkpoint" })
		end)

		t.test("dying in the boss fight also offers the arena entrance", function()
			expect.deepEqual(RespawnRules.options(true), { "Checkpoint", "ArenaEntrance" })
		end)

		-- Toda opção oferecida é conhecida.
		t.test("every offered option is a known option", function()
			for _, option in RespawnRules.options(true) do
				expect.truthy(table.find(RespawnRules.OPTIONS, option))
			end
		end)
	end)

	t.describe("accept", function()
		t.test("accepts only an offered option", function()
			local offered = RespawnRules.options(false)
			expect.equal(RespawnRules.accept(offered, "Checkpoint"), "Checkpoint")
			expect.equal(RespawnRules.accept(offered, "ArenaEntrance"), nil)
			expect.equal(RespawnRules.accept(offered, "Town"), nil)
			expect.equal(RespawnRules.accept(offered, ""), nil)
			expect.equal(RespawnRules.accept(RespawnRules.options(true), "ArenaEntrance"), "ArenaEntrance")
		end)

		-- Sem tela de morte aberta (vivo ou já escolheu): nada é aceito.
		t.test("nothing is accepted without a pending death", function()
			expect.equal(RespawnRules.accept(nil, "Checkpoint"), nil)
			expect.equal(RespawnRules.accept({}, "Checkpoint"), nil)
		end)
	end)

	-- Bug: uma falha ao carregar o personagem deixava o jogador morto e sem tela de morte.
	t.describe("retryDelay", function()
		t.test("doubles after each failure up to the cap", function()
			expect.equal(RespawnRules.retryDelay(1), 1)
			expect.equal(RespawnRules.retryDelay(2), 2)
			expect.equal(RespawnRules.retryDelay(3), 4)
			expect.equal(RespawnRules.retryDelay(4), RespawnRules.RETRY_MAX)
			expect.equal(RespawnRules.retryDelay(5000), RespawnRules.RETRY_MAX)
		end)

		t.test("zero or negative failures still wait the base delay", function()
			expect.equal(RespawnRules.retryDelay(0), RespawnRules.RETRY_BASE)
			expect.equal(RespawnRules.retryDelay(-3), RespawnRules.RETRY_BASE)
		end)
	end)

	t.describe("checkpointAt", function()
		local CHECKPOINTS: { RespawnRules.Checkpoint } = {
			{ id = "B", position = Vector3.new(0, 0, 0) },
			{ id = "A", position = Vector3.new(20, 0, 0) },
		}

		-- Borda do raio conta; um pouco além, não. Altura não importa.
		t.test("the radius edge activates, just beyond does not", function()
			expect.equal(RespawnRules.checkpointAt(Vector3.new(0, 50, 8), CHECKPOINTS, 8), "B")
			expect.equal(RespawnRules.checkpointAt(Vector3.new(0, 0, 8.01), CHECKPOINTS, 8), nil)
		end)

		t.test("the nearest checkpoint in range wins", function()
			expect.equal(RespawnRules.checkpointAt(Vector3.new(12, 0, 0), CHECKPOINTS, 15), "A")
			expect.equal(RespawnRules.checkpointAt(Vector3.new(8, 0, 0), CHECKPOINTS, 15), "B")
		end)

		-- Empate exato: menor id (determinístico).
		t.test("an exact tie picks the smaller id", function()
			expect.equal(RespawnRules.checkpointAt(Vector3.new(10, 0, 0), CHECKPOINTS, 15), "A")
		end)

		t.test("no checkpoints or zero radius away returns nil", function()
			expect.equal(RespawnRules.checkpointAt(Vector3.zero, {}, 100), nil)
			expect.equal(RespawnRules.checkpointAt(Vector3.new(0, 0, 0), CHECKPOINTS, 0), "B")
			expect.equal(RespawnRules.checkpointAt(Vector3.new(1, 0, 0), CHECKPOINTS, 0), nil)
		end)
	end)
end
