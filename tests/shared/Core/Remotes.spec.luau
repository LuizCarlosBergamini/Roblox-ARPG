--!strict
-- Regras da lista de remotes (CLAUDE.md §8): todo ToServer tem schema e rate limit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Validate = require(ServerScriptService.Server.Core.Validate)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)

return function(t: any)
	local expect = t.expect

	-- Toda definição tem direção válida e `reliable` booleano.
	t.test("every remote has a valid direction and a boolean reliable", function()
		for name, def in Remotes.defs do
			expect.truthy(def.direction == "ToServer" or def.direction == "ToClient")
			if type(def.reliable) ~= "boolean" then
				error(`{name}: reliable não é boolean`)
			end
		end
	end)

	-- Nenhum evento do cliente chega ao servidor sem validação e limite.
	t.test("every ToServer remote has a schema and a positive rateLimit", function()
		for name, def in Remotes.defs do
			if def.direction == "ToServer" then
				if def.schema == nil then
					error(`{name}: falta schema`)
				end
				local limit = def.rateLimit
				if limit == nil or limit.count <= 0 or limit.window <= 0 then
					error(`{name}: falta rateLimit válido`)
				end
			end
		end
	end)

	-- Schemas só usam tipos que o Validate conhece.
	t.test("every schema field uses a type Validate knows", function()
		for name, def in Remotes.defs do
			for field, spec in (def.schema or {}) :: Remotes.Schema do
				if not (Validate.KNOWN_TYPES :: any)[spec.type] then
					error(`{name}.{field}: tipo desconhecido {tostring(spec.type)}`)
				end
			end
		end
	end)

	-- O slot de UseTechnique cobre exatamente a barra.
	t.test("UseTechnique slot range matches the bar size", function()
		local slot = (Remotes.defs.UseTechnique.schema :: any).slot
		expect.equal(slot.type, "integer")
		expect.equal(slot.min, 1)
		expect.equal(slot.max, TechniqueTypes.BAR_SIZE)
	end)

	-- UseTechnique real: slots fora da barra, fracionados ou direção gigante são rejeitados.
	t.test("UseTechnique rejects bad slots and oversized directions", function()
		local schema = Remotes.defs.UseTechnique.schema :: any
		local dir = Vector3.new(0, 0, -1)
		expect.truthy(Validate.check(schema, { slot = 1, direction = dir }))
		expect.truthy(Validate.check(schema, { slot = 5, direction = dir }))
		for _, slot in { 0, 6, 1.5, -1 } do
			expect.falsy(Validate.check(schema, { slot = slot, direction = dir }))
		end
		expect.falsy(Validate.check(schema, { slot = 1, direction = Vector3.new(500, 0, 0) }))
		expect.falsy(Validate.check(schema, { slot = 1 }))
	end)

	-- Todo handle tipado aponta para a definição com o mesmo nome, e vice-versa.
	t.test("every typed event handle matches exactly one definition", function()
		local count = 0
		for key, event in Remotes.events :: { [string]: any } do
			count += 1
			expect.equal(event.name, key)
			expect.truthy(Remotes.defs[key])
		end
		local defCount = 0
		for _ in Remotes.defs do
			defCount += 1
		end
		expect.equal(count, defCount)
	end)
end
