--!strict
-- Geometria dos efeitos instantâneos: a mesma conta do servidor e do feedback imediato do cliente.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EffectGeometry = require(ReplicatedStorage.Shared.Domains.Techniques.EffectGeometry)
local Types = require(ReplicatedStorage.Shared.Core.Types)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)

-- Defs fixas do teste: independem do balanceamento em Data/.
local MELEE: any = {
	id = "Melee",
	tags = { "Melee", "Area" },
	range = 10,
	effect = { kind = "MeleeArea", offset = 4, radius = 6 },
}
local BEAM: any = {
	id = "Beam",
	tags = { "Beam" },
	range = 50,
	effect = { kind = "Beam", width = 2, duration = 0.4, spread = 20 },
}
local BOLT: any = {
	id = "Bolt",
	tags = { "Projectile" },
	range = 50,
	effect = { kind = "Projectile" },
}

local ORIGIN = Vector3.zero
local FORWARD = Vector3.new(0, 0, -1)

local function mod(stat: string, kind: Types.ModifierKind, value: number): Types.Modifier
	return { stat = stat, kind = kind, value = value, source = "test" }
end

local function target(id: number, x: number, z: number, radius: number?): EffectGeometry.Target
	return { id = id, position = Vector3.new(x, 0, z), radius = radius or 1 }
end

