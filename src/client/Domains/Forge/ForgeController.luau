--!strict
-- Lado do cliente da forja: manda o pedido `ForgeCraft` e repassa a resposta (`ForgeResult` ou
-- `ForgeRejected`). O servidor decide tudo (ForgeService); a tela (ForgePanelController) só
-- desenha. Item e materiais novos chegam pelos snapshots do InventoryController.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local ForgeTypes = require(ReplicatedStorage.Shared.Domains.Forge.ForgeTypes)

local ForgeController = {
	name = "ForgeController",
	-- Craft aceito pelo servidor.
	result = Signal.new() :: Signal.Signal<Remotes.ForgeResultPayload>,
	-- (uid, código) — craft recusado (string `forge.error.<código>`).
	rejected = Signal.new() :: Signal.Signal<string, string>,
}

local ctx: Lifecycle.Context

function ForgeController.craft(uid: string, request: ForgeTypes.ForgeRequest)
	ctx.net.fireServer(Remotes.events.ForgeCraft, {
		uid = uid,
		op = request.op,
		affixId = request.affixId,
		affixIndex = request.affixIndex,
	})
end

function ForgeController:init(context)
	ctx = context
	ctx.net.onClient(Remotes.events.ForgeResult, function(payload: Remotes.ForgeResultPayload)
		ForgeController.result:fire(payload)
	end)
	ctx.net.onClient(Remotes.events.ForgeRejected, function(payload: Remotes.ForgeRejectedPayload)
		ForgeController.rejected:fire(payload.uid, payload.code)
	end)
end

function ForgeController:start() end

return ForgeController
