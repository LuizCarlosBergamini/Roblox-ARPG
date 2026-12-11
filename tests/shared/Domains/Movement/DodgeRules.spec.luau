--!strict
-- Regras do rolamento e da esquiva perfeita (janela no início do rolamento).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DodgeRules = require(ReplicatedStorage.Shared.Domains.Movement.DodgeRules)

-- Config fixa do teste: independe do balanceamento em Data/.
local CFG = {
	duration = 0.4,
	distance = 14,
	cooldown = 0.75,
	perfectWindow = 0.2,
	latencyGrace = 0.1,
	collisionGrace = 0.3,
}
-- Frações binárias exatas para testar as bordas sem erro de ponto flutuante.
local GHOST_CFG = table.clone(CFG)
GHOST_CFG.duration = 0.5
GHOST_CFG.collisionGrace = 0.25

return function(t: any)
	local expect = t.expect

	local function rolledAt(time: number): DodgeRules.DodgeState
		local state = DodgeRules.newState()
		DodgeRules.start(state, time, CFG)
		return state
	end

	t.describe("cooldown", function()
		-- O primeiro rolamento é sempre permitido.
		t.test("the first roll is allowed", function()
			expect.truthy(DodgeRules.canStart(DodgeRules.newState(), 0, CFG))
		end)

		-- Durante a recarga, recusado; exatamente no fim, permitido.
		t.test("rejected during cooldown, allowed exactly when it ends", function()
			local state = rolledAt(10)
			expect.falsy(DodgeRules.canStart(state, 10.74, CFG))
			expect.truthy(DodgeRules.canStart(state, 10.75, CFG))
		end)

		-- Servidor: o pedido do próximo rolamento pode chegar até `grace` antes do fim da recarga
		-- (jitter da rede). Borda incluída; antes disso, recusado.
		t.test("the server grace accepts a roll that arrives a little early", function()
			local state = rolledAt(10)
			expect.truthy(DodgeRules.canStart(state, 10.625, CFG, 0.125))
			expect.falsy(DodgeRules.canStart(state, 10.62, CFG, 0.125))
			-- Folga negativa não vira castigo: conta como zero.
			expect.falsy(DodgeRules.canStart(state, 10.74, CFG, -1))
			expect.truthy(DodgeRules.canStart(state, 10.75, CFG, -1))
		end)

		-- A folga absorve jitter mas não deixa rolar mais vezes: aceito cedo, a recarga seguinte
		-- conta do fim da anterior (10.75), não da chegada (10.625).
		t.test("a roll accepted early does not shorten the next cooldown", function()
			local state = rolledAt(10)
			DodgeRules.start(state, 10.625, CFG)
			expect.equal(state.lastStart, 10.625)
			expect.equal(state.readyAt, 11.5)
			expect.falsy(DodgeRules.canStart(state, 11.25, CFG, 0.125))
			expect.truthy(DodgeRules.canStart(state, 11.375, CFG, 0.125))
		end)

		-- Rolamento depois da recarga: a próxima conta do início dele (sem crédito acumulado).
		t.test("a late roll counts its cooldown from its own start", function()
			local state = rolledAt(10)
			DodgeRules.start(state, 12, CFG)
			expect.equal(state.readyAt, 12.75)
		end)
	end)

	t.describe("isRolling", function()
		-- Rola durante [início, início + duration).
		t.test("covers exactly the duration", function()
			local state = rolledAt(10)
			expect.falsy(DodgeRules.isRolling(state, 9.99, CFG))
			expect.truthy(DodgeRules.isRolling(state, 10, CFG))
			expect.truthy(DodgeRules.isRolling(state, 10.39, CFG))
			expect.falsy(DodgeRules.isRolling(state, 10.4, CFG))
		end)

		-- Servidor: com folga, o fim do rolamento chega `grace` antes (uma técnica pedida logo depois
		-- do rolamento pode chegar um pouco cedo). Começo não muda.
		t.test("the server grace ends the roll a little earlier", function()
			local state = rolledAt(10)
			expect.truthy(DodgeRules.isRolling(state, 10, CFG, 0.125))
			expect.truthy(DodgeRules.isRolling(state, 10.25, CFG, 0.125))
			expect.falsy(DodgeRules.isRolling(state, 10.28, CFG, 0.125))
			expect.falsy(DodgeRules.isRolling(state, 9.99, CFG, 0.125))
		end)

		-- Sem rolamento, nunca está rolando.
		t.test("is false when never rolled", function()
			expect.falsy(DodgeRules.isRolling(DodgeRules.newState(), 0, CFG))
		end)
	end)

	t.describe("passesThroughMonsters", function()
		-- Atravessa durante [início, início + duration + collisionGrace): o fôlego continua
		-- depois que o rolamento acaba e termina exatamente na borda.
		t.test("covers the roll plus the collision grace, end excluded", function()
			local state = rolledAt(8)
			expect.falsy(DodgeRules.passesThroughMonsters(state, 7.99, GHOST_CFG))
			expect.truthy(DodgeRules.passesThroughMonsters(state, 8, GHOST_CFG))
			-- Rolamento acabou (8.5), mas ainda no fôlego.
			expect.falsy(DodgeRules.isRolling(state, 8.5, GHOST_CFG))
			expect.truthy(DodgeRules.passesThroughMonsters(state, 8.5, GHOST_CFG))
			expect.truthy(DodgeRules.passesThroughMonsters(state, 8.74, GHOST_CFG))
			expect.falsy(DodgeRules.passesThroughMonsters(state, 8.75, GHOST_CFG))
		end)

		-- Sem fôlego (0): colide de novo exatamente quando o rolamento acaba.
		t.test("zero grace ends with the roll", function()
			local cfg = table.clone(GHOST_CFG)
			cfg.collisionGrace = 0
			local state = rolledAt(8)
			expect.truthy(DodgeRules.passesThroughMonsters(state, 8.49, cfg))
			expect.falsy(DodgeRules.passesThroughMonsters(state, 8.5, cfg))
		end)

		-- O fôlego é só de colisão: depois do rolamento o golpe acerta normalmente.
		t.test("the grace never makes hits miss", function()
			local state = rolledAt(8)
			expect.truthy(DodgeRules.passesThroughMonsters(state, 8.6, GHOST_CFG))
			expect.equal(DodgeRules.resolveHitAt(8, 8.6, GHOST_CFG), "Hit")
		end)

		-- Sem rolamento, nunca atravessa.
		t.test("is false when never rolled", function()
			expect.falsy(DodgeRules.passesThroughMonsters(DodgeRules.newState(), 0, GHOST_CFG))
		end)
	end)

	t.describe("resolveDirection", function()
		-- Usa a direção do movimento, achatada no plano e normalizada.
		t.test("uses the movement direction, flattened and normalized", function()
			local direction = DodgeRules.resolveDirection(Vector3.new(3, 5, 4), Vector3.new(1, 0, 0))
			expect.near(direction.X, 0.6)
			expect.near(direction.Y, 0)
			expect.near(direction.Z, 0.8)
		end)

		-- Parado: usa para onde o personagem olha.
		t.test("falls back to the look direction when not moving", function()
			local direction = DodgeRules.resolveDirection(Vector3.zero, Vector3.new(0, 0.5, -2))
			expect.near(direction.X, 0)
			expect.near(direction.Y, 0)
			expect.near(direction.Z, -1)
		end)

		-- Ruído de analógico abaixo do limite conta como parado.
		t.test("treats tiny movement as standing still", function()
			local direction = DodgeRules.resolveDirection(Vector3.new(0.001, 0, 0), Vector3.new(0, 0, 1))
			expect.near(direction.Z, 1)
		end)

		-- Sem nenhuma direção útil, devolve um vetor unitário padrão (nunca NaN).
		t.test("returns a unit default when both vectors are zero", function()
			local direction = DodgeRules.resolveDirection(Vector3.zero, Vector3.new(0, 1, 0))
			expect.near(direction.Magnitude, 1)
			expect.near(direction.Y, 0)
		end)
	end)

	-- Esquiva perfeita pelo relógio do jogador: o rolamento (no relógio dos monstros) e o golpe.
	t.describe("resolveHitAt", function()
		-- Dentro de [início, início + perfectWindow], bordas incluídas.
		t.test("a strike inside the window is a perfect dodge, edges included", function()
			expect.equal(DodgeRules.resolveHitAt(10, 10, CFG), "PerfectDodge")
			expect.equal(DodgeRules.resolveHitAt(10, 10.1, CFG), "PerfectDodge")
			expect.equal(DodgeRules.resolveHitAt(10, 10.2, CFG), "PerfectDodge")
		end)

		-- Golpe antes de rolar (ainda não rolou) ou depois da janela: acerta.
		t.test("a strike before the roll or after the window hits", function()
			expect.equal(DodgeRules.resolveHitAt(10, 9.99, CFG), "Hit")
			expect.equal(DodgeRules.resolveHitAt(10, 10.21, CFG), "Hit")
		end)

		-- Sem rolamento nenhum, acerta.
		t.test("without a roll it hits", function()
			expect.equal(DodgeRules.resolveHitAt(nil, 10, CFG), "Hit")
		end)

		-- Não depende de latencyGrace nem de quando o pacote chegou: só dos dois instantes.
		t.test("ignores the latency grace", function()
			local strict = table.clone(CFG)
			strict.latencyGrace = 0
			expect.equal(DodgeRules.resolveHitAt(10, 10.2, strict), DodgeRules.resolveHitAt(10, 10.2, CFG))
			expect.equal(DodgeRules.resolveHitAt(10, 10.21, strict), "Hit")
		end)
	end)

	t.describe("resolveStrike and recordStart", function()
		-- Vários rolamentos recentes: qualquer um que cubra o golpe evita.
		t.test("any recent roll covering the strike evades it", function()
			expect.equal(DodgeRules.resolveStrike({ 5, 10 }, 5.1, CFG), "PerfectDodge")
			expect.equal(DodgeRules.resolveStrike({ 5, 10 }, 10.15, CFG), "PerfectDodge")
			expect.equal(DodgeRules.resolveStrike({ 5, 10 }, 7, CFG), "Hit")
			expect.equal(DodgeRules.resolveStrike({}, 7, CFG), "Hit")
		end)

		-- O servidor esquece rolamentos velhos demais, mas guarda o resto (e o novo).
		t.test("recordStart keeps recent starts and forgets the old ones", function()
			local starts = { 1, 8, 9 }
			DodgeRules.recordStart(starts, 10, 8)
			expect.equal(#starts, 3)
			expect.equal(starts[1], 8)
			expect.equal(starts[3], 10)
		end)

		-- Borda: exatamente em keepFrom ainda vale.
		t.test("a start exactly at the keep limit is kept", function()
			local starts: { number } = {}
			DodgeRules.recordStart(starts, 5, 5)
			expect.equal(#starts, 1)
		end)

		-- Dois rolamentos seguidos: o segundo não apaga o primeiro (golpe antigo ainda sendo julgado).
		t.test("a second roll does not erase the first one", function()
			local starts: { number } = {}
			DodgeRules.recordStart(starts, 10, 7)
			DodgeRules.recordStart(starts, 10.8, 7.8)
			expect.equal(DodgeRules.resolveStrike(starts, 10.1, CFG), "PerfectDodge")
			expect.equal(DodgeRules.resolveStrike(starts, 10.9, CFG), "PerfectDodge")
		end)

		-- Diagnóstico: o rolamento mais perto do golpe, antes (+) ou depois (−) dele.
		t.test("closestElapsed picks the roll nearest to the strike", function()
			expect.equal(DodgeRules.closestElapsed({}, 7), nil)
			expect.near(DodgeRules.closestElapsed({ 5, 9.8 }, 10) :: number, 0.2, 1e-9)
			expect.near(DodgeRules.closestElapsed({ 5, 10.1 }, 10) :: number, -0.1, 1e-9)
		end)

		t.test("the keep window is positive", function()
			expect.truthy(DodgeRules.MEMORY > 0)
		end)
	end)

	-- Bug: rolar de frente para uma parede empurrava o personagem para dentro dela (força infinita) e
	-- a física o derrubava ou arremessava. A velocidade agora perde a parte que entra no obstáculo.
	local WALKABLE = 0.5
	local FORWARD = Vector3.new(0, 0, 35)
	local WALL = Vector3.new(0, 0, -1) -- parede à frente de quem rola para +Z

	local function near(actual: Vector3, expected: Vector3)
		if (actual - expected).Magnitude > 1e-3 then
			error(`esperado {expected}, veio {actual}`)
		end
	end

	-- Bug: a varredura usava o tamanho do root, que no personagem do hub é bem menor que o tronco; o
	-- corpo batia na parede antes de o rolamento parar.
	t.test("bodyBox covers every colliding part, not just the root", function()
		local center, size = DodgeRules.bodyBox({
			{ cframe = CFrame.new(), size = Vector3.new(0.4, 0.4, 0.2) },
			{ cframe = CFrame.new(0, 1, -0.5), size = Vector3.new(2, 2, 1) },
		}, Vector3.one)
		near(center, Vector3.new(0, 0.9, 0)) -- de −0,2 a 2
		near(size, Vector3.new(2, 2.2, 2))
	end)

	t.test("bodyBox accounts for rotated parts and falls back without parts", function()
		local _, size = DodgeRules.bodyBox({
			{ cframe = CFrame.Angles(0, math.rad(90), 0), size = Vector3.new(4, 1, 2) },
		}, Vector3.one)
		near(size, Vector3.new(2, 1, 4))
		local center, fallback = DodgeRules.bodyBox({}, Vector3.new(2, 2, 1))
		near(center, Vector3.zero)
		near(fallback, Vector3.new(2, 2, 1))
	end)

	t.test("a free roll keeps the full velocity", function()
		near(
			DodgeRules.rollVelocity(FORWARD, function()
				return nil
			end, WALKABLE),
			FORWARD
		)
	end)

	t.test("a head-on roll into a wall stops instead of pushing", function()
		near(
			DodgeRules.rollVelocity(FORWARD, function()
				return WALL
			end, WALKABLE),
			Vector3.zero
		)
	end)

	-- Em ângulo: sobra só a parte ao longo da parede, mesmo com a varredura ainda encostando nela.
	t.test("an angled roll slides along the wall", function()
		near(
			DodgeRules.rollVelocity(Vector3.new(20, 0, 20), function()
				return WALL
			end, WALKABLE),
			Vector3.new(20, 0, 0)
		)
	end)

	t.test("a corner stops the roll", function()
		local calls = 0
		near(
			DodgeRules.rollVelocity(Vector3.new(20, 0, 20), function()
				calls += 1
				return if calls == 1 then WALL else Vector3.new(-1, 0, 0)
			end, WALKABLE),
			Vector3.zero
		)
		expect.equal(calls, 2)
	end)

	-- Chão, rampa (borda incluída) e teto não freiam; parede inclinada freia só no plano XZ.
	t.test("floors, ramps and ceilings do not slow the roll; steep walls do", function()
		near(DodgeRules.slide(FORWARD, Vector3.yAxis, WALKABLE), FORWARD)
		near(DodgeRules.slide(FORWARD, -Vector3.yAxis, WALKABLE), FORWARD)
		near(DodgeRules.slide(FORWARD, Vector3.new(0, 0.5, -math.sqrt(0.75)), WALKABLE), FORWARD)
		near(DodgeRules.slide(FORWARD, Vector3.new(0, 0.3, -1).Unit, WALKABLE), Vector3.zero)
	end)

	-- Encostado numa parede e rolando para longe dela (ou rente a ela): nada a tirar.
	t.test("rolling away from or parallel to a wall is not slowed", function()
		near(DodgeRules.slide(-FORWARD, WALL, WALKABLE), -FORWARD)
		near(DodgeRules.slide(Vector3.new(35, 0, 0), WALL, WALKABLE), Vector3.new(35, 0, 0))
	end)
end
