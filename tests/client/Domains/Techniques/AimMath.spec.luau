--!strict
-- Contas de mira: cursor no chão, auto-mira, joystick de mira do mobile.
local StarterPlayer = game:GetService("StarterPlayer")
local AimMath = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Techniques.AimMath)

return function(t: any)
	local expect = t.expect

	t.describe("groundPoint", function()
		-- Raio descendo cruza o plano no ponto certo.
		t.test("a downward ray hits the plane", function()
			local point = AimMath.groundPoint(Vector3.new(0, 10, 0), Vector3.new(1, -1, 0), 0) :: Vector3
			expect.near(point.X, 10)
			expect.near(point.Y, 0)
		end)

		-- Raio paralelo ao chão ou subindo nunca cruza.
		t.test("a parallel or upward ray returns nil", function()
			expect.equal(AimMath.groundPoint(Vector3.new(0, 10, 0), Vector3.new(1, 0, 0), 0), nil)
			expect.equal(AimMath.groundPoint(Vector3.new(0, 10, 0), Vector3.new(0, 1, 0), 0), nil)
		end)
	end)

	t.describe("aimDirection", function()
		-- Direção achatada e normalizada até o ponto.
		t.test("is flattened and normalized toward the point", function()
			local direction = AimMath.aimDirection(Vector3.zero, Vector3.new(3, 9, 4), Vector3.zAxis)
			expect.near(direction.X, 0.6)
			expect.near(direction.Y, 0)
			expect.near(direction.Z, 0.8)
		end)

		-- Sem ponto, ou ponto em cima do personagem: para onde olha.
		t.test("falls back to the look direction", function()
			expect.near(AimMath.aimDirection(Vector3.zero, nil, Vector3.new(0, 0, -2)).Z, -1)
			expect.near(AimMath.aimDirection(Vector3.zero, Vector3.new(0, 5, 0), Vector3.xAxis).X, 1)
		end)

		-- Nada útil: vetor unitário padrão, nunca NaN.
		t.test("never returns NaN", function()
			local direction = AimMath.aimDirection(Vector3.zero, nil, Vector3.yAxis)
			expect.near(direction.Magnitude, 1)
		end)
	end)

	t.describe("nearestInRange", function()
		-- Escolhe o mais próximo dentro do alcance (borda incluída).
		t.test("picks the closest within range, edge included", function()
			local index, position = AimMath.nearestInRange(
				Vector3.zero,
				{ Vector3.new(8, 0, 0), Vector3.new(0, 0, 5), Vector3.new(2, 0, 0) },
				10
			)
			expect.equal(index, 3)
			expect.near((position :: Vector3).X, 2)
			expect.equal(AimMath.nearestInRange(Vector3.zero, { Vector3.new(10, 0, 0) }, 10), 1)
		end)

		-- Fora do alcance ou lista vazia: nada.
		t.test("ignores out-of-range candidates and empty lists", function()
			expect.equal(AimMath.nearestInRange(Vector3.zero, { Vector3.new(11, 0, 0) }, 10), nil)
			expect.equal(AimMath.nearestInRange(Vector3.zero, {}, 10), nil)
		end)
	end)

	t.describe("stickVector", function()
		-- Dentro da zona morta = toque simples; na borda já é mira.
		t.test("inside the dead zone is a tap, at its edge it aims", function()
			local _, aimingInside = AimMath.stickVector(Vector2.zero, Vector2.new(11, 0), 70, 12)
			local _, aimingEdge = AimMath.stickVector(Vector2.zero, Vector2.new(12, 0), 70, 12)
			expect.falsy(aimingInside)
			expect.truthy(aimingEdge)
		end)

		-- O knob nunca sai do anel.
		t.test("the knob is clamped to MaxRadius", function()
			local offset = AimMath.stickVector(Vector2.new(100, 100), Vector2.new(400, 100), 70, 12)
			expect.near(offset.X, 70)
			expect.near(offset.Y, 0)
		end)

		-- Sem mover o dedo: toque, sem NaN.
		t.test("no movement is a tap with a zero offset", function()
			local offset, aiming = AimMath.stickVector(Vector2.new(5, 5), Vector2.new(5, 5), 70, 0)
			expect.falsy(aiming)
			expect.equal(offset.Magnitude, 0)
		end)
	end)

	t.describe("stickToWorld", function()
		-- yaw 0: câmera olha para -Z; cima na tela = -Z, direita = +X.
		t.test("at yaw 0, up is camera forward and right is camera right", function()
			local up = AimMath.stickToWorld(Vector2.new(0, -1), 0)
			local right = AimMath.stickToWorld(Vector2.new(1, 0), 0)
			expect.near(up.Z, -1)
			expect.near(right.X, 1)
		end)

		-- yaw 45 (a câmera do jogo): cima na tela = frente da câmera, achatada.
		t.test("at yaw 45, up matches the camera's flattened forward", function()
			local up = AimMath.stickToWorld(Vector2.new(0, -50), 45)
			local s = math.sqrt(0.5)
			expect.near(up.X, -s)
			expect.near(up.Z, -s)
			expect.near(up.Y, 0)
		end)

		-- Sempre unitário e no chão.
		t.test("is always flat and unit length", function()
			local direction = AimMath.stickToWorld(Vector2.new(13, 27), 123)
			expect.near(direction.Magnitude, 1)
			expect.near(direction.Y, 0)
		end)
	end)

	-- Ao encerrar a mira: carga sempre solta; instantânea só lança se não foi cancelada.
	-- Perder o foco da janela com o dedo no botão cancela: a mira não pode ficar presa.
	t.test("aimEnd releases charges, casts on release and drops cancelled instant casts", function()
		expect.equal(AimMath.aimEnd(true, false), "Release")
		expect.equal(AimMath.aimEnd(true, true), "Release")
		expect.equal(AimMath.aimEnd(false, false), "Cast")
		expect.equal(AimMath.aimEnd(false, true), "None")
	end)
end
