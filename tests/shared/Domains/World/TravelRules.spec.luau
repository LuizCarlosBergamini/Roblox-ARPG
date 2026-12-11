--!strict
-- Viagem entre places: quem pode viajar e o que fazer quando o teleporte falha.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TravelRules = require(ReplicatedStorage.Shared.Domains.World.TravelRules)

local PLACES: { [string]: TravelRules.PlaceDef } = {
	Town = { placeId = 1, displayNameKey = "town" },
	Field = { placeId = 2, displayNameKey = "field" },
}
local CONFIG: TravelRules.TravelConfig = {
	maxAttempts = 3,
	retryDelay = 1,
	floodDelay = 15,
	pendingTimeout = 30,
	failureCooldown = 3,
	distanceSlack = 10,
}

-- Pedido válido (da cidade para o campo, em cima do portal) com as trocas de cada caso.
local function request(overrides: { [string]: any }): TravelRules.TravelRequest
	local base: { [string]: any } = {
		destination = "Field",
		currentPlaceId = 1,
		alive = true,
		distance = 0,
		reach = 10,
		now = 100,
	}
	for key, value in overrides do
		base[key] = value
	end
	return base :: any
end

return function(t: any)
	local expect = t.expect

	local function check(overrides: { [string]: any }): string
		return (TravelRules.check(request(overrides), PLACES, CONFIG))
	end

	t.describe("check", function()
		t.test("a living player at the portal may travel", function()
			local result, place = TravelRules.check(request({}), PLACES, CONFIG)
			expect.equal(result, "Ok")
			expect.equal(place and place.placeId, 2)
		end)

		t.test("unknown destinations are refused, whatever their type", function()
			expect.equal(check({ destination = "Moon" }), "UnknownPlace")
			expect.equal(check({ destination = "" }), "UnknownPlace")
			expect.equal(check({ destination = 2 }), "UnknownPlace")
			local missing = request({})
			missing.destination = nil
			expect.equal((TravelRules.check(missing, PLACES, CONFIG)), "UnknownPlace")
		end)

		t.test("travelling to the current place is refused", function()
			expect.equal(check({ destination = "Town" }), "SamePlace")
		end)

		t.test("a dead player cannot travel", function()
			expect.equal(check({ alive = false }), "Dead")
		end)

		t.test("distance is limited to the prompt reach plus the slack", function()
			expect.equal(check({ distance = 20 }), "Ok")
			expect.equal(check({ distance = 20.01 }), "TooFar")
			expect.equal(check({ distance = 0 / 0 }), "TooFar")
		end)

		t.test("a trip in progress blocks until exactly its end", function()
			expect.equal(check({ busyUntil = 100.01 }), "Busy")
			expect.equal(check({ busyUntil = 100 }), "Ok")
		end)
	end)

	t.describe("onFailure", function()
		local function onFailure(result: string, attempts: number): (string, number)
			return TravelRules.onFailure(result, attempts, CONFIG)
		end

		t.test("a passing failure retries, waiting longer when flooded", function()
			local action, delay = onFailure("Failure", 1)
			expect.equal(action, "Retry")
			expect.equal(delay, 1)
			action, delay = onFailure("Flooded", 1)
			expect.equal(action, "Retry")
			expect.equal(delay, 15)
		end)

		t.test("gives up at the attempt limit", function()
			expect.equal((onFailure("Failure", 2)), "Retry")
			expect.equal((onFailure("Failure", 3)), "GiveUp")
			expect.equal((onFailure("Flooded", 3)), "GiveUp")
		end)

		t.test("a permanent failure gives up at once", function()
			for _, result in { "GameNotFound", "GameEnded", "GameFull", "Unauthorized" } do
				expect.equal((onFailure(result, 1)), "GiveUp")
			end
		end)

		-- Já está sendo teleportado: não é falha, nem no limite de tentativas.
		t.test("an ongoing teleport is not a failure", function()
			expect.equal((onFailure("IsTeleporting", 1)), "Ignore")
			expect.equal((onFailure("IsTeleporting", 3)), "Ignore")
		end)
	end)
end
