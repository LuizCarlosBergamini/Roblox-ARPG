--!strict
-- Lado do cliente da progressão: espelho do nível/XP vindo do servidor (`Progress`) e os
-- pedidos da tela de desbloqueios (`Unlock`/`Refund`/`RefundAll`). O servidor decide; a UI só
-- usa as MESMAS UnlockRules para mostrar o estado de cada cartão.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local Classes = require(ReplicatedStorage.Shared.Domains.Progression.Data.Classes)
local UnlockRules = require(ReplicatedStorage.Shared.Domains.Progression.UnlockRules)
local Supports = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Supports)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)

local ProgressionController = {
	name = "ProgressionController",
	-- Nível/XP/pontos mudaram (HUD e tela de desbloqueios escutam).
	changed = Signal.new() :: Signal.Signal<>,
	-- (novo nível) — subiu de nível (não dispara no primeiro Progress do join).
	leveledUp = Signal.new() :: Signal.Signal<number>,
	-- (motivo) — o servidor recusou um desbloqueio/devolução.
	rejected = Signal.new() :: Signal.Signal<string>,
	received = false, -- já chegou o primeiro Progress?
	level = 1,
	xp = 0,
	xpToNext = 0,
	points = 0,
	-- Classe do personagem (uma no MVP); define o kit inicial e os pontos iniciais.
	classDef = Classes.defs[Classes.DEFAULT_CLASS],
	DEFS = table.freeze({
		techniques = Techniques :: any,
		supports = Supports :: any,
	}) :: UnlockRules.Defs,
}

local ctx: Lifecycle.Context

function ProgressionController.unlock(kind: UnlockRules.UnlockKind, id: string)
	ctx.net.fireServer(Remotes.events.Unlock, { kind = kind, id = id })
end

function ProgressionController.refund(kind: UnlockRules.UnlockKind, id: string)
	ctx.net.fireServer(Remotes.events.Refund, { kind = kind, id = id })
end

function ProgressionController.refundAll()
	ctx.net.fireServer(Remotes.events.RefundAll, {})
end

function ProgressionController:init(context)
	ctx = context
	ctx.net.onClient(Remotes.events.Progress, function(payload: Remotes.ProgressPayload)
		local previous = ProgressionController.level
		local first = not ProgressionController.received
		ProgressionController.received = true
		ProgressionController.level = payload.level
		ProgressionController.xp = payload.xp
		ProgressionController.xpToNext = payload.xpToNext
		ProgressionController.points = payload.points
		ProgressionController.changed:fire()
		if not first and payload.level > previous then
			ProgressionController.leveledUp:fire(payload.level)
		end
	end)
	ctx.net.onClient(Remotes.events.UnlockRejected, function(payload: Remotes.UnlockRejectedPayload)
		ProgressionController.rejected:fire(payload.reason)
	end)
end

function ProgressionController:start() end

return ProgressionController
