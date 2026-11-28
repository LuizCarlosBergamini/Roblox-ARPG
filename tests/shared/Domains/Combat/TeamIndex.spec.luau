--!strict
-- Índice por time: hostis certos, lista em cache até mudar, cópia na escrita.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeamIndex = require(ReplicatedStorage.Shared.Domains.Combat.TeamIndex)

local function sorted(list: { string }): { string }
	local copy = table.clone(list)
	table.sort(copy)
	return copy
end

return function(t: any)
	local expect = t.expect

	local function make()
		local index = TeamIndex.new() :: TeamIndex.TeamIndex<string>
		index:add("hero", "Players")
		index:add("ally", "Players")
		index:add("grunt", "Monsters")
		index:add("brute", "Monsters")
		return index
	end

	-- Cada time vê só o outro time (sem fogo amigo).
	t.test("hostilesOf returns only the other team", function()
		local index = make()
		expect.deepEqual(sorted(index:hostilesOf("Players")), { "brute", "grunt" })
		expect.deepEqual(sorted(index:hostilesOf("Monsters")), { "ally", "hero" })
	end)

	-- Sem mudança, a mesma tabela volta (é isso que tira a alocação por frame).
	t.test("returns the same cached list until something changes", function()
		local index = make()
		local first = index:hostilesOf("Players")
		expect.equal(index:hostilesOf("Players"), first)
		expect.truthy(table.isfrozen(first))
	end)

	-- Mudança gera lista nova; a antiga fica intacta (quem iterava não pula ninguém).
	t.test("a change makes a new list and leaves the old one untouched", function()
		local index = make()
		local before = index:hostilesOf("Players")
		local version = index.version
		index:remove("grunt")
		local after = index:hostilesOf("Players")
		expect.truthy(after ~= before)
		expect.deepEqual(sorted(before), { "brute", "grunt" })
		expect.deepEqual(after, { "brute" })
		expect.truthy(index.version > version)
	end)

	-- Remover duas vezes (morte e depois saída do personagem) não muda nada na segunda.
	t.test("remove is idempotent and adding the same entry twice is a no-op", function()
		local index = make()
		index:remove("grunt")
		local version = index.version
		index:remove("grunt")
		index:add("hero", "Players")
		expect.equal(index.version, version)
		expect.falsy(index:has("grunt"))
	end)

	-- all() lista todos; índice vazio devolve listas vazias.
	t.test("all lists everyone and an empty index returns empty lists", function()
		expect.deepEqual(sorted(make():all()), { "ally", "brute", "grunt", "hero" })
		local empty = TeamIndex.new() :: TeamIndex.TeamIndex<string>
		expect.deepEqual(empty:hostilesOf("Players"), {})
		expect.deepEqual(empty:all(), {})
	end)
end
