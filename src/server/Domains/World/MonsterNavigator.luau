--!strict
-- Caminhos para monstros sem Humanoid. Só é usado sem linha reta livre até o alvo ou até a casa
-- (PathFollow.usesPath). PathfindingService trabalha só com posições, então serve sem corpo no servidor.
-- O cálculo é assíncrono (ComputeAsync espera): enquanto não chega, o monstro vai reto.
-- Recalcula no máximo a cada PATH_RECOMPUTE_INTERVAL e com no máximo PATH_MAX_CONCURRENT
-- cálculos ao mesmo tempo no servidor inteiro.
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)
local PathFollow = require(ReplicatedStorage.Shared.Domains.World.PathFollow)

type PathState = {
	waypoints: { Vector3 },
	index: number,
	computedAt: number,
	goal: Vector3?,
	pending: boolean,
}

local AGENT_HEIGHT = 5

local MonsterNavigator = {}

local states: { [number]: PathState } = {}
local running = 0

local function compute(state: PathState, radius: number, from: Vector3, goal: Vector3)
	running += 1
	state.pending = true
	task.spawn(function()
		-- Um Path novo por cálculo: cálculos simultâneos no mesmo Path trocariam os resultados.
		local path = PathfindingService:CreatePath({
			AgentRadius = radius,
			AgentHeight = AGENT_HEIGHT,
			AgentCanJump = false,
		})
		local ok = pcall(function()
			path:ComputeAsync(from, goal)
		end)
		local waypoints: { Vector3 } = {}
		if ok and path.Status == Enum.PathStatus.Success then
			for _, waypoint in path:GetWaypoints() do
				table.insert(waypoints, waypoint.Position)
			end
		end
		state.waypoints = waypoints
		state.index = 1
		state.pending = false
		running -= 1
	end)
end

-- Próximo ponto a perseguir rumo a `goal` e se ele já é o destino final (aí quem chama para no
-- alcance do ataque; num ponto intermediário, não para).
function MonsterNavigator.next(
	id: number,
	radius: number,
	from: Vector3,
	goal: Vector3,
	now: number
): (Vector3, boolean)
	local state = states[id]
	if not state then
		state = { waypoints = {}, index = 1, computedAt = -math.huge, goal = nil, pending = false }
		states[id] = state
	end
	local reach = MonsterConfig.PATH_WAYPOINT_REACH
	state.index = PathFollow.advance(state.waypoints, state.index, from, reach)
	local finished = state.index > #state.waypoints
	if
		not state.pending
		and running < MonsterConfig.PATH_MAX_CONCURRENT
		and PathFollow.needsRepath(
			#state.waypoints > 0,
			finished,
			state.computedAt,
			now,
			MonsterConfig.PATH_RECOMPUTE_INTERVAL,
			state.goal,
			goal,
			reach
		)
	then
		state.computedAt = now
		state.goal = goal
		compute(state, radius, from, goal)
	end
	if finished then
		return goal, true
	end
	return state.waypoints[state.index], false
end

-- O monstro voltou a ter a linha reta livre (ou sumiu): esquece o caminho.
function MonsterNavigator.forget(id: number)
	states[id] = nil
end

return MonsterNavigator
