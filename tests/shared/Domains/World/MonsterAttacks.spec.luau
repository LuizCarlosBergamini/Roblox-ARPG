--!strict
-- Geometria dos ataques de monstro: áreas, anel, avanço e aviso.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MonsterAttacks = require(ReplicatedStorage.Shared.Domains.World.MonsterAttacks)

local CIRCLE: any = { shape = "Circle", radius = 5, range = 5 }
local LINE: any = { shape = "Line", radius = 2, length = 10, range = 8 }
local NOVA: any = { shape = "Nova", radius = 1, length = 30, count = 4, range = 20 }

return function(t: any)
	local expect = t.expect

	t.describe("hits", function()
		local origin, finish = Vector3.zero, Vector3.new(10, 0, 0)

		-- Círculo: em volta do centro, borda e raio do alvo incluídos.
		t.test("Circle hits around its center", function()
			local center = Vector3.new(4, 0, 0)
			expect.truthy(MonsterAttacks.hits(CIRCLE, center, origin, finish, Vector3.new(9, 0, 0), 0))
			expect.falsy(MonsterAttacks.hits(CIRCLE, center, origin, finish, Vector3.new(10.5, 0, 0), 1))
			expect.truthy(MonsterAttacks.hits(CIRCLE, center, origin, finish, Vector3.new(10.5, 0, 0), 1.5))
		end)

		-- Faixa: ao longo da linha, não fora dela nem além do fim.
		t.test("Line hits along the segment only", function()
			expect.truthy(MonsterAttacks.hits(LINE, finish, origin, finish, Vector3.new(6, 0, 2), 0))
			expect.falsy(MonsterAttacks.hits(LINE, finish, origin, finish, Vector3.new(6, 0, 3.5), 1))
			expect.falsy(MonsterAttacks.hits(LINE, finish, origin, finish, Vector3.new(14, 0, 0), 1))
		end)

		-- Projéteis não acertam por aqui (vão pelo ProjectileSim).
		t.test("projectile shapes never hit directly", function()
			expect.falsy(MonsterAttacks.hits(NOVA, origin, origin, finish, origin, 5))
		end)
	end)

	t.describe("novaDirections", function()
		-- `count` direções unitárias, a primeira na mira, igualmente espaçadas.
		t.test("evenly spaced unit directions starting at the aim", function()
			local directions = MonsterAttacks.novaDirections(Vector3.new(0, 0, -5), 4)
			expect.equal(#directions, 4)
			expect.near(directions[1].Z, -1)
			expect.near(directions[3].Z, 1) -- a oposta
			for index, direction in directions do
				expect.near(direction.Magnitude, 1)
				expect.near(direction.Y, 0)
				local nextDirection = directions[index % 4 + 1]
				expect.near(direction:Dot(nextDirection), 0, 1e-6) -- 90 graus entre vizinhas
			end
		end)

		-- Direção zero ou contagem inválida não quebram.
		t.test("zero direction and bad counts are safe", function()
			expect.equal(#MonsterAttacks.novaDirections(Vector3.zero, 3), 3)
			expect.equal(#MonsterAttacks.novaDirections(Vector3.xAxis, 0), 1)
		end)
	end)

	t.describe("dash", function()
		-- Vai de `from` até `distance` na direção, no tempo distance / speed, só no plano.
		t.test("moves along the direction over distance / speed", function()
			local dash = MonsterAttacks.newDash(Vector3.zero, Vector3.new(2, 5, 0), 10, 20, 100)
			expect.near(dash.duration, 0.5)
			local before = MonsterAttacks.dashPosition(dash, 99)
			expect.near(before.X, 0)
			local middle, middleDone = MonsterAttacks.dashPosition(dash, 100.25)
			expect.near(middle.X, 5)
			expect.near(middle.Y, 0)
			expect.falsy(middleDone)
			local final, finished = MonsterAttacks.dashPosition(dash, 100.5)
			expect.near(final.X, 10)
			expect.truthy(finished)
		end)

		-- Sem velocidade ou distância <= 0 (parede colada): termina na hora.
		t.test("no speed or no distance finishes at once", function()
			local instant = MonsterAttacks.newDash(Vector3.zero, Vector3.xAxis, 10, nil, 0)
			local position, finished = MonsterAttacks.dashPosition(instant, 0)
			expect.near(position.X, 10)
			expect.truthy(finished)
			local blocked = MonsterAttacks.newDash(Vector3.zero, Vector3.xAxis, -3, 20, 0)
			local stay, blockedDone = MonsterAttacks.dashPosition(blocked, 0)
			expect.near(stay.X, 0)
			expect.truthy(blockedDone)
		end)
	end)

	t.describe("telegraph", function()
		-- Círculo: disco no ponto mirado.
		t.test("Circle is a disc at the aim point", function()
			local telegraph = MonsterAttacks.telegraph(CIRCLE, Vector3.new(3, 0, 0), Vector3.zero, Vector3.xAxis, 0.9)
			expect.equal(telegraph.shape, "Circle")
			expect.equal(telegraph.position, Vector3.new(3, 0, 0))
			expect.equal(telegraph.radius, 5)
			expect.equal(telegraph.duration, 0.9)
		end)

		-- Faixa/anel: da origem, com direção, comprimento e (anel) contagem iguais ao golpe.
		t.test("Line and Nova start at the origin with the attack's numbers", function()
			local line = MonsterAttacks.telegraph(LINE, Vector3.new(10, 0, 0), Vector3.zero, Vector3.new(4, 0, 0), 0.5)
			expect.equal(line.position, Vector3.zero)
			expect.near((line.direction :: Vector3).X, 1)
			expect.equal(line.length, 10)
			expect.equal(line.radius, 2)
			expect.equal(line.count, nil)
			local nova = MonsterAttacks.telegraph(NOVA, Vector3.zero, Vector3.zero, Vector3.xAxis, 1.4)
			expect.equal(nova.shape, "Nova")
			expect.equal(nova.count, 4)
			expect.equal(nova.length, 30)
		end)
	end)

	-- Filtro grosso do servidor: a margem alarga a área (a posição do jogador no servidor está atrasada).
	t.describe("hits with margin", function()
		local origin, finish = Vector3.zero, Vector3.new(10, 0, 0)

		t.test("margin widens a Circle", function()
			local center = Vector3.new(4, 0, 0)
			local far = Vector3.new(12, 0, 0) -- 8 do centro: fora do raio 5
			expect.falsy(MonsterAttacks.hits(CIRCLE, center, origin, finish, far, 0))
			expect.falsy(MonsterAttacks.hits(CIRCLE, center, origin, finish, far, 0, 2))
			expect.truthy(MonsterAttacks.hits(CIRCLE, center, origin, finish, far, 0, 3))
		end)

		t.test("margin widens a Line", function()
			local beside = Vector3.new(6, 0, 4) -- a 4 do eixo: fora da meia-largura 2
			expect.falsy(MonsterAttacks.hits(LINE, finish, origin, finish, beside, 0))
			expect.truthy(MonsterAttacks.hits(LINE, finish, origin, finish, beside, 0, 2))
		end)

		t.test("no margin and zero margin are the same", function()
			local p = Vector3.new(9, 0, 0)
			expect.equal(
				MonsterAttacks.hits(CIRCLE, Vector3.new(4, 0, 0), origin, finish, p, 0),
				MonsterAttacks.hits(CIRCLE, Vector3.new(4, 0, 0), origin, finish, p, 0, 0)
			)
		end)

		-- O cliente só tem forma e raio no aviso: a mesma conta funciona com só esses dois campos.
		t.test("works with only shape and radius, as the client has", function()
			local shape: any = { shape = "Circle", radius = 5 }
			expect.truthy(MonsterAttacks.hits(shape, Vector3.zero, Vector3.zero, Vector3.zero, Vector3.new(4, 0, 0), 0))
		end)
	end)
end
