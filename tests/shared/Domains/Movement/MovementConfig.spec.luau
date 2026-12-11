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

	-- Rolamento contra obstáculos: força finita (infinita arremessava o personagem), mas que chega à
	-- velocidade do rolamento numa fração pequena dele; a margem não come o rolamento.
	t.test("roll collision has a finite force that still reaches roll speed quickly", function()
		local collision = MovementConfig.RollCollision
		expect.truthy(collision.maxAcceleration < math.huge)
		local timeToSpeed = dodge.distance / dodge.duration / collision.maxAcceleration
		expect.truthy(timeToSpeed > 0 and timeToSpeed <= dodge.duration * 0.1)
		expect.truthy(collision.margin > 0 and collision.margin <= 1)
		expect.truthy(collision.walkableNormalY > 0 and collision.walkableNormalY < 1)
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

	-- Pose do jogador (PlayerPose): valores positivos e tolerância que cobre o rolamento (senão a
	-- pose de um rolamento honesto seria recusada como implausível).
	t.test("pose values are positive and cover the roll speed", function()
		local pose = MovementConfig.Pose
		expect.truthy(pose.interval > 0)
		expect.truthy(pose.slack >= 0)
		expect.truthy(pose.resetGap > 0)
		expect.truthy(pose.maxLag > 0)
		expect.truthy(pose.replicaDelay > 0 and pose.replicaDelay <= pose.maxLag)
		expect.truthy(pose.maxSpeed >= dodge.distance / dodge.duration)
		expect.truthy(pose.maxSpeed >= MovementConfig.WALK_SPEED * MovementConfig.Validation.speedTolerance)
	end)

	-- Poucas poses por segundo não bastam para interpolar a posição na hora do golpe.
	t.test("pose interval is at most the AI tick of the monsters", function()
		expect.truthy(MovementConfig.Pose.interval <= 0.1)
	end)

	-- A mira pela pose aguenta pelo menos uma pose perdida e não confia numa pose mais velha que a
	-- própria réplica do personagem no servidor (aí a réplica já é melhor).
	t.test("aim freshness survives a lost pose and stays below the replica lag", function()
		local pose = MovementConfig.Pose
		expect.truthy(pose.aimFreshness >= 2 * pose.interval)
		expect.truthy(pose.aimFreshness <= pose.replicaDelay + pose.interval)
	end)
end
