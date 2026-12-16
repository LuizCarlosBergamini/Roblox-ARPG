--!strict
-- Forja (autoridade; CLAUDE.md §9.1): o cliente pede `ForgeCraft(uid, op, ...)`; o servidor
-- confere posse do item (no inventário, não equipado), valida e aplica pelo ForgeRules com uma
-- seed sorteada aqui (§9.2, registrada no Output e devolvida no resultado) e grava item e
-- materiais de uma vez pelo InventoryService. A forja funciona em qualquer place.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local ForgeRules = require(ReplicatedStorage.Shared.Domains.Forge.ForgeRules)
local ForgeTypes = require(ReplicatedStorage.Shared.Domains.Forge.ForgeTypes)

type InventoryService = typeof(require(script.Parent.Parent.Items.InventoryService))
type ProgressionService = typeof(require(script.Parent.Parent.Progression.ProgressionService))

local ForgeService = {
	name = "ForgeService",
}

local net: NetModule.Net
local getModule: (name: string) -> any
local inventory: InventoryService
local progression: ProgressionService
-- Gerador das seeds dos crafts (cada craft roda num Random.new(seed) próprio).
local seedRng = Random.new()

local function reject(player: Player, uid: string, code: string)
	net.fireClient(player, Remotes.events.ForgeRejected, { uid = uid, code = code })
end

local function onCraft(player: Player, payload: Remotes.ForgeCraftPayload)
	local item, equipped = inventory.getItem(player, payload.uid)
	local materials = inventory.getMaterials(player)
	if not item or not materials then
		reject(player, payload.uid, "UnknownItem")
		return
	end
	if equipped then
		reject(player, payload.uid, "ItemEquipped")
		return
	end
	local request: ForgeTypes.ForgeRequest = {
		op = payload.op,
		affixId = payload.affixId,
		affixIndex = payload.affixIndex,
	}
	-- O nível de forja do item nunca passa do nível do personagem (ForgeRules, ForgeLevelTooHigh).
	local level = progression.levelOf(player)
	if not level then
		reject(player, payload.uid, "NotReady")
		return
	end
	local seed = seedRng:NextInteger(1, 2 ^ 30)
	local ok, result = ForgeRules.apply(item, request, materials, Random.new(seed), ForgeRules.contextFor(level))
	if not ok then
		reject(player, payload.uid, result :: string)
		return
	end
	local outcome = result :: ForgeTypes.ForgeOutcome
	if not inventory.applyCraft(player, payload.uid, outcome.item, outcome.materials) then
		reject(player, payload.uid, "UnknownItem")
		return
	end
	print(`[Forge] {player.UserId} {payload.op} {payload.uid} seed={seed} cost={outcome.potentialCost}`)
	net.fireClient(player, Remotes.events.ForgeResult, {
		uid = payload.uid,
		op = payload.op,
		potentialCost = outcome.potentialCost,
		gained = outcome.gained,
		destroyed = outcome.item == nil,
		seed = seed,
	})
end

function ForgeService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
	net.onServer(Remotes.events.ForgeCraft, onCraft)
end

function ForgeService:start()
	-- Nada por jogador para limpar: o estado (itens, materiais) é do InventoryService.
	inventory = getModule("InventoryService")
	progression = getModule("ProgressionService")
end

return ForgeService
