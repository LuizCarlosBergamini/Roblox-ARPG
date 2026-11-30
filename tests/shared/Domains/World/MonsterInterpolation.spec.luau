--!strict
-- Interpolação dos snapshots no cliente.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MonsterInterpolation = require(ReplicatedStorage.Shared.Domains.World.MonsterInterpolation)

local function sample(time: number, x: number, yaw: number?): MonsterInterpolation.Sample
	return { time = time, position = Vector3.new(x, 0, 0), yaw = yaw or 0 }
end

return function(t: any)
	local expect = t.expect

	t.describe("push", function()
		-- Em ordem: aceita; repetido ou mais velho (fora de ordem): descarta.
		t.test("accepts newer samples and drops repeated or older ones", function()
			local samples = {}
			expect.truthy(MonsterInterpolation.push(samples, sample(1, 0), 8))
			expect.truthy(MonsterInterpolation.push(samples, sample(2, 1), 8))
			expect.falsy(MonsterInterpolation.push(samples, sample(2, 5), 8))
			expect.falsy(MonsterInterpolation.push(samples, sample(1.5, 5), 8))
			expect.equal(#samples, 2)
			expect.equal(samples[2].position.X, 1)
		end)

		-- Guarda só os mais novos.
		t.test("keeps only the newest maxSamples", function()
			local samples = {}
			for i = 1, 5 do
				MonsterInterpolation.push(samples, sample(i, i), 3)
			end
			expect.equal(#samples, 3)
			expect.equal(samples[1].time, 3)
			expect.equal(samples[3].time, 5)
		end)
	end)

	t.describe("sample", function()
		-- Sem snapshots: nil.
		t.test("returns nil with no samples", function()
			local position, yaw = MonsterInterpolation.sample({}, 1)
			expect.equal(position, nil)
			expect.equal(yaw, nil)
		end)

		-- Entre dois snapshots: interpola linearmente.
		t.test("interpolates between the bracketing samples", function()
			local samples = { sample(1, 0), sample(2, 10), sample(3, 30) }
			expect.near((MonsterInterpolation.sample(samples, 1.5) :: Vector3).X, 5)
			expect.near((MonsterInterpolation.sample(samples, 2.5) :: Vector3).X, 20)
			expect.near((MonsterInterpolation.sample(samples, 2) :: Vector3).X, 10)
		end)

		-- Antes do primeiro / depois do último: preso nas pontas (sem extrapolar).
		t.test("clamps before the first and after the last sample", function()
			local samples = { sample(1, 0), sample(2, 10) }
			expect.near((MonsterInterpolation.sample(samples, 0) :: Vector3).X, 0)
			expect.near((MonsterInterpolation.sample(samples, 99) :: Vector3).X, 10)
		end)

		-- Buraco (pacote perdido): interpola entre os que chegaram.
		t.test("bridges gaps left by lost packets", function()
			local samples = { sample(1, 0), sample(1.4, 40) }
			expect.near((MonsterInterpolation.sample(samples, 1.1) :: Vector3).X, 10)
		end)

		-- Um snapshot só: ele mesmo, em qualquer instante.
		t.test("a single sample is returned at any time", function()
			expect.near((MonsterInterpolation.sample({ sample(5, 7) }, 1) :: Vector3).X, 7)
		end)
	end)

	t.describe("lerpAngle", function()
		-- Gira pelo menor caminho, nos dois sentidos, atravessando ±π.
		t.test("takes the shortest way around", function()
			local a, b = math.rad(170), math.rad(-170)
			local mid = MonsterInterpolation.lerpAngle(a, b, 0.5)
			expect.near(math.cos(mid), -1, 1e-6)
			expect.near(MonsterInterpolation.lerpAngle(0, 1, 0.25), 0.25)
			expect.near(MonsterInterpolation.lerpAngle(1, 0, 0.25), 0.75)
		end)
	end)
end
