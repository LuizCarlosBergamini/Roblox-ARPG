--!strict
-- Limite de chamadas por jogador e por remote (token bucket).
-- `now` é injetado para que a regra seja determinística nos testes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)

type Bucket = { tokens: number, last: number }

local RateLimiter = {}
RateLimiter.__index = RateLimiter

export type RateLimiter = typeof(setmetatable({} :: { buckets: { [any]: { [string]: Bucket } } }, RateLimiter))

function RateLimiter.new(): RateLimiter
	return setmetatable({ buckets = {} }, RateLimiter)
end

-- Permite até `limit.count` chamadas a cada `limit.window` segundos, recarregando aos poucos.
function RateLimiter.allow(
	self: RateLimiter,
	key: any,
	bucketName: string,
	limit: Remotes.RateLimit,
	now: number
): boolean
	local perKey = self.buckets[key]
	if not perKey then
		perKey = {}
		self.buckets[key] = perKey
	end

	local bucket = perKey[bucketName]
	if not bucket then
		bucket = { tokens = limit.count, last = now }
		perKey[bucketName] = bucket
	end

	local refillPerSecond = limit.count / limit.window
	bucket.tokens = math.min(limit.count, bucket.tokens + (now - bucket.last) * refillPerSecond)
	bucket.last = now

	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end

function RateLimiter.clear(self: RateLimiter, key: any)
	self.buckets[key] = nil
end

return RateLimiter
