--!strict
-- Regras do limite de chamadas (token bucket, tempo injetado).
local ServerScriptService = game:GetService("ServerScriptService")
local RateLimiter = require(ServerScriptService.Server.Core.RateLimiter)

local LIMIT = { count = 3, window = 1 }
local PLAYER_A = {} :: any
local PLAYER_B = {} :: any

return function(t: any)
	local expect = t.expect

	local function drain(limiter: any, key: any, bucket: string, now: number): number
		local allowed = 0
		for _ = 1, 10 do
			if limiter:allow(key, bucket, LIMIT, now) then
				allowed += 1
			end
		end
		return allowed
	end

	-- Permite `count` chamadas e recusa a seguinte.
	t.test("allows count calls per window and rejects the next", function()
		local limiter = RateLimiter.new()
		expect.truthy(limiter:allow(PLAYER_A, "Dodge", LIMIT, 0))
		expect.truthy(limiter:allow(PLAYER_A, "Dodge", LIMIT, 0))
		expect.truthy(limiter:allow(PLAYER_A, "Dodge", LIMIT, 0))
		expect.falsy(limiter:allow(PLAYER_A, "Dodge", LIMIT, 0))
	end)

	-- Depois de uma janela inteira, recarrega por completo (sem passar do teto).
	t.test("refills fully after the window, never above count", function()
		local limiter = RateLimiter.new()
		drain(limiter, PLAYER_A, "Dodge", 0)
		expect.equal(drain(limiter, PLAYER_A, "Dodge", 1), 3)
		expect.equal(drain(limiter, PLAYER_A, "Dodge", 100), 3)
	end)

	-- Recarga parcial: um terço da janela devolve uma chamada.
	t.test("refills gradually within the window", function()
		local limiter = RateLimiter.new()
		drain(limiter, PLAYER_A, "Dodge", 0)
		expect.falsy(limiter:allow(PLAYER_A, "Dodge", LIMIT, 0.2))
		expect.truthy(limiter:allow(PLAYER_A, "Dodge", LIMIT, 0.6))
	end)

	-- Limites separados por jogador e por remote.
	t.test("limits are per player and per remote", function()
		local limiter = RateLimiter.new()
		drain(limiter, PLAYER_A, "Dodge", 0)
		expect.truthy(limiter:allow(PLAYER_B, "Dodge", LIMIT, 0))
		expect.truthy(limiter:allow(PLAYER_A, "Other", LIMIT, 0))
	end)

	-- clear zera o histórico do jogador.
	t.test("clear resets a player", function()
		local limiter = RateLimiter.new()
		drain(limiter, PLAYER_A, "Dodge", 0)
		limiter:clear(PLAYER_A)
		expect.equal(drain(limiter, PLAYER_A, "Dodge", 0), 3)
	end)
end
