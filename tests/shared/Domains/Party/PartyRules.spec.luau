--!strict
-- Roster de uma partida: limite, repetidos, quem saiu e o que vem do MemoryStore.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PartyRules = require(ReplicatedStorage.Shared.Domains.Party.PartyRules)

return function(t: any)
	local expect = t.expect

	t.test("the first member leads, duplicates are dropped and four is the cap", function()
		local roster = PartyRules.new("p", { 5, 5, 6, 7, 8, 9 }) :: PartyRules.Roster
		expect.equal(roster.leaderId, 5)
		expect.deepEqual(roster.userIds, { 5, 6, 7, 8 })
		expect.equal(PartyRules.new("p", {}), nil)
	end)

	t.test("a member who left is removed; the lead passes on only if it was the leader", function()
		local roster = PartyRules.new("p", { 1, 2, 3 }) :: PartyRules.Roster
		local withoutTwo = PartyRules.without(roster, 2) :: PartyRules.Roster
		expect.equal(withoutTwo.leaderId, 1)
		expect.deepEqual(withoutTwo.userIds, { 1, 3 })
		expect.equal((PartyRules.without(roster, 1) :: PartyRules.Roster).leaderId, 2)
		expect.equal(PartyRules.without(PartyRules.new("p", { 1 }) :: PartyRules.Roster, 1), nil)
	end)

	t.test("parse accepts a saved roster and rejects junk", function()
		local saved = { partyId = "p", leaderId = 2, userIds = { 1, 2, "x" } :: { any } }
		expect.deepEqual(PartyRules.parse(saved), { partyId = "p", leaderId = 2, userIds = { 1, 2 } })
		expect.equal(PartyRules.parse(nil), nil)
		expect.equal(PartyRules.parse({ partyId = 1, userIds = { 1 } }), nil)
		expect.equal(PartyRules.parse({ partyId = "p", userIds = {} }), nil)
	end)
end
