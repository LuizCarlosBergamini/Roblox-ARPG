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

		-- Silêncio longo (monstro parado não é reenviado) seguido de posição nova: segura a posição
		-- antiga até `holdGap/2` antes do passo, em vez de deslizar por todo o silêncio.
		t.test("inserts a hold sample after a long silence with movement", function()
			local samples = {}
			MonsterInterpolation.push(samples, sample(1, 0), 8, 0.25)
			expect.truthy(MonsterInterpolation.push(samples, sample(2, 1), 8, 0.25))
			expect.equal(#samples, 3)
			expect.equal(samples[2].time, 2 - 0.125)
			expect.equal(samples[2].position.X, 0)
			expect.equal(samples[3].position.X, 1)
			-- Desenhado no meio do silêncio: ainda parado.
			local position = MonsterInterpolation.sample(samples, 1.5)
			expect.equal((position :: Vector3).X, 0)
		end)

		-- Buraco normal, posição igual ou sem holdGap: nada extra.
		t.test("no hold sample for a normal gap, no movement or no holdGap", function()
			local normal = {}
			MonsterInterpolation.push(normal, sample(1, 0), 8, 0.25)
			MonsterInterpolation.push(normal, sample(1.1, 1), 8, 0.25)
			expect.equal(#normal, 2)

			local still = {}
			MonsterInterpolation.push(still, sample(1, 0), 8, 0.25)
			MonsterInterpolation.push(still, sample(3, 0), 8, 0.25)
			expect.equal(#still, 2)

			local legacy = {}
			MonsterInterpolation.push(legacy, sample(1, 0), 8)
			MonsterInterpolation.push(legacy, sample(3, 1), 8)
			expect.equal(#legacy, 2)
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

	-- Animação no relógio dos monstros: troca quando o desenho chega no instante da mudança.
	t.describe("changes", function()
		local function valueAt(changes: { MonsterInterpolation.Change<string> }, renderTime: number): string?
			local index = MonsterInterpolation.indexAt(changes, renderTime)
			return if index then changes[index].value else nil
		end

		-- Bug: a animação trocava na chegada do pacote, ~um buffer antes da posição e do aviso.
		t.test("the state changes when the render clock reaches the change, not on arrival", function()
			local changes: { MonsterInterpolation.Change<string> } = {}
			MonsterInterpolation.pushChange(changes, 10, "Idle", 8)
			MonsterInterpolation.pushChange(changes, 10.5, "Windup", 8)
			-- O pacote do "Windup" já chegou, mas o desenho ainda está em 10.3.
			expect.equal(valueAt(changes, 10.3), "Idle")
			expect.equal(valueAt(changes, 10.5), "Windup")
			expect.equal(valueAt(changes, 11), "Windup")
		end)

		-- Antes da primeira mudança vale a primeira; sem mudanças, nil.
		t.test("before the first change it holds the first; empty is nil", function()
			local changes: { MonsterInterpolation.Change<string> } = {}
			expect.equal(MonsterInterpolation.indexAt(changes, 5), nil)
			MonsterInterpolation.pushChange(changes, 10, "Move", 8)
			expect.equal(valueAt(changes, 9), "Move")
		end)

		-- Repetida (mesmo estado) ou fora de ordem: ignorada.
		t.test("repeated values and older times are ignored", function()
			local changes: { MonsterInterpolation.Change<string> } = {}
			expect.truthy(MonsterInterpolation.pushChange(changes, 10, "Move", 8))
			expect.falsy(MonsterInterpolation.pushChange(changes, 10.1, "Move", 8))
			expect.falsy(MonsterInterpolation.pushChange(changes, 10, "Idle", 8))
			expect.falsy(MonsterInterpolation.pushChange(changes, 9.9, "Idle", 8))
			expect.equal(#changes, 1)
			expect.truthy(MonsterInterpolation.pushChange(changes, 10.2, "Idle", 8))
			expect.equal(#changes, 2)
		end)

		-- Guarda só as `maxChanges` mais novas.
		t.test("keeps only the newest maxChanges", function()
			local changes: { MonsterInterpolation.Change<string> } = {}
			for index, value in { "Idle", "Move", "Idle", "Move" } do
				MonsterInterpolation.pushChange(changes, index, value, 3)
			end
			expect.equal(#changes, 3)
			expect.equal(changes[1].time, 2)
			expect.equal(valueAt(changes, 4), "Move")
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
