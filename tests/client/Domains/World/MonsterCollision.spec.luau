--!strict
-- Colisor do monstro só é sólido com o personagem fora dele.
-- Bug: no fim do rolamento todos os colisores ligavam de uma vez; com o personagem dentro de um
-- monstro, a física o derrubava ou arremessava para fora da arena.
local StarterPlayer = game:GetService("StarterPlayer")
local MonsterCollision = require(StarterPlayer.StarterPlayerScripts.Client.Domains.World.MonsterCollision)

local BODY = Vector3.new(2, 2, 1)
local COLLIDER = Vector3.new(3, 6, 3)
local RELEASE = 0.4

return function(t: any)
	local expect = t.expect

	local function at(x: number, y: number, z: number, yaw: number?): number
		return MonsterCollision.penetration(
			CFrame.identity,
			BODY,
			CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(yaw or 0), 0),
			COLLIDER
		)
	end

	t.test("penetration is the shallowest overlap and not positive when apart", function()
		expect.near(at(0, 0, 0), 2, 1e-5) -- sai mais rápido por Z: 0,5 + 1,5
		expect.near(at(2, 0, 0), 0.5, 1e-5)
		expect.near(at(2.5, 0, 0), 0, 1e-5) -- encostado
		expect.near(at(3, 0, 0), -0.5, 1e-5)
		expect.near(at(0, 4.5, 0), -0.5, 1e-5) -- em cima
	end)

	-- Girado 45°, o canto do colisor alcança mais longe (1,5 × √2), mas um canto que só cruza a
	-- caixa alinhada não conta.
	t.test("penetration follows the rotation of the boxes", function()
		expect.near(at(0, 0, 2.5, 45), 1.5 * math.sqrt(2) + 0.5 - 2.5, 1e-4)
		expect.truthy(at(2.4, 0, 1.9) > 0)
		expect.falsy(at(2.4, 0, 1.9, 45) > 0)
	end)

	t.test("a disabled collider stays off until the character is completely out", function()
		expect.falsy(MonsterCollision.nextSolid(false, 1.7, RELEASE))
		expect.falsy(MonsterCollision.nextSolid(false, 0.01, RELEASE))
		expect.truthy(MonsterCollision.nextSolid(false, 0, RELEASE))
		expect.truthy(MonsterCollision.nextSolid(false, -3, RELEASE))
	end)

	-- Encostar não pisca o colisor (borda incluída); espremido fundo, solta.
	t.test("a solid collider tolerates contact and releases a deep overlap", function()
		expect.truthy(MonsterCollision.nextSolid(true, 0.1, RELEASE))
		expect.truthy(MonsterCollision.nextSolid(true, RELEASE, RELEASE))
		expect.falsy(MonsterCollision.nextSolid(true, RELEASE + 0.01, RELEASE))
	end)
end
