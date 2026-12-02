--!strict
-- Clones do Eco Fantasma no servidor. Os clones não são Instances nem combatentes: são
-- posições calculadas a partir do lançador (EchoRules, iguais às do cliente). Enquanto
-- duram, toda técnica repetível que o lançador usa é lançada de novo por cada clone, da
-- posição dele, mirando o mesmo ponto — com dano reduzido e os suportes do próprio Eco.
-- Os acertos contam como do jogador (loot/XP individuais, §3).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Types = require(ReplicatedStorage.Shared.Core.Types)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local EchoRules = require(ReplicatedStorage.Shared.Domains.Techniques.EchoRules)
local SupportResolver = require(ReplicatedStorage.Shared.Domains.Techniques.SupportResolver)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local CombatService = require(script.Parent.Parent.Combat.CombatService)

-- Pedido de lançamento (o mesmo que TechniqueService.cast recebe).
export type CastRequest = {
	caster: CombatService.Combatant,
	instance: TechniqueTypes.TechniqueInstance,
	origin: Vector3,
	direction: Vector3,
	aimPoint: Vector3,
	extraModifiers: { Types.Modifier }?,
	echoIndex: number?,
	-- Instante do servidor (já limitado por RewindRules) em que o jogador via os monstros ao
	-- lançar; nil = julgar pela posição de agora. Os clones herdam o do lançador.
	rewindTime: number?,
	-- Id do lançamento dado pelo cliente (só o do próprio jogador; os clones não herdam).
	castId: number?,
}

export type CastFn = (request: CastRequest) -> (boolean, string?, SupportResolver.Resolved?)

type Echo = {
	techniqueId: string,
	expiresAt: number,
	count: number,
	formationRadius: number,
	-- Dano reduzido dos clones + modificadores dos suportes encaixados no Eco.
	modifiers: { Types.Modifier },
}

local EchoSystem = {}

local echoes: { [CombatService.Combatant]: Echo } = {}
local net: NetModule.Net
local castFn: CastFn
local connection: RBXScriptConnection?

local function finish(caster: CombatService.Combatant)
	local echo = echoes[caster]
	if echo then
		echoes[caster] = nil
		net.fireNear(
			caster.getPosition(),
			Remotes.events.EchoEnded,
			{ casterId = caster.id, techniqueId = echo.techniqueId }
		)
	end
end

local function step()
	local now = os.clock()
	for caster, echo in echoes do
		if not caster.alive or not EchoRules.isActive(echo.expiresAt, now) then
			finish(caster)
		end
	end
end

function EchoSystem.init(netModule: NetModule.Net, cast: CastFn)
	net = netModule
	castFn = cast
	if not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
end

-- Invoca (ou renova) os clones do lançador.
function EchoSystem.summon(
	caster: CombatService.Combatant,
	techniqueId: string,
	count: number,
	duration: number,
	formationRadius: number,
	damageMore: number,
	supportModifiers: { Types.Modifier }
)
	local modifiers: { Types.Modifier } = {
		{ stat = "Damage", kind = "More", value = damageMore, source = "echo:clone" },
	}
	for _, modifier in supportModifiers do
		table.insert(modifiers, modifier)
	end
	echoes[caster] = {
		techniqueId = techniqueId,
		expiresAt = EchoRules.expiresAt(os.clock(), duration),
		count = count,
		formationRadius = formationRadius,
		modifiers = modifiers,
	}
	net.fireNear(caster.getPosition(), Remotes.events.EchoSummoned, {
		casterId = caster.id,
		techniqueId = techniqueId,
		count = count,
		duration = duration,
		formationRadius = formationRadius,
	})
end

-- Chamado depois de cada lançamento do próprio lançador: os clones repetem.
function EchoSystem.afterCast(request: CastRequest, resolved: SupportResolver.Resolved)
	if request.echoIndex ~= nil then
		return -- clone não gera clone
	end
	local caster = request.caster
	local echo = echoes[caster]
	if not echo or not EchoRules.isActive(echo.expiresAt, os.clock()) then
		return
	end
	if not EchoRules.shouldRepeat(resolved.def, resolved.echoMode) then
		return
	end
	local modifiers = table.clone(echo.modifiers)
	for _, modifier in (request.extraModifiers or {}) :: { Types.Modifier } do
		table.insert(modifiers, modifier)
	end
	for index = 1, echo.count do
		local position = EchoRules.worldPosition(caster.getCFrame(), index, echo.count, echo.formationRadius)
		castFn({
			caster = caster,
			instance = request.instance,
			origin = position,
			direction = EchoRules.aimDirection(position, request.aimPoint, request.direction),
			aimPoint = request.aimPoint,
			extraModifiers = modifiers,
			echoIndex = index,
			rewindTime = request.rewindTime,
		})
	end
end

return EchoSystem
