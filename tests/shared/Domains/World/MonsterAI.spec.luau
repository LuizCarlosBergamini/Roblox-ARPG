--!strict
-- IA do monstro corpo a corpo: perseguir, avisar, golpear uma vez, recuperar, perder o alvo.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MonsterAI = require(ReplicatedStorage.Shared.Domains.World.MonsterAI)

-- Def fixa do teste: independe do balanceamento em Data/.
local DEF: any = {
	aggroRange = 40,
	attack = { range = 5, radius = 5, windup = 1, recovery = 0.5, cooldown = 2 },
}

local function at(x: number): Vector3
	return Vector3.new(x, 0, 0)
end

local function sees(x: number?): MonsterAI.Perception
	return {
		alive = true,
		selfPosition = Vector3.zero,
		targetId = if x then 7 else nil,
		targetPosition = if x then at(x) else nil,
	}
end

return function(t: any)
	local expect = t.expect

	-- Sem alvo: Idle.
	t.test("idles with no target", function()
		local state = MonsterAI.newState(0)
		expect.equal(MonsterAI.step(state, sees(nil), DEF, 0).kind, "Idle")
	end)

	-- Alvo dentro do aggro e fora do alcance: persegue.
	t.test("chases a target inside aggro range", function()
		local state = MonsterAI.newState(0)
		local action = MonsterAI.step(state, sees(20), DEF, 0)
		expect.equal(action.kind, "MoveTo")
		expect.equal(state.phase, "Chase")
	end)

	-- Fora do aggro: ignora (borda incluída no aggro).
	t.test("ignores targets outside aggro range, edge included", function()
		expect.equal(MonsterAI.step(MonsterAI.newState(0), sees(40.01), DEF, 0).kind, "Idle")
		expect.equal(MonsterAI.step(MonsterAI.newState(0), sees(40), DEF, 0).kind, "MoveTo")
	end)

	-- No alcance: começa o aviso com o ponto travado.
	t.test("begins the windup in attack range with a locked aim point", function()
		local state = MonsterAI.newState(0)
		local action = MonsterAI.step(state, sees(3), DEF, 0)
		expect.equal(action.kind, "BeginWindup")
		expect.near((action.position :: Vector3).X, 3)
		-- O alvo foge durante o aviso: o ponto não muda.
		local hold = MonsterAI.step(state, sees(30), DEF, 0.5)
		expect.equal(hold.kind, "Hold")
		expect.near((state.aimPoint :: Vector3).X, 3)
	end)

	-- O golpe acontece exatamente uma vez, no fim do aviso, no ponto travado.
	t.test("strikes exactly once when the windup ends", function()
		local state = MonsterAI.newState(0)
		MonsterAI.step(state, sees(3), DEF, 0)
		expect.equal(MonsterAI.step(state, sees(3), DEF, 0.99).kind, "Hold")
		local strike = MonsterAI.step(state, sees(30), DEF, 1)
		expect.equal(strike.kind, "Strike")
		expect.near((strike.position :: Vector3).X, 3)
		expect.equal(MonsterAI.step(state, sees(3), DEF, 1.1).kind, "Hold")
	end)

	-- Recupera e respeita a recarga antes do próximo golpe.
	t.test("recovers, then respects the cooldown before striking again", function()
		local state = MonsterAI.newState(0)
		MonsterAI.step(state, sees(3), DEF, 0) -- aviso
		MonsterAI.step(state, sees(3), DEF, 1) -- golpe
		expect.equal(MonsterAI.step(state, sees(3), DEF, 1.4).kind, "Hold") -- recuperando
		expect.equal(MonsterAI.step(state, sees(3), DEF, 1.6).kind, "Hold") -- recarga (2s desde 0)
		expect.equal(MonsterAI.step(state, sees(3), DEF, 2).kind, "BeginWindup")
	end)

	-- Depois de recuperar, volta a perseguir quem se afastou.
	t.test("chases again after recovering", function()
		local state = MonsterAI.newState(0)
		MonsterAI.step(state, sees(3), DEF, 0)
		MonsterAI.step(state, sees(3), DEF, 1)
		expect.equal(MonsterAI.step(state, sees(20), DEF, 1.5).kind, "MoveTo")
	end)

	-- Golpe que mira além do alcance é trazido para o alcance.
	t.test("the aim point never exceeds the attack range", function()
		local state = MonsterAI.newState(0)
		local action = MonsterAI.step(state, sees(5), DEF, 0)
		expect.truthy((action.position :: Vector3).Magnitude <= DEF.attack.range + 1e-6)
	end)

	-- Morto não faz nada.
	t.test("a dead monster takes no action", function()
		local perception = sees(3)
		perception.alive = false
		expect.equal(MonsterAI.step(MonsterAI.newState(0), perception, DEF, 0).kind, "Hold")
	end)
end
