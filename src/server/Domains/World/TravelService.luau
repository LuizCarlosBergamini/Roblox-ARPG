--!strict
-- Viagem entre os places da experiência (hub ↔ atos) pelos portais: objetos com a tag
-- `Interactable`, `Interaction = "Travel"` e `Destination` (chave de Data/Places).
-- O servidor ouve o prompt, confere (TravelRules) e teleporta; o cliente só mostra o aviso
-- (TravelStatus). Hoje vai para um servidor público do destino; servidores reservados e party
-- entram aqui (embrião do InstanceService, §3).
-- O save não precisa de nada: o ProfileStore fecha a sessão quando o jogador sai deste servidor e
-- o do destino espera a trava.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Tagged = require(ReplicatedStorage.Shared.Core.Tagged)
local Places = require(ReplicatedStorage.Shared.Domains.World.Data.Places)
local InteractionRules = require(ReplicatedStorage.Shared.Domains.World.InteractionRules)
local TravelRules = require(ReplicatedStorage.Shared.Domains.World.TravelRules)

type CombatService = typeof(require(script.Parent.Parent.Combat.CombatService))

type Trip = {
	destination: string,
	placeId: number,
	attempts: number,
	waiting: boolean, -- esperando para tentar de novo (uma falha pode avisar por dois caminhos)
}

local TravelService = {
	name = "TravelService",
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: CombatService
local trips: { [Player]: Trip } = {}
local busyUntil: { [Player]: number } = {}

local function promptPosition(prompt: ProximityPrompt): Vector3?
	local parent = prompt.Parent
	if not parent then
		return nil
	elseif parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent:IsA("PVInstance") then
		return parent:GetPivot().Position
	end
	return nil
end

local attempt: (player: Player, trip: Trip) -> ()

local function onFailure(player: Player, trip: Trip, result: string, message: string)
	if trips[player] ~= trip or trip.waiting then
		return
	end
	local action, delay = TravelRules.onFailure(result, trip.attempts, Places.Travel)
	if action == "Ignore" then
		return
	end
	warn(`[TravelService] {player.Name} → {trip.destination}: {result} ({message}); {action}`)
	if action == "GiveUp" then
		trips[player] = nil
		busyUntil[player] = os.clock() + Places.Travel.failureCooldown
		net.fireClient(player, Remotes.events.TravelStatus, { destination = trip.destination, status = "Failed" })
		return
	end
	trip.waiting = true
	busyUntil[player] = os.clock() + delay + Places.Travel.pendingTimeout
	task.delay(delay, function()
		if trips[player] == trip and player.Parent == Players then
			trip.waiting = false
			attempt(player, trip)
		end
	end)
end

function attempt(player: Player, trip: Trip)
	trip.attempts += 1
	busyUntil[player] = os.clock() + Places.Travel.pendingTimeout
	local ok, err = pcall(function()
		return TeleportService:TeleportAsync(trip.placeId, { player })
	end)
	if not ok then
		onFailure(player, trip, "Failure", tostring(err))
	end
end

-- API pública: leva o jogador para `destination`, se a regra deixar. `distance`/`reach` são do
-- portal usado.
function TravelService.travel(
	player: Player,
	destination: any,
	distance: number,
	reach: number
): TravelRules.TravelResult
	local combatant = combat.getByPlayer(player)
	local result: TravelRules.TravelResult, place = TravelRules.check({
		destination = destination,
		currentPlaceId = game.PlaceId,
		alive = combatant ~= nil and combatant.alive,
		distance = distance,
		reach = reach,
		busyUntil = busyUntil[player],
		now = os.clock(),
	}, Places.defs, Places.Travel)
	if result ~= "Ok" or not place then
		return result
	end
	local trip: Trip = { destination = destination, placeId = place.placeId, attempts = 0, waiting = false }
	trips[player] = trip
	net.fireClient(player, Remotes.events.TravelStatus, { destination = destination, status = "Started" })
	task.spawn(attempt, player, trip)
	return result
end

local function onPromptTriggered(prompt: ProximityPrompt, player: Player)
	local portal = Tagged.ancestor(prompt, InteractionRules.TAG)
	if not portal or InteractionRules.parse(portal:GetAttribute("Interaction")) ~= "Travel" then
		return
	end
	local position = promptPosition(prompt)
	local combatant = combat.getByPlayer(player)
	if not position or not combatant then
		return
	end
	local distance = (combatant.getPosition() - position).Magnitude
	local result =
		TravelService.travel(player, portal:GetAttribute("Destination"), distance, prompt.MaxActivationDistance)
	if result == "UnknownPlace" or result == "SamePlace" then
		warn(`[TravelService] {portal:GetFullName()}: Destination inválido ({result})`)
	end
end

function TravelService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
end

function TravelService:start()
	combat = getModule("CombatService")
	ProximityPromptService.PromptTriggered:Connect(onPromptTriggered)
	-- O pedido foi aceito, mas o teleporte falhou no fim e o jogador continua aqui.
	TeleportService.TeleportInitFailed:Connect(function(player, result, message)
		local trip = trips[player]
		if trip then
			onFailure(player, trip, result.Name, message)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		trips[player] = nil
		busyUntil[player] = nil
	end)
end

return TravelService
