--!strict
-- Loop de runtime dos feixes no servidor (CLAUDE.md §9.8: Heartbeat com delta).
-- Um feixe fica ativo por `duration` segundos a partir de `startAt` (disparos extras da
-- Carga Dupla começam depois). A cada frame: direção (com giro da Espiral), corte na parede
-- e acerto — cada alvo uma vez por disparo (regras em shared BeamRules).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local BeamRules = require(ReplicatedStorage.Shared.Domains.Combat.BeamRules)
local CombatQuery = require(script.Parent.CombatQuery)
local CombatService = require(script.Parent.CombatService)

export type BeamParams = {
	origin: Vector3,
	direction: Vector3, -- unitário, plano XZ
	length: number,
	width: number,
	duration: number,
	sweepDegrees: number,
	delay: number, -- segundos até começar (0 = já)
	-- Quanto o mundo julgado está atrás do relógio do servidor (s): o feixe de um jogador acerta
	-- os monstros onde ele os via. nil = posição de agora (monstros e clones sem recuo).
	rewindLag: number?,
	castId: number?, -- id do lançamento do jogador (volta no BeamFired)
}

type Live = {
	caster: CombatService.Combatant,
	techniqueId: string,
	hit: CombatService.HitSpec,
	params: BeamParams,
	startAt: number,
	started: boolean,
	hitIds: { [number]: boolean },
}

local BeamSim = {}

local live: { Live } = {}
local net: NetModule.Net
local connection: RBXScriptConnection?

local function begin(entry: Live)
	entry.started = true
	local params = entry.params
	local wall = if params.sweepDegrees == 0
		then CombatQuery.wallDistance(params.origin, params.direction * params.length)
		else nil
	net.fireNear(params.origin, Remotes.events.BeamFired, {
		casterId = entry.caster.id,
		techniqueId = entry.techniqueId,
		origin = params.origin,
		direction = params.direction,
		length = wall or params.length,
		width = params.width,
		duration = params.duration,
		sweepDegrees = params.sweepDegrees,
		castId = params.castId,
		damageType = entry.hit.damageType,
	})
end

local function step()
	if #live == 0 then
		return
	end
	local now = os.clock()
	for index = #live, 1, -1 do
		local entry = live[index]
		local params = entry.params
		if now < entry.startAt then
			continue
		end
		if not entry.started then
			begin(entry)
		end
		local elapsed = now - entry.startAt
		local direction = BeamRules.sweepDirection(params.direction, elapsed, params.duration, params.sweepDegrees)
		local wall = CombatQuery.wallDistance(params.origin, direction * params.length)
		local lag = params.rewindLag
		local targets = CombatQuery.targets(entry.caster.team, if lag then workspace:GetServerTimeNow() - lag else nil)
		for _, targetId in
			BeamRules.hits(params.origin, direction, params.length, params.width, targets, wall, entry.hitIds)
		do
			local target = CombatService.get(targetId)
			if target then
				CombatService.dealHit(entry.caster, target, entry.hit)
			end
		end
		if elapsed >= params.duration then
			table.remove(live, index)
		end
	end
end

function BeamSim.init(netModule: NetModule.Net)
	net = netModule
	if not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
end

function BeamSim.fire(
	caster: CombatService.Combatant,
	techniqueId: string,
	hit: CombatService.HitSpec,
	params: BeamParams
)
	table.insert(live, {
		caster = caster,
		techniqueId = techniqueId,
		hit = hit,
		params = params,
		startAt = os.clock() + math.max(0, params.delay),
		started = false,
		hitIds = {},
	})
	-- Sem atraso, o primeiro acerto sai já (não espera o próximo frame).
	if params.delay <= 0 then
		step()
	end
end

return BeamSim
