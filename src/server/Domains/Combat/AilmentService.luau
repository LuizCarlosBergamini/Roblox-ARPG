--!strict
-- Efeitos elementais (Burn/Chill/Shock) em jogadores e monstros (autoridade; CLAUDE.md §9.1). As
-- regras são puras (Combat/AilmentRules, dados em Data/Ailments); aqui:
--   • todo golpe elemental que causou dano e deixou o alvo vivo aplica o efeito do elemento dele
--     (CombatService.hitLanded). Esquivado (esquiva perfeita) nunca chega aqui;
--   • Burn: dano contínuo pela CombatService.dealDot (credita XP e morte a quem queimou);
--   • Chill: lentidão pela MovementService (jogador, a checagem de deslocamento conhece a fonte) ou
--     pela MonsterService (monstro);
--   • Shock: o próprio CombatService lê o estado no cálculo do dano (DamageCalculator);
--   • `AilmentApplied`/`AilmentEnded` vão a quem está perto: VFX no alvo e ícone na HUD do dono.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local AilmentRules = require(ReplicatedStorage.Shared.Domains.Combat.AilmentRules)
local Ailments = require(ReplicatedStorage.Shared.Domains.Combat.Data.Ailments)
local DefenseRules = require(ReplicatedStorage.Shared.Domains.Combat.DefenseRules)

local CombatServiceModule = require(script.Parent.CombatService)

type CombatService = typeof(CombatServiceModule)
type Combatant = CombatServiceModule.Combatant
type MovementService = typeof(require(script.Parent.Parent.Movement.MovementService))
type MonsterService = typeof(require(script.Parent.Parent.World.MonsterService))

local AilmentService = {
	name = "AilmentService",
	-- Fonte da lentidão no MovementService/MonsterService (uma fonte por chave: renova, não empilha).
	SLOW_SOURCE = "ailment:Chill",
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: CombatService
local movement: MovementService
local monsters: MonsterService
-- Combatentes com algum efeito ativo: só estes são percorridos a cada quadro.
local affected: { [Combatant]: true } = {}

local function applySlow(target: Combatant, multiplier: number?)
	local player = target.player
	if player then
		movement.setSpeedMultiplier(player, AilmentService.SLOW_SOURCE, multiplier)
	else
		monsters.setSpeedMultiplier(target.id, AilmentService.SLOW_SOURCE, multiplier)
	end
end

local function announceEnded(target: Combatant, kind: string)
	net.fireNear(target.getPosition(), Remotes.events.AilmentEnded, { targetId = target.id, kind = kind })
end

-- Entrega a queimadura devida e retira o que acabou.
local function step(target: Combatant, now: number)
	local result = AilmentRules.step(target.ailments, now)
	if result.burn > 0 then
		local sourceId = result.burnSourceId
		combat.dealDot(if sourceId then combat.get(sourceId) else nil, target, result.burn, "Fire")
	end
	for _, kind in result.ended do
		if kind == "Chill" then
			applySlow(target, nil)
		end
		announceEnded(target, kind)
	end
	if not AilmentRules.any(target.ailments) then
		affected[target] = nil
	end
end

local function onHit(attacker: Combatant, target: Combatant, damageType: string, amount: number)
	local kind = AilmentRules.kindFor(damageType)
	if not kind then
		return
	end
	local now = os.clock()
	-- A queimadura que vai ser substituída entrega o que já devia antes de trocar de instância.
	step(target, now)
	local resistance = DefenseRules.resistance(target.stack, damageType :: any)
	local magnitude = AilmentRules.magnitudeFromHit(kind, amount, resistance)
	if not AilmentRules.apply(target.ailments, kind, magnitude, now, attacker.id) then
		return
	end
	affected[target] = true
	if kind == "Chill" then
		applySlow(target, AilmentRules.chillMultiplier(target.ailments, now))
	end
	net.fireNear(target.getPosition(), Remotes.events.AilmentApplied, {
		targetId = target.id,
		kind = kind,
		duration = Ailments.defs[kind].duration,
		magnitude = magnitude,
	})
end

-- Morreu: tudo some (o cliente apaga VFX e ícones) e a lentidão sai.
local function onDied(target: Combatant)
	local wasChilled = AilmentRules.isActive(target.ailments, "Chill", os.clock())
	for _, kind in AilmentRules.clear(target.ailments) do
		announceEnded(target, kind)
	end
	if wasChilled and target.player then
		applySlow(target, nil)
	end
	affected[target] = nil
end

local function onHeartbeat()
	local now = os.clock()
	for target in affected do
		-- Monstro removido sem morrer (reset de área) ou jogador que saiu: nada mais a fazer.
		if not combat.get(target.id) then
			AilmentRules.clear(target.ailments)
			affected[target] = nil
		else
			step(target, now)
		end
	end
end

function AilmentService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
end

function AilmentService:start()
	combat = getModule("CombatService")
	movement = getModule("MovementService")
	monsters = getModule("MonsterService")
	combat.hitLanded:connect(onHit)
	combat.died:connect(onDied)
	RunService.Heartbeat:Connect(onHeartbeat)
end

return AilmentService
