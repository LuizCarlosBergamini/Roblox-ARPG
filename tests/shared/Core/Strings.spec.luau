--!strict
-- Regras das tabelas de strings (CLAUDE.md §3: localização).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StringsFolder = ReplicatedStorage.Shared.Core.Strings
local Strings = require(StringsFolder.Strings)
local ptBR: { [string]: string } = require(StringsFolder["pt-BR"]) :: any

return function(t: any)
	local expect = t.expect

	-- Toda entrada de pt-BR é uma string não vazia.
	t.test("every pt-BR entry is a non-empty string", function()
		for key, value in ptBR do
			if type(value) ~= "string" or value == "" then
				error(`{key}: valor vazio ou não-string`)
			end
		end
	end)

	-- Chave ausente devolve a própria chave, sem erro.
	t.test("get returns the key itself for a missing key", function()
		expect.equal(Strings.get("missing.key"), "missing.key")
	end)

	-- Chaves usadas pelo código existem.
	t.test("keys used by the game exist", function()
		for _, key in { "movement.perfectDodge", "input.dodge", "input.technique", "hud.health", "hud.energy" } do
			expect.truthy(ptBR[key])
			expect.equal(Strings.get(key), ptBR[key])
		end
	end)
	-- format preenche campos e deixa visíveis os que faltam.
	t.test("format fills named fields and keeps missing ones visible", function()
		expect.equal(Strings.format("supportPanel.affects", { list = "A, B" }), "Afeta: A, B")
		expect.equal(Strings.format("supportPanel.affects", {}), "Afeta: {list}")
		expect.equal(Strings.format("missing.key", { list = "x" }), "missing.key")
	end)
end
