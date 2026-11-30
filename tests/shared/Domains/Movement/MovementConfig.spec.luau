--!strict
-- Invariantes dos dados de movimento: protegem contra um ajuste de balanceamento que quebre as regras.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MovementConfig = require(ReplicatedStorage.Shared.Domains.Movement.Data.MovementConfig)

return function(t: any)
	local expect = t.expect
	local dodge = MovementConfig.Dodge

	-- Todos os valores são positivos (o fôlego de colisão pode ser 0 = desligado).
	t.test("all values are positive", function()
		expect.truthy(MovementConfig.WALK_SPEED > 0)
		for key, value in dodge :: any do
			if key ~= "collisionGrace" and value <= 0 then
				error(`Dodge.{key} precisa ser > 0`)
			end
		end
	end)

	-- Fôlego de colisão depois do rolamento: nunca negativo nem infinito.
	t.test("collisionGrace is finite and not negative", function()
		expect.truthy(dodge.collisionGrace >= 0)
		expect.truthy(dodge.collisionGrace < math.huge)
	end)

	-- A janela perfeita cabe dentro do rolamento.
	t.test("perfectWindow fits inside the roll", function()
		expect.truthy(dodge.perfectWindow <= dodge.duration)
	end)

	-- A janela no servidor (com folga) também cabe dentro do rolamento.
	t.test("perfectWindow plus latencyGrace fits inside the roll", function()
		expect.truthy(dodge.perfectWindow + dodge.latencyGrace <= dodge.duration)
	end)

	-- Não dá para começar outro rolamento antes de o atual acabar.
	t.test("cooldown is at least the roll duration", function()
		expect.truthy(dodge.cooldown >= dodge.duration)
	end)

	-- Checagem de deslocamento: valores positivos e tolerância nunca abaixo da velocidade real.
	t.test("validation values are positive and tolerance is at least 1", function()
		local validation = MovementConfig.Validation
		expect.truthy(validation.interval > 0)
		expect.truthy(validation.slack >= 0)
		expect.truthy(validation.speedTolerance >= 1)
		-- Precisa cobrir pelo menos um intervalo da checagem (senão a posição antiga ainda chega
		-- depois da janela), sem virar uma brecha longa.
		expect.truthy(validation.teleportGrace >= validation.interval)
		expect.truthy(validation.teleportGrace <= 2)
	end)
end
