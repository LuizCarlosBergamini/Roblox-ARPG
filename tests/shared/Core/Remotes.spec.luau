--!strict
-- Regras da lista de remotes (CLAUDE.md §8): todo ToServer tem schema e rate limit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Validate = require(ServerScriptService.Server.Core.Validate)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local PredictionConfig = require(ReplicatedStorage.Shared.Domains.Techniques.Data.PredictionConfig)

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
	-- Todos os eventos com slot da barra cobrem exatamente a barra; slots de suporte, o máximo.
	t.test("bar and support slot ranges match the technique limits", function()
		for _, name in { "TechniqueChargeStart", "TechniqueRelease" } do
			local slot = (Remotes.defs[name].schema :: any).slot
			expect.equal(slot.min, 1)
			expect.equal(slot.max, TechniqueTypes.BAR_SIZE)
		end
		for _, name in { "EquipSupport", "UnequipSupport" } do
			local schema = Remotes.defs[name].schema :: any
			expect.equal(schema.techniqueSlot.max, TechniqueTypes.BAR_SIZE)
			expect.equal(schema.supportSlot.min, 1)
			expect.equal(schema.supportSlot.max, TechniqueTypes.MAX_SUPPORT_SLOTS)
		end
	end)

	-- aimOffset é opcional, mas quando vem tem magnitude limitada.
	t.test("aimOffset is optional and bounded", function()
		local schema = Remotes.defs.UseTechnique.schema :: any
		local dir = Vector3.new(0, 0, -1)
		expect.truthy(Validate.check(schema, { slot = 1, direction = dir, aimOffset = Vector3.new(20, 0, 5) }))
		expect.falsy(Validate.check(schema, { slot = 1, direction = dir, aimOffset = Vector3.new(1e6, 0, 0) }))
	end)

	-- renderTime (rewind): opcional e finito, nunca negativo nem absurdo. O servidor ainda o limita
	-- por RewindRules; aqui só se barra lixo de rede.
	t.test("renderTime is optional and rejects junk on UseTechnique and TechniqueRelease", function()
		for _, name in { "UseTechnique", "TechniqueRelease" } do
			local schema = Remotes.defs[name].schema :: any
			local base = { slot = 1, direction = Vector3.new(0, 0, -1) }
			expect.truthy(Validate.check(schema, base))
			expect.truthy(Validate.check(schema, { slot = 1, direction = base.direction, renderTime = 1.7e9 }))
			for _, bad in { -1, 1e11, 0 / 0, math.huge, "1" } :: { any } do
				expect.falsy(Validate.check(schema, { slot = 1, direction = base.direction, renderTime = bad :: any }))
			end
		end
	end)

	-- EquipSupport: id de suporte com tamanho limitado.
	t.test("EquipSupport rejects oversized support ids", function()
		local schema = Remotes.defs.EquipSupport.schema :: any
		expect.truthy(Validate.check(schema, { techniqueSlot = 1, supportSlot = 2, supportId = "Spiral" }))
		expect.falsy(Validate.check(schema, { techniqueSlot = 1, supportSlot = 2, supportId = string.rep("x", 33) }))
		expect.falsy(Validate.check(schema, { techniqueSlot = 1, supportSlot = 5, supportId = "Spiral" }))
	end)

	-- Unlock/Refund: kind e id string com tamanho limitado; nada de campo a mais ou faltando.
	t.test("Unlock and Refund validate kind and id", function()
		for _, name in { "Unlock", "Refund" } do
			local schema = Remotes.defs[name].schema :: any
			expect.truthy(Validate.check(schema, { kind = "Technique", id = "PhantomEcho" }))
			expect.falsy(Validate.check(schema, { kind = "Technique" }))
			expect.falsy(Validate.check(schema, { kind = 1, id = "PhantomEcho" }))
			expect.falsy(Validate.check(schema, { kind = "Technique", id = string.rep("x", 33) }))
			expect.falsy(Validate.check(schema, { kind = string.rep("x", 17), id = "Spiral" }))
			expect.falsy(Validate.check(schema, { kind = "Support", id = "Spiral", level = 99 }))
		end
	end)

	-- RefundAll: só aceita payload vazio.
	t.test("RefundAll accepts only an empty payload", function()
		local schema = Remotes.defs.RefundAll.schema :: any
		expect.truthy(Validate.check(schema, {}))
		expect.falsy(Validate.check(schema, { all = true }))
		expect.falsy(Validate.check(schema, nil))
	end)

	-- Dodge: `t` (instante dos monstros desenhados) é opcional e finito.
	t.test("Dodge accepts an optional finite t", function()
		local schema = Remotes.defs.Dodge.schema :: any
		local direction = Vector3.new(0, 0, -1)
		expect.truthy(Validate.check(schema, { direction = direction }))
		expect.truthy(Validate.check(schema, { direction = direction, t = 1.7e9 }))
		for _, bad in { -1, 1e11, 0 / 0, math.huge, "1" } :: { any } do
			expect.falsy(Validate.check(schema, { direction = direction, t = bad :: any }))
		end
	end)

	-- PlayerPose: tempo e posição obrigatórios, finitos e limitados; campo a mais é rejeitado.
	t.test("PlayerPose validates time and position", function()
		local schema = Remotes.defs.PlayerPose.schema :: any
		local position = Vector3.new(10, 3, -20)
		expect.truthy(Validate.check(schema, { t = 1.7e9, position = position }))
		expect.falsy(Validate.check(schema, { position = position }))
		expect.falsy(Validate.check(schema, { t = 1.7e9 }))
		for _, bad in { -1, 1e11, 0 / 0, math.huge, "1" } :: { any } do
			expect.falsy(Validate.check(schema, { t = bad :: any, position = position }))
		end
		expect.falsy(Validate.check(schema, { t = 1, position = Vector3.new(0 / 0, 0, 0) }))
		expect.falsy(Validate.check(schema, { t = 1, position = Vector3.new(1e6, 0, 0) }))
		expect.falsy(Validate.check(schema, { t = 1, position = position, extra = true }))
	end)

	-- A pose é não-confiável (perder uma só não importa) e limitada em taxa.
	-- Lançamento: castId (inteiro até o limite do PredictionConfig) e origin (posição finita e
	-- limitada) são opcionais nos dois pedidos de uso.
	t.test("UseTechnique and TechniqueRelease validate castId and origin", function()
		for _, name in { "UseTechnique", "TechniqueRelease" } do
			local schema = (Remotes.defs :: any)[name].schema
			local base = { slot = 1, direction = Vector3.new(0, 0, -1) }
			local function with(field: string, value: any): any
				local payload = table.clone(base) :: any
				payload[field] = value
				return payload
			end
			expect.truthy(Validate.check(schema, base))
			expect.truthy(Validate.check(schema, with("castId", 1)))
			expect.truthy(Validate.check(schema, with("castId", PredictionConfig.maxCastId)))
			expect.truthy(Validate.check(schema, with("origin", Vector3.new(10, 3, -20))))
			for _, bad in { 0, -1, 1.5, PredictionConfig.maxCastId + 1, 0 / 0, "1" } :: { any } do
				expect.falsy(Validate.check(schema, with("castId", bad)))
			end
			expect.falsy(Validate.check(schema, with("origin", Vector3.new(0 / 0, 0, 0))))
			expect.falsy(Validate.check(schema, with("origin", Vector3.new(1e6, 0, 0))))
			expect.falsy(Validate.check(schema, with("origin", 5)))
		end
	end)

	-- Carga: chargeId (inteiro até o limite do PredictionConfig) é opcional no começo e no soltar.
	t.test("TechniqueChargeStart and TechniqueRelease validate chargeId", function()
		local cases: { { name: string, base: any } } = {
			{ name = "TechniqueChargeStart", base = { slot = 1 } },
			{ name = "TechniqueRelease", base = { slot = 1, direction = Vector3.new(0, 0, -1) } },
		}
		for _, case in cases do
			local schema = (Remotes.defs :: any)[case.name].schema
			local function with(value: any): any
				local payload = table.clone(case.base)
				payload.chargeId = value
				return payload
			end
			expect.truthy(Validate.check(schema, case.base))
			expect.truthy(Validate.check(schema, with(1)))
			expect.truthy(Validate.check(schema, with(PredictionConfig.maxCastId)))
			for _, bad in { 0, -1, 2.5, PredictionConfig.maxCastId + 1, 0 / 0, "1" } :: { any } do
				expect.falsy(Validate.check(schema, with(bad)))
			end
		end
	end)

	t.test("PlayerPose is unreliable, to the server and rate limited", function()
		local def = Remotes.defs.PlayerPose
		expect.equal(def.direction, "ToServer")
		expect.falsy(def.reliable)
		expect.truthy(def.rateLimit ~= nil)
	end)
end
