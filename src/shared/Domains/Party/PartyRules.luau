--!strict
-- Grupo de uma partida (docs/plans/map-generation.md §6.1). Puro. O mapa só conhece o roster; como o
-- grupo se formou (hoje o tapete do portal, depois convites) é problema do PartyService.
local RunScaling = require(script.Parent.Parent.World.Data.RunScaling)

export type Roster = { partyId: string, leaderId: number, userIds: { number } }

local PartyRules = {}

-- Sem repetidos, até o limite; o primeiro é o líder. nil = ninguém.
function PartyRules.new(partyId: string, userIds: { number }): Roster?
	local members: { number } = {}
	for _, userId in userIds do
		if #members >= RunScaling.maxParty then
			break
		end
		if not table.find(members, userId) then
			table.insert(members, userId)
		end
	end
	if #members == 0 then
		return nil
	end
	return { partyId = partyId, leaderId = members[1], userIds = members }
end

-- Roster sem quem saiu (se era o líder, passa ao próximo). nil = ficou vazio.
function PartyRules.without(roster: Roster, userId: number): Roster?
	local rest: { number } = {}
	for _, member in roster.userIds do
		if member ~= userId then
			table.insert(rest, member)
		end
	end
	local result = PartyRules.new(roster.partyId, rest)
	if result and table.find(rest, roster.leaderId) then
		result.leaderId = roster.leaderId
	end
	return result
end

-- Valor lido do MemoryStore → roster válido, ou nil.
function PartyRules.parse(raw: any): Roster?
	if type(raw) ~= "table" or type(raw.partyId) ~= "string" or type(raw.userIds) ~= "table" then
		return nil
	end
	local userIds: { number } = {}
	for _, userId in raw.userIds do
		if type(userId) == "number" then
			table.insert(userIds, userId)
		end
	end
	local result = PartyRules.new(raw.partyId, userIds)
	if result and type(raw.leaderId) == "number" and table.find(result.userIds, raw.leaderId) then
		result.leaderId = raw.leaderId
	end
	return result
end

return PartyRules
