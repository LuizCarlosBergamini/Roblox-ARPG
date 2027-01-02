--!strict
-- Quem vai junto numa partida e o roster dela (PartyRules). Hoje o grupo é quem está no tapete do
-- portal; o sistema de party (convites) troca só `membersFor`.
-- O roster passa do hub ao servidor da partida pelo MemoryStore, com a chave do servidor reservado
-- (em produção, o PrivateServerId dele). Teleport data não serve: o cliente altera.
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local PartyRules = require(ReplicatedStorage.Shared.Domains.Party.PartyRules)
local AreaRules = require(ReplicatedStorage.Shared.Domains.World.AreaRules)
local RunScaling = require(ReplicatedStorage.Shared.Domains.World.Data.RunScaling)

local MAP_NAME = "RunRosters"
local ATTEMPTS = 3
local PAD_HEIGHT = 12 -- quanto acima do tapete ainda conta como "em cima"

local PartyService = {
	name = "PartyService",
}

-- O jogador que ativou o portal primeiro (líder), depois quem mais está no tapete.
function PartyService.membersFor(player: Player, pad: BasePart?): { Player }
	local members = { player }
	if not pad then
		return members
	end
	local size = Vector3.new(pad.Size.X, PAD_HEIGHT * 2, pad.Size.Z)
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if other ~= player and character then
			if AreaRules.isInsideRegion(pad.CFrame, size, character:GetPivot().Position) then
				table.insert(members, other)
			end
		end
	end
	return members
end

local function retry<T>(label: string, call: () -> T): (boolean, T?)
	for attempt = 1, ATTEMPTS do
		local ok, result = pcall(call)
		if ok then
			return true, result
		end
		warn(`[PartyService] {label} (tentativa {attempt}): {result}`)
		if attempt < ATTEMPTS then
			task.wait(attempt)
		end
	end
	return false, nil
end

-- Grava o roster do servidor reservado `roster.partyId`. Suspende.
function PartyService.save(roster: PartyRules.Roster): boolean
	local ok = retry("gravar roster", function()
		local map = MemoryStoreService:GetHashMap(MAP_NAME)
		return map:SetAsync(roster.partyId, roster, RunScaling.rosterTtl)
	end)
	return ok
end

-- O roster deste servidor, se ele é um reservado com um gravado. Suspende. nil no Studio.
function PartyService.load(): PartyRules.Roster?
	if game.PrivateServerId == "" or game.PrivateServerOwnerId ~= 0 then
		return nil
	end
	local _, raw = retry("ler roster", function(): any
		return MemoryStoreService:GetHashMap(MAP_NAME):GetAsync(game.PrivateServerId)
	end)
	return PartyRules.parse(raw)
end

function PartyService:init(_ctx: Lifecycle.Context) end

function PartyService:start() end

return PartyService
