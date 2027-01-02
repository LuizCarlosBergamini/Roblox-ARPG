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
local HttpService = game:GetService("HttpService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Tagged = require(ReplicatedStorage.Shared.Core.Tagged)
local Places = require(ReplicatedStorage.Shared.Domains.World.Data.Places)
local InteractionRules = require(ReplicatedStorage.Shared.Domains.World.InteractionRules)
local TravelRules = require(ReplicatedStorage.Shared.Domains.World.TravelRules)
local PartyRules = require(ReplicatedStorage.Shared.Domains.Party.PartyRules)

type CombatService = typeof(require(script.Parent.Parent.Combat.CombatService))
type PartyService = typeof(require(script.Parent.Parent.Party.PartyService))

-- Compartilhado pelas viagens do mesmo grupo: quem desiste sai dele.
type Group = { roster: PartyRules.Roster }

type Trip = {
	destination: string,
	placeId: number,
	attempts: number,
	waiting: boolean, -- esperando para tentar de novo (uma falha pode avisar por dois caminhos)
	options: TeleportOptions?, -- servidor reservado de uma partida
	group: Group?,
}

local TravelService = {
	name = "TravelService",
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: CombatService
local party: PartyService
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
		-- O servidor da partida não precisa esperar por quem não vai.
		local group = trip.group
		local rest = group and PartyRules.without(group.roster, player.UserId)
		if group and rest then
			group.roster = rest
			task.spawn(party.save, rest)
		end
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
		return TeleportService:TeleportAsync(trip.placeId, { player }, trip.options)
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

-- Portal de partida: quem está no tapete vai junto para um servidor reservado novo.
local function startRun(player: Player, portal: Instance, position: Vector3, reach: number)
	local pad = portal:FindFirstChild("Pad")
	local members: { Player } = {}
	local userIds: { number } = {}
	for _, member in party.membersFor(player, if pad and pad:IsA("BasePart") then pad else nil) do
		local combatant = combat.getByPlayer(member)
		-- Só quem ativou precisa estar perto do prompt; os outros já estão no tapete.
		local distance = if member == player and combatant then (combatant.getPosition() - position).Magnitude else 0
		local result = TravelRules.check({
			destination = "Run",
			currentPlaceId = game.PlaceId,
			alive = combatant ~= nil and combatant.alive,
			distance = distance,
			reach = reach,
			busyUntil = busyUntil[member],
			now = os.clock(),
		}, Places.defs, Places.Travel)
		if result == "Ok" then
			table.insert(members, member)
			table.insert(userIds, member.UserId)
		elseif member == player then
			if result == "UnknownPlace" then
				warn("[TravelService] falta o place Run em World/Data/Places")
			end
			return
		end
	end
	local partyId = HttpService:GenerateGUID(false)
	local roster = PartyRules.new(partyId, userIds)
	local place = Places.defs.Run
	if not roster or not place then
		return
	end
	-- Ocupados antes de qualquer espera: um segundo aperto não abre outra partida.
	for _, member in members do
		busyUntil[member] = os.clock() + Places.Travel.pendingTimeout
		net.fireClient(member, Remotes.events.TravelStatus, { destination = "Run", status = "Started" })
	end
	if not party.save(roster) then
		for _, member in members do
			busyUntil[member] = os.clock() + Places.Travel.failureCooldown
			net.fireClient(member, Remotes.events.TravelStatus, { destination = "Run", status = "Failed" })
		end
		return
	end
	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = partyId
	local group: Group = { roster = roster }
	local going: { Player } = {}
	for _, member in members do
		if member.Parent == Players then
			table.insert(going, member)
			trips[member] = {
				destination = "Run",
				placeId = place.placeId,
				attempts = 1,
				waiting = false,
				options = options,
				group = group,
			}
		end
	end
	if #going == 0 then
		return
	end
	-- Uma chamada para o grupo todo; se falhar, cada um tenta de novo para o mesmo servidor.
	local ok, err = pcall(function()
		return TeleportService:TeleportAsync(place.placeId, going, options)
	end)
	if not ok then
		for _, member in going do
			local trip = trips[member]
			if trip then
				onFailure(member, trip, "Failure", tostring(err))
			end
		end
	end
end

local function onPromptTriggered(prompt: ProximityPrompt, player: Player)
	local portal = Tagged.ancestor(prompt, InteractionRules.TAG)
	if not portal then
		return
	end
	local interaction = InteractionRules.parse(portal:GetAttribute("Interaction"))
	if interaction ~= "Travel" and interaction ~= "Run" then
		return
	end
	local position = promptPosition(prompt)
	local combatant = combat.getByPlayer(player)
	if not position or not combatant then
		return
	end
	if interaction == "Run" then
		startRun(player, portal, position, prompt.MaxActivationDistance)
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
	party = getModule("PartyService")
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
