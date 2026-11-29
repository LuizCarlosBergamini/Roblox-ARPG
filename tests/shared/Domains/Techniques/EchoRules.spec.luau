--!strict
-- Eco Fantasma: formação, duração, o que é repetido e mira dos clones.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EchoRules = require(ReplicatedStorage.Shared.Domains.Techniques.EchoRules)

return function(t: any)
	local expect = t.expect

	-- Dois clones: um de cada lado, atrás, à distância do raio.
	t.test("two clones stand on each side behind the caster at the radius", function()
		local left = EchoRules.formationOffset(1, 2, 4)
		local right = EchoRules.formationOffset(2, 2, 4)
		expect.near(left.Magnitude, 4)
		expect.near(right.Magnitude, 4)
		expect.near(left.X, -right.X)
		expect.truthy(left.Z > 0 and right.Z > 0) -- +Z local = atrás
	end)

	-- Um clone: bem atrás.
	t.test("a single clone stands right behind", function()
		local offset = EchoRules.formationOffset(1, 1, 4)
		expect.near(offset.X, 0, 1e-5)
		expect.near(offset.Z, 4)
	end)

	-- Posição no mundo segue o CFrame do lançador (servidor e cliente batem).
	t.test("world position follows the caster CFrame", function()
		local cf = CFrame.new(10, 2, 0) * CFrame.Angles(0, math.pi, 0)
		local world = EchoRules.worldPosition(cf, 1, 1, 4)
		expect.near(world.X, 10, 1e-4)
		expect.near(world.Y, 2)
		expect.near(world.Z, -4, 1e-4)
	end)

	-- Vida: ativo até exatamente o fim (exclusivo); sem invocação, inativo.
	t.test("clones are active until exactly their expiry", function()
		local expires = EchoRules.expiresAt(10, 8)
		expect.equal(expires, 18)
		expect.truthy(EchoRules.isActive(expires, 17.99))
		expect.falsy(EchoRules.isActive(expires, 18))
		expect.falsy(EchoRules.isActive(nil, 0))
		expect.equal(EchoRules.expiresAt(10, -1), 10)
	end)

	-- Repetem técnicas comuns; nunca o Eco; e só no modo Mirror.
	t.test("clones repeat normal techniques, never the echo, only in Mirror mode", function()
		local normal: any = { id = "Bolt" }
		local echo: any = { id = "Echo", repeatableByEcho = false }
		expect.truthy(EchoRules.shouldRepeat(normal, "Mirror"))
		expect.falsy(EchoRules.shouldRepeat(echo, "Mirror"))
		expect.falsy(EchoRules.shouldRepeat(normal, "ReplayLast"))
	end)

	-- Mira do clone: do clone até o ponto mirado; em cima do ponto, direção reserva.
	t.test("clone aim points from the clone to the aim point", function()
		local dir = EchoRules.aimDirection(Vector3.new(0, 5, 0), Vector3.new(0, 0, 10), Vector3.xAxis)
		expect.near(dir.Z, 1)
		expect.near(dir.Y, 0)
		local fallback = EchoRules.aimDirection(Vector3.zero, Vector3.zero, Vector3.new(2, 0, 0))
		expect.near(fallback.X, 1)
	end)
end
