--!strict
-- Movimento puro dos monstros: seguir, separar, deslizar na parede, limitar e virar.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MonsterSteering = require(ReplicatedStorage.Shared.Domains.World.MonsterSteering)

local function v(x: number, z: number): Vector3
	return Vector3.new(x, 0, z)
end

return function(t: any)
	local expect = t.expect

	t.describe("seek", function()
		-- Anda speed × dt na direção do alvo.
		t.test("moves speed * dt towards the goal", function()
			local step = MonsterSteering.seek(v(0, 0), v(10, 0), 4, 0.5, 0)
			expect.near(step.X, 2)
			expect.near(step.Z, 0)
		end)

		-- Nunca passa do ponto de parada (para exatamente na distância pedida).
		t.test("stops exactly at the stop distance without overshooting", function()
			local step = MonsterSteering.seek(v(0, 0), v(10, 0), 100, 1, 4)
			expect.near(step.X, 6)
		end)

		-- Já dentro da distância de parada (borda incluída): não anda.
		t.test("does not move when already within the stop distance, edge included", function()
			expect.equal(MonsterSteering.seek(v(0, 0), v(4, 0), 10, 1, 4), Vector3.zero)
			expect.equal(MonsterSteering.seek(v(0, 0), v(3, 0), 10, 1, 4), Vector3.zero)
		end)

		-- Altura não conta; velocidade, dt zero ou alvo no mesmo ponto: parado.
		t.test("ignores height and returns zero for zero speed, dt or distance", function()
			local step = MonsterSteering.seek(Vector3.new(0, 50, 0), v(10, 0), 1, 1, 0)
			expect.near(step.Y, 0)
			expect.near(step.X, 1)
			expect.equal(MonsterSteering.seek(v(0, 0), v(10, 0), 0, 1, 0), Vector3.zero)
			expect.equal(MonsterSteering.seek(v(0, 0), v(10, 0), 5, 0, 0), Vector3.zero)
			expect.equal(MonsterSteering.seek(v(1, 1), v(1, 1), 5, 1, 0), Vector3.zero)
		end)
	end)

	t.describe("separation", function()
		-- Sobreposição empurra para longe do vizinho no tamanho da sobreposição.
		t.test("pushes away by the overlap", function()
			local push = MonsterSteering.separation({ position = v(0, 0), radius = 2 }, {
				{ position = v(3, 0), radius = 2 },
			})
			expect.near(push.X, -1)
			expect.near(push.Z, 0)
		end)

		-- Encostados (distância = soma dos raios) ou longe: nenhum empurrão.
		t.test("touching or apart gives no push", function()
			local touching = MonsterSteering.separation({ position = v(0, 0), radius = 2 }, {
				{ position = v(4, 0), radius = 2 },
			})
			expect.equal(touching, Vector3.zero)
			expect.equal(MonsterSteering.separation({ position = v(0, 0), radius = 2 }, {}), Vector3.zero)
		end)

		-- Jogador conta como corpo: o colisor local nunca é empurrado para dentro dele.
		t.test("players count as bodies and pushes add up", function()
			local push = MonsterSteering.separation({ position = v(0, 0), radius = 2 }, {
				{ position = v(3, 0), radius = 1.5 }, -- jogador à direita
				{ position = v(0, 3), radius = 2 }, -- monstro à frente
			})
			expect.near(push.X, -0.5)
			expect.near(push.Z, -1)
		end)

		-- Mesmo ponto exato: empurra numa direção fixa (não fica preso nem vira NaN).
		t.test("same exact position pushes in a fixed direction", function()
			local push = MonsterSteering.separation({ position = v(5, 5), radius = 2 }, {
				{ position = v(5, 5), radius = 2 },
			})
			expect.near(push.X, 4)
			expect.near(push.Z, 0)
		end)
	end)

	t.describe("slide", function()
		-- Indo contra a parede em diagonal: sobra só a parte paralela à parede.
		t.test("removes the component going into the wall", function()
			local slid = MonsterSteering.slide(v(1, 1), Vector3.new(0, 0, -1))
			expect.near(slid.X, 1)
			expect.near(slid.Z, 0)
		end)

		-- De frente para a parede: para; se afastando: não muda.
		t.test("head-on stops and moving away is unchanged", function()
			local headOn = MonsterSteering.slide(v(0, 1), Vector3.new(0, 0, -1))
			expect.near(headOn.Magnitude, 0)
			local away = MonsterSteering.slide(v(0, -1), Vector3.new(0, 0, -1))
			expect.near(away.Z, -1)
		end)

		-- Normal vertical (chão) não trava o movimento no plano.
		t.test("a vertical normal does not block flat movement", function()
			local slid = MonsterSteering.slide(v(2, 0), Vector3.yAxis)
			expect.near(slid.X, 2)
		end)
	end)

	t.describe("clampLength", function()
		t.test("caps long vectors and keeps short ones", function()
			expect.near(MonsterSteering.clampLength(v(6, 8), 5).Magnitude, 5)
			expect.equal(MonsterSteering.clampLength(v(3, 0), 5), v(3, 0))
			expect.equal(MonsterSteering.clampLength(Vector3.zero, 5), Vector3.zero)
			expect.near(MonsterSteering.clampLength(v(3, 0), -1).Magnitude, 0)
		end)
	end)

	t.describe("yawOf", function()
		-- Mesmo sentido de CFrame.lookAt: o LookVector de Angles(0, yaw, 0) aponta para a direção.
		t.test("matches CFrame.lookAt orientation", function()
			for _, direction in { v(1, 0), v(0, 1), v(-1, 0), v(0, -1), v(1, 1) } do
				local yaw = MonsterSteering.yawOf(direction, 0)
				local look = CFrame.Angles(0, yaw, 0).LookVector
				local expected = direction.Unit
				expect.near(look.X, expected.X, 1e-5)
				expect.near(look.Z, expected.Z, 1e-5)
			end
		end)

		-- Direção nula mantém o yaw atual.
		t.test("zero direction keeps the current yaw", function()
			expect.equal(MonsterSteering.yawOf(Vector3.zero, 1.25), 1.25)
			expect.equal(MonsterSteering.yawOf(Vector3.new(0, 5, 0), 1.25), 1.25)
		end)
	end)
end
