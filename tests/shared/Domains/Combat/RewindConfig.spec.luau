--!strict
-- Invariantes dos dados do rewind.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)
local MovementConfig = require(ReplicatedStorage.Shared.Domains.Movement.Data.MovementConfig)

return function(t: any)
	local expect = t.expect

	t.test("the rewind cap is positive and covers a 200 ms ping plus the render buffer", function()
		expect.truthy(RewindConfig.MAX_REWIND > 0)
		expect.truthy(RewindConfig.MAX_REWIND >= 0.2 + MonsterConfig.MIN_BUFFER)
	end)

	-- Idade de um instante do cliente = ida e volta + buffer de desenho (+ até um intervalo da pose).
	-- Com 250 ms de ida e volta o jogador honesto fica dentro do recuo mesmo com o buffer no teto
	-- (rede com muito jitter); com 300 ms, com o buffer típico (envio + tick da IA, sem jitter).
	t.test("the rewind cap covers 250 ms round trip at the max buffer and 300 ms at a typical one", function()
		expect.truthy(RewindConfig.MAX_REWIND >= 0.25 + MonsterConfig.MAX_BUFFER)
		local typicalBuffer = MonsterConfig.SNAPSHOT_INTERVAL + MonsterConfig.AI_TICK
		expect.truthy(RewindConfig.MAX_REWIND >= 0.3 + typicalBuffer + MovementConfig.Pose.interval)
	end)

	t.test("the monster history spans at least twice the maximum rewind", function()
		local span = (RewindConfig.HISTORY_CAPACITY - 1) * MonsterConfig.AI_TICK
		expect.truthy(span >= 2 * RewindConfig.MAX_REWIND)
	end)

	-- A espera do julgamento cobre ida e volta + buffer (o recuo máximo): senão o golpe de um
	-- jogador honesto cairia na posição do servidor antes de a pose dele chegar.
	t.test("the judge timeout covers the maximum rewind", function()
		expect.truthy(RewindConfig.JUDGE_TIMEOUT >= RewindConfig.MAX_REWIND)
	end)

	-- Pose mais velha que MAX_REWIND é recusada: esperar muito além disso só atrasa o dano de quem
	-- não manda pose (cliente lento ou adulterado). Folga de um intervalo da pose.
	t.test("the judge timeout does not wait much past the maximum rewind", function()
		expect.truthy(RewindConfig.JUDGE_TIMEOUT <= RewindConfig.MAX_REWIND + MovementConfig.Pose.interval)
	end)

	-- O filtro grosso por posição do servidor precisa cobrir quanto um jogador anda no recuo.
	t.test("the candidate margin covers the distance walked during the rewind", function()
		expect.truthy(RewindConfig.CANDIDATE_MARGIN >= MovementConfig.Pose.maxSpeed * RewindConfig.MAX_REWIND)
	end)

	t.test("the projectile slice and watch radius are positive", function()
		expect.truthy(RewindConfig.PROJECTILE_MAX_STEP > 0)
		expect.truthy(RewindConfig.PROJECTILE_WATCH_RADIUS > 0)
	end)

	-- A folga de chegada só absorve jitter: positiva e bem menor que o rolamento e a recarga dele.
	t.test("the arrival grace is positive and small next to the roll", function()
		local dodge = MovementConfig.Dodge
		expect.truthy(RewindConfig.ARRIVAL_GRACE > 0)
		expect.truthy(RewindConfig.ARRIVAL_GRACE <= dodge.duration / 2)
		expect.truthy(RewindConfig.ARRIVAL_GRACE < dodge.cooldown / 2)
	end)
end
