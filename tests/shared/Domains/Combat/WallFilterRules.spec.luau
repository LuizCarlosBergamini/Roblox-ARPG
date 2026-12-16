--!strict
-- Filtro de paredes dos tiros: personagens de jogadores nunca são parede, nem mortos.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WallFilterRules = require(ReplicatedStorage.Shared.Domains.Combat.WallFilterRules)

return function(t: any)
	local expect = t.expect

	local function model(name: string): Model
		local instance = Instance.new("Model")
		instance.Name = name
		return instance
	end

	-- Regressão: o corpo do jogador morto não está entre os vivos e bloqueava projéteis e feixes.
	t.test("a dead player's character is ignored even though it is not alive", function()
		local monster, alive, dead = model("Monster"), model("Alive"), model("Dead")
		local ignored = WallFilterRules.ignored({ monster, alive }, { alive, dead })
		expect.truthy(table.find(ignored, dead))
		expect.truthy(table.find(ignored, alive))
		expect.truthy(table.find(ignored, monster))
	end)

	t.test("a model in both lists appears once", function()
		local a = model("A")
		expect.equal(#WallFilterRules.ignored({ a }, { a }), 1)
	end)

	t.test("empty lists give an empty filter", function()
		expect.equal(#WallFilterRules.ignored({}, {}), 0)
		local a = model("A")
		expect.deepEqual(WallFilterRules.ignored({}, { a }), { a })
		expect.deepEqual(WallFilterRules.ignored({ a }, {}), { a })
	end)
end
