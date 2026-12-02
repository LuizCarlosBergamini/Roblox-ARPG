--!strict
-- Invariantes dos dados do rewind.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)

return function(t: any)
	local expect = t.expect

	t.test("the rewind cap is positive and covers a 200 ms ping plus the render buffer", function()
		expect.truthy(RewindConfig.MAX_REWIND > 0)
		expect.truthy(RewindConfig.MAX_REWIND >= 0.2 + MonsterConfig.MIN_BUFFER)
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

	-- O filtro grosso por posição do servidor precisa cobrir quanto um jogador anda no recuo.
	t.test("the candidate margin covers the distance walked during the rewind", function()
		local MovementConfig = require(ReplicatedStorage.Shared.Domains.Movement.Data.MovementConfig)
		expect.truthy(RewindConfig.CANDIDATE_MARGIN >= MovementConfig.Pose.maxSpeed * RewindConfig.MAX_REWIND)
	end)

	t.test("the projectile slice and watch radius are positive", function()
		expect.truthy(RewindConfig.PROJECTILE_MAX_STEP > 0)
		expect.truthy(RewindConfig.PROJECTILE_WATCH_RADIUS > 0)
	end)
end