return function(t: any)
	local expect = t.expect

	t.describe("projectilePlan", function()
		local FAN: any = {
			id = "Fan",
			tags = { "Projectile" },
			range = 50,
			effect = {
				kind = "Projectile",
				speed = 80,
				radius = 1.5,
				count = 1,
				pierce = 0,
				spread = 10,
				orbitRadius = 6,
				orbitTurnsPerSecond = 1,
				orbitDuration = 2.5,
			},
		}

		-- Sem suportes: um projétil na direção da mira, com os números do efeito.
		t.test("a single projectile follows the aim with the effect numbers", function()
			local plan = EffectGeometry.projectilePlan(FAN, ModifierStack.new(), FORWARD)
			expect.equal(#plan.directions, 1)
			expect.near((plan.directions[1] - FORWARD).Magnitude, 0, 1e-6)
			expect.equal(plan.speed, 80)
			expect.equal(plan.radius, 1.5)
			expect.equal(plan.pierce, 0)
			expect.equal(plan.orbit, nil)
		end)

		-- Multiplicar (+2): três projéteis em leque simétrico, `spread` graus entre vizinhos.
		t.test("extra projectiles fan out symmetrically around the aim", function()
			local stack = ModifierStack.new({ mod("ProjectileCount", "Flat", 2) })
			local plan = EffectGeometry.projectilePlan(FAN, stack, FORWARD)
			expect.equal(#plan.directions, 3)
			expect.near((plan.directions[2] - FORWARD).Magnitude, 0, 1e-6)
			local left = math.deg(math.acos(plan.directions[1]:Dot(FORWARD)))
			local right = math.deg(math.acos(plan.directions[3]:Dot(FORWARD)))
			expect.near(left, 10, 1e-4)
			expect.near(right, 10, 1e-4)
			expect.truthy(plan.directions[1]:Dot(plan.directions[3]) < plan.directions[1]:Dot(FORWARD))
		end)

		-- Espiral: o disparo vira um anel com os números da técnica; perfuração e velocidade pelos stats.
		t.test("spiral, pierce and speed come from the stack", function()
			local stack = ModifierStack.new({
				mod("Spiral", "Flat", 1),
				mod("Pierce", "Flat", 2),
				mod("ProjectileSpeed", "Increased", 0.5),
			})
			local plan = EffectGeometry.projectilePlan(FAN, stack, FORWARD)
			local orbit = plan.orbit :: any
			expect.equal(orbit.radius, 6)
			expect.near(orbit.angularSpeed, 2 * math.pi, 1e-9)
			expect.equal(orbit.duration, 2.5)
			expect.equal(plan.pierce, 2)
			expect.near(plan.speed, 120, 1e-6)
		end)

		-- Raio e duração do anel passam pelo ModifierStack (AreaOfEffect e Duration): suportes,
		-- passivas e itens futuros mexem neles sem tocar na regra.
		t.test("orbit radius and duration come from AreaOfEffect and Duration", function()
			local stack = ModifierStack.new({
				mod("Spiral", "Flat", 1),
				mod("AreaOfEffect", "Increased", 0.5),
				mod("Duration", "More", 1),
			})
			local orbit = EffectGeometry.projectilePlan(FAN, stack, FORWARD).orbit :: any
			expect.near(orbit.radius, 9, 1e-9)
			expect.near(orbit.duration, 5, 1e-9)
		end)

		-- Sem o stat Spiral não há órbita, mesmo com AreaOfEffect e Duration no stack.
		t.test("no orbit without the Spiral stat", function()
			local stack = ModifierStack.new({ mod("AreaOfEffect", "Increased", 0.5), mod("Duration", "More", 1) })
			expect.equal(EffectGeometry.projectilePlan(FAN, stack, FORWARD).orbit, nil)
		end)

		-- Com Espiral, Multiplicar espalha as lâminas em 360°/N em vez de em leque.
		t.test("orbit blades start evenly spaced around the full circle", function()
			local stack = ModifierStack.new({ mod("Spiral", "Flat", 1), mod("ProjectileCount", "Flat", 3) })
			local plan = EffectGeometry.projectilePlan(FAN, stack, FORWARD)
			expect.equal(#plan.directions, 4)
			expect.near((plan.directions[1] - FORWARD).Magnitude, 0, 1e-6)
			for index = 1, 4 do
				local next = plan.directions[index % 4 + 1]
				expect.near(math.deg(math.acos(plan.directions[index]:Dot(next))), 90, 1e-4)
			end
		end)

		-- Uma lâmina só nasce na mira.
		t.test("a single orbit blade starts on the aim", function()
			local stack = ModifierStack.new({ mod("Spiral", "Flat", 1) })
			local plan = EffectGeometry.projectilePlan(FAN, stack, FORWARD)
			expect.equal(#plan.directions, 1)
			expect.near((plan.directions[1] - FORWARD).Magnitude, 0, 1e-6)
		end)

		-- Bordas: contagem nunca abaixo de 1, velocidade nunca abaixo de 1, perfuração nunca negativa.
		t.test("count, speed and pierce have floors", function()
			local stack = ModifierStack.new({
				mod("ProjectileCount", "Flat", -5),
				mod("Pierce", "Flat", -5),
				mod("ProjectileSpeed", "More", -1),
			})
			local plan = EffectGeometry.projectilePlan(FAN, stack, FORWARD)
			expect.equal(#plan.directions, 1)
			expect.equal(plan.pierce, 0)
			expect.equal(plan.speed, 1)
		end)
	end)

	t.describe("meleeSphere", function()
		t.test("the centre is offset along the aim and the radius comes from the effect", function()
			local center, radius = EffectGeometry.meleeSphere(MELEE, ModifierStack.new(), ORIGIN, FORWARD)
			expect.equal(center, Vector3.new(0, 0, -4))
			expect.equal(radius, 6)
		end)

		t.test("AreaOfEffect modifiers scale the radius (never below zero)", function()
			local wide = ModifierStack.new({ mod("AreaOfEffect", "More", 0.5) })
			local _, radius = EffectGeometry.meleeSphere(MELEE, wide, ORIGIN, FORWARD)
			expect.near(radius, 9)
			local crushed = ModifierStack.new({ mod("AreaOfEffect", "More", -2) })
			local _, small = EffectGeometry.meleeSphere(MELEE, crushed, ORIGIN, FORWARD)
			expect.equal(small, 0)
		end)
	end)

	t.describe("beamShape", function()
		t.test("defaults come from the effect", function()
			local shape = EffectGeometry.beamShape(BEAM, ModifierStack.new())
			expect.equal(shape.count, 1)
			expect.equal(shape.width, 2)
			expect.equal(shape.spiral, 0)
			expect.equal(shape.repeats, 0)
			expect.equal(shape.duration, 0.4)
		end)

		-- O fim é um múltiplo da largura já com suportes: Área Ampliada alarga as duas pontas.
		t.test("the end width multiplies the scaled width; without it the beam keeps its width", function()
			expect.equal(EffectGeometry.beamShape(BEAM, ModifierStack.new()).widthEnd, 2)
			local widening: any = table.clone(BEAM)
			widening.effect = table.clone(BEAM.effect)
			widening.effect.widthEndMultiplier = 2
			expect.near(EffectGeometry.beamShape(widening, ModifierStack.new()).widthEnd, 4)
			local wide = ModifierStack.new({ mod("AreaOfEffect", "Increased", 0.5) })
			expect.near(EffectGeometry.beamShape(widening, wide).width, 3)
			expect.near(EffectGeometry.beamShape(widening, wide).widthEnd, 6)
			local crushed = ModifierStack.new({ mod("AreaOfEffect", "More", -2) })
			expect.equal(EffectGeometry.beamShape(widening, crushed).widthEnd, 0)
		end)

		t.test("supports change count, width, spiral and repeats", function()
			local stack = ModifierStack.new({
				mod("ProjectileCount", "Flat", 2),
				mod("AreaOfEffect", "Increased", 1),
				mod("Spiral", "Flat", 1),
				mod("RepeatCount", "Flat", 1),
			})
			local shape = EffectGeometry.beamShape(BEAM, stack)
			expect.equal(shape.count, 3)
			expect.equal(shape.width, 4)
			expect.equal(shape.spiral, 1)
			expect.equal(shape.repeats, 1)
		end)
	end)

	t.describe("previewHits", function()
		t.test("MeleeArea hits only targets inside the sphere (target radius counts)", function()
			local ids = EffectGeometry.previewHits(MELEE, ModifierStack.new(), ORIGIN, FORWARD, {
				target(1, 0, -4), -- no centro
				target(2, 0, -10.9, 1), -- raio 6 + 1 do corpo: encosta na borda
				target(3, 0, -11.5, 1), -- logo fora
				target(4, 0, 30), -- atrás
			})
			expect.deepEqual(ids, { 1, 2 })
		end)

		t.test("Beam hits targets along the line and misses the ones beside or beyond it", function()
			local ids = EffectGeometry.previewHits(BEAM, ModifierStack.new(), ORIGIN, FORWARD, {
				target(1, 0, -20),
				target(2, 5, -20), -- ao lado
				target(3, 0, -60), -- além do alcance
			})
			expect.deepEqual(ids, { 1 })
		end)

		t.test("a fan of beams hits a target once even if two beams touch it", function()
			local stack = ModifierStack.new({ mod("ProjectileCount", "Flat", 2) })
			-- Três feixes (−20°, 0°, +20°): o alvo no centro é tocado pelo do meio (e talvez pelos outros).
			local ids = EffectGeometry.previewHits(BEAM, stack, ORIGIN, FORWARD, { target(1, 0, -3, 2) })
			expect.deepEqual(ids, { 1 })
		end)

		t.test("effects that depend on travel or on the server's pick preview nothing", function()
			expect.deepEqual(
				EffectGeometry.previewHits(BOLT, ModifierStack.new(), ORIGIN, FORWARD, { target(1, 0, -3) }),
				{}
			)
		end)

		t.test("no targets, no hits", function()
			expect.deepEqual(EffectGeometry.previewHits(MELEE, ModifierStack.new(), ORIGIN, FORWARD, {}), {})
		end)
	end)
end
