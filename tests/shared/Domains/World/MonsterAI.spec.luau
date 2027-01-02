--!strict
-- IA do monstro corpo a corpo: perseguir, avisar, golpear uma vez, recuperar, perder o alvo.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MonsterAI = require(ReplicatedStorage.Shared.Domains.World.MonsterAI)
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)

-- Def fixa do teste: independe do balanceamento em Data/.
local DEF: any = {
	behavior = "Melee",
	aggroRange = 40,
	attacks = { { id = "Hit", shape = "Circle", range = 5, radius = 5, windup = 1, recovery = 0.5, cooldown = 2 } },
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
		expect.truthy((action.position :: Vector3).Magnitude <= DEF.attacks[1].range + 1e-6)
	end)

	-- Morto não faz nada.
	t.test("a dead monster takes no action", function()
		local perception = sees(3)
		perception.alive = false
		expect.equal(MonsterAI.step(MonsterAI.newState(0), perception, DEF, 0).kind, "Hold")
	end)

	-- Parede entre o monstro e o alvo: pede caminho em vez de andar reto.
	t.test("asks for a path when there is no line of sight", function()
		local perception = sees(20)
		perception.hasLineOfSight = false
		local action = MonsterAI.step(MonsterAI.newState(0), perception, DEF, 0)
		expect.equal(action.kind, "PathTo")
		expect.near((action.position :: Vector3).X, 20)
		perception.hasLineOfSight = true
		expect.equal(MonsterAI.step(MonsterAI.newState(0), perception, DEF, 0).kind, "MoveTo")
	end)

	-- Bug: as técnicas alcançam mais longe (55–60) que o aggro (40–50), e o monstro ficava parado
	-- apanhando de quem atirava de fora.
	t.describe("aggro memory", function()
		local MEMORY = MonsterConfig.AGGRO_MEMORY

		local function hitFrom(x: number, lastHitAt: number?): MonsterAI.Perception
			local perception = sees(x)
			perception.targetLastHitAt = lastHitAt
			return perception
		end

		t.test("canTarget: in aggro always, beyond it only while the hit is recent (edges included)", function()
			expect.truthy(MonsterAI.canTarget(40, 40, nil, 100))
			expect.falsy(MonsterAI.canTarget(40.01, 40, nil, 100))
			expect.truthy(MonsterAI.canTarget(60, 40, 100, 100))
			expect.truthy(MonsterAI.canTarget(60, 40, 100, 100 + MEMORY))
			expect.falsy(MonsterAI.canTarget(60, 40, 100, 100.01 + MEMORY))
		end)

		t.test("chases who hit it from beyond the aggro range, then forgets", function()
			local state = MonsterAI.newState(0)
			expect.equal(MonsterAI.step(state, hitFrom(60, nil), DEF, 0).kind, "Idle")
			expect.equal(MonsterAI.step(state, hitFrom(60, 1), DEF, 1).kind, "MoveTo")
			expect.equal(state.targetId, 7)
			expect.equal(MonsterAI.step(state, hitFrom(60, 1), DEF, 1.5 + MEMORY).kind, "Idle")
			expect.equal(state.targetId, nil)
		end)

		-- A coleira vence a memória, e quem está voltando para casa ignora quem o acerta.
		t.test("the leash still wins, and a returning monster ignores hits", function()
			local state = MonsterAI.newState(0)
			local perception = hitFrom(60, 1)
			perception.homePosition = at(-(MonsterConfig.LEASH_RADIUS + 1))
			expect.equal(MonsterAI.step(state, perception, DEF, 1).kind, "ReturnHome")
			perception.homePosition = at(-20)
			expect.equal(MonsterAI.step(state, perception, DEF, 1.1).kind, "ReturnHome")
			expect.equal(state.targetId, nil)
		end)
	end)

	t.describe("leash", function()
		local LEASH = MonsterConfig.LEASH_RADIUS
		local ARRIVE = MonsterConfig.HOME_ARRIVE_RADIUS

		local function away(selfX: number, targetX: number?): MonsterAI.Perception
			return {
				alive = true,
				selfPosition = at(selfX),
				targetId = if targetX then 7 else nil,
				targetPosition = if targetX then at(targetX) else nil,
				homePosition = Vector3.zero,
			}
		end

		-- Dentro da coleira (borda incluída): persegue normalmente.
		t.test("chases normally up to the leash edge", function()
			expect.equal(MonsterAI.step(MonsterAI.newState(0), away(LEASH, LEASH + 10), DEF, 0).kind, "MoveTo")
		end)

		-- Além da coleira: larga o alvo e volta para casa.
		t.test("gives up and returns home beyond the leash", function()
			local state = MonsterAI.newState(0)
			local action = MonsterAI.step(state, away(LEASH + 0.01, LEASH + 10), DEF, 0)
			expect.equal(action.kind, "ReturnHome")
			expect.equal(action.position, Vector3.zero)
			expect.equal(state.phase, "Return")
			expect.equal(state.targetId, nil)
		end)

		-- Voltando, ignora alvos enquanto o monstro ainda está além da coleira, mesmo dentro do aggro.
		t.test("ignores targets while returning from beyond the leash", function()
			local state = MonsterAI.newState(0)
			MonsterAI.step(state, away(LEASH + 1, LEASH + 10), DEF, 0)
			expect.equal(MonsterAI.step(state, away(LEASH + 5, LEASH + 7), DEF, 1).kind, "ReturnHome")
			expect.equal(state.phase, "Return")
		end)

		-- Dentro da coleira de novo, um jogador ao alcance (também dentro dela) volta a ser perseguido
		-- no caminho de casa; ao perdê-lo, o monstro retoma a volta.
		t.test("a player in range inside the leash is chased again on the way home", function()
			local state = MonsterAI.newState(0)
			MonsterAI.step(state, away(LEASH + 1, LEASH + 10), DEF, 0)
			local action = MonsterAI.step(state, away(20, 22), DEF, 1)
			expect.equal(action.kind, "BeginWindup")
			expect.equal(state.targetId, 7)
			-- O golpe já avisado acontece antes de o monstro poder largar o alvo.
			expect.equal(MonsterAI.step(state, away(20, 22), DEF, 2).kind, "Strike")
			-- Perdeu o alvo de novo (fora do aggro): depois do delay volta para casa.
			expect.equal(MonsterAI.step(state, away(20), DEF, 20).kind, "Idle")
			expect.equal(MonsterAI.step(state, away(20), DEF, 20 + MonsterConfig.RETURN_HOME_DELAY).kind, "ReturnHome")
		end)

		-- O jogador também precisa estar dentro da coleira: senão o monstro seria arrastado para longe.
		t.test("a player beyond the leash is still ignored on the way home", function()
			local state = MonsterAI.newState(0)
			MonsterAI.step(state, away(LEASH + 1, LEASH + 10), DEF, 0)
			-- Monstro dentro da coleira (60), jogador a 15 dele mas fora dela (75).
			expect.equal(MonsterAI.step(state, away(LEASH - 10, LEASH + 5), DEF, 1).kind, "ReturnHome")
		end)

		-- Bordas da coleira: monstro ou jogador exatamente nela ainda valem (a regra é "além de").
		t.test("the leash edge itself still counts as inside", function()
			local state = MonsterAI.newState(0)
			MonsterAI.step(state, away(LEASH + 1, LEASH + 10), DEF, 0)
			expect.equal(MonsterAI.step(state, away(LEASH, LEASH - 20), DEF, 1).kind, "MoveTo")
		end)

		-- Chegar em casa (borda incluída) volta a aceitar alvo no mesmo passo.
		t.test("arriving home accepts a target in the same step", function()
			local state = MonsterAI.newState(0)
			MonsterAI.step(state, away(LEASH + 1, LEASH + 10), DEF, 0)
			local home = MonsterAI.step(state, away(ARRIVE, ARRIVE + 3), DEF, 2)
			expect.equal(home.kind, "BeginWindup")
		end)

		-- Chegou em casa sem ninguém por perto: Idle.
		t.test("idles once home with no target", function()
			local state = MonsterAI.newState(0)
			MonsterAI.step(state, away(LEASH + 1), DEF, 0)
			expect.equal(MonsterAI.step(state, away(0), DEF, 1).kind, "Idle")
			expect.equal(state.phase, "Idle")
		end)

		-- Perdeu o alvo perto de casa (dentro da coleira): espera o tempo e volta andando.
		t.test("returns home after losing the target for RETURN_HOME_DELAY", function()
			local DELAY = MonsterConfig.RETURN_HOME_DELAY
			local state = MonsterAI.newState(0)
			-- Persegue, depois perde o alvo (longe de casa mas dentro da coleira).
			expect.equal(MonsterAI.step(state, away(30, 40), DEF, 0).kind, "MoveTo")
			expect.equal(MonsterAI.step(state, away(30), DEF, 1).kind, "Idle")
			-- A espera conta da hora em que perdeu o alvo (t = 1), com borda incluída.
			expect.equal(MonsterAI.step(state, away(30), DEF, 1 + DELAY - 0.01).kind, "Idle")
			local action = MonsterAI.step(state, away(30), DEF, 1 + DELAY)
			expect.equal(action.kind, "ReturnHome")
			expect.equal(action.position, Vector3.zero)
		end)

		-- No caminho de volta um alvo novo é aceito (a fase não virou Return).
		t.test("a target that appears on the way home is chased again", function()
			local state = MonsterAI.newState(0)
			MonsterAI.step(state, away(30), DEF, 0)
			expect.equal(MonsterAI.step(state, away(30), DEF, MonsterConfig.RETURN_HOME_DELAY).kind, "ReturnHome")
			expect.equal(MonsterAI.step(state, away(30, 40), DEF, MonsterConfig.RETURN_HOME_DELAY + 0.1).kind, "MoveTo")
			expect.equal(state.phase, "Chase")
		end)

		-- Já em casa (dentro do raio de chegada) fica parado, por mais tempo que passe.
		t.test("a monster already home stays idle forever", function()
			local state = MonsterAI.newState(0)
			expect.equal(MonsterAI.step(state, away(ARRIVE), DEF, 1000).kind, "Idle")
			expect.equal(MonsterAI.step(state, away(0), DEF, 2000).kind, "Idle")
		end)

		-- Voltar só vale com casa conhecida.
		t.test("without a home it just idles", function()
			local perception = away(30)
			perception.homePosition = nil
			expect.equal(MonsterAI.step(MonsterAI.newState(0), perception, DEF, 1000).kind, "Idle")
		end)

		-- Sem casa (nil): sem coleira.
		t.test("no home means no leash", function()
			local perception = away(LEASH * 3, LEASH * 3 + 10)
			perception.homePosition = nil
			expect.equal(MonsterAI.step(MonsterAI.newState(0), perception, DEF, 0).kind, "MoveTo")
		end)
	end)

	-- Sem linha de visão, mesmo no alcance, não ataca: pede caminho.
	t.test("does not attack without line of sight, even in range", function()
		local perception = sees(3)
		perception.hasLineOfSight = false
		local action = MonsterAI.step(MonsterAI.newState(0), perception, DEF, 0)
		expect.equal(action.kind, "PathTo")
	end)

	-- Persegue até a fração do alcance do primeiro ataque.
	t.test("chases with a stop distance inside the attack range", function()
		local action = MonsterAI.step(MonsterAI.newState(0), sees(20), DEF, 0)
		expect.near(action.stop :: number, DEF.attacks[1].range * MonsterConfig.ATTACK_STOP_FRACTION)
	end)

	t.describe("attack choice", function()
		local TWO: any = {
			behavior = "Melee",
			aggroRange = 40,
			attacks = {
				{ id = "Big", shape = "Circle", range = 5, radius = 5, windup = 1, recovery = 0, cooldown = 10 },
				{ id = "Small", shape = "Circle", range = 8, radius = 2, windup = 1, recovery = 0, cooldown = 1 },
			},
		}

		-- O primeiro pronto e no alcance, em ordem de prioridade.
		t.test("picks the first ready attack in range, in priority order", function()
			local state = MonsterAI.newState(0)
			expect.equal((MonsterAI.chooseAttack(state, TWO, 4, 0)), 1)
			-- Fora do alcance do primeiro, dentro do segundo.
			expect.equal((MonsterAI.chooseAttack(state, TWO, 7, 0)), 2)
			-- Fora de todos: nenhum, e persegue pelo primeiro.
			local start, approach = MonsterAI.chooseAttack(state, TWO, 9, 0)
			expect.equal(start, nil)
			expect.equal(approach, 1)
		end)

		-- Em recarga, passa para o próximo; recarga por ataque, borda incluída.
		t.test("skips an attack on cooldown, with per-attack cooldowns", function()
			local state = MonsterAI.newState(0)
			state.lastUse[1] = 0
			expect.equal((MonsterAI.chooseAttack(state, TWO, 4, 5)), 2)
			expect.equal((MonsterAI.chooseAttack(state, TWO, 4, 9.99)), 2)
			expect.equal((MonsterAI.chooseAttack(state, TWO, 4, 10)), 1)
		end)

		-- Velocidade de ataque (mod Acelerado) divide a recarga.
		t.test("attack speed divides the cooldown", function()
			local state = MonsterAI.newState(0)
			state.lastUse[1] = 0
			expect.falsy(MonsterAI.isReady(state, TWO, 1, 4.99, 2))
			expect.truthy(MonsterAI.isReady(state, TWO, 1, 5, 2))
		end)

		-- O aviso usa o ataque escolhido e guarda o uso só dele.
		t.test("the windup uses the chosen attack and records only its use", function()
			local state = MonsterAI.newState(0)
			state.lastUse[1] = 0
			local action = MonsterAI.step(state, sees(4), TWO, 5)
			expect.equal(action.kind, "BeginWindup")
			expect.equal(action.attackIndex, 2)
			expect.equal(state.lastUse[2], 5)
			expect.equal(state.lastUse[1], 0)
		end)
	end)

	t.describe("ranged kiting", function()
		local RANGED: any = {
			behavior = "Ranged",
			aggroRange = 45,
			preferredRange = 20,
			attacks = {
				{
					id = "Spit",
					shape = "Projectile",
					range = 30,
					radius = 1,
					length = 40,
					speed = 20,
					windup = 1,
					recovery = 0,
					cooldown = 5,
				},
			},
		}

		local function onCooldown(): MonsterAI.AIState
			local state = MonsterAI.newState(0)
			state.lastUse[1] = 0
			return state
		end

		-- Perto demais e sem poder atirar: foge até a distância preferida.
		t.test("retreats to the preferred range when too close and on cooldown", function()
			local action = MonsterAI.step(onCooldown(), sees(10), RANGED, 1)
			expect.equal(action.kind, "MoveTo")
			-- Alvo em x=10, monstro em 0: foge para o lado oposto, a 20 do alvo.
			expect.near((action.position :: Vector3).X, -10)
			expect.equal(action.stop, 0)
		end)

		-- Exatamente na distância preferida: não foge (segura).
		t.test("holds exactly at the preferred range", function()
			expect.equal(MonsterAI.step(onCooldown(), sees(20), RANGED, 1).kind, "Hold")
			expect.equal(MonsterAI.step(onCooldown(), sees(19.99), RANGED, 1).kind, "MoveTo")
		end)

		-- Entre a preferida e o alcance, segura; além do alcance, aproxima parando na preferida.
		t.test("holds inside its range and approaches to the preferred range beyond it", function()
			expect.equal(MonsterAI.step(onCooldown(), sees(30), RANGED, 1).kind, "Hold")
			local approach = MonsterAI.step(onCooldown(), sees(35), RANGED, 1)
			expect.equal(approach.kind, "MoveTo")
			expect.near((approach.position :: Vector3).X, 35)
			expect.equal(approach.stop, 20)
		end)

		-- Pronto para atirar, atira mesmo com o alvo perto (atacar vem antes de fugir).
		t.test("shoots when ready even if the target is close", function()
			local action = MonsterAI.step(MonsterAI.newState(0), sees(5), RANGED, 0)
			expect.equal(action.kind, "BeginWindup")
			-- A trajetória vai até o alcance do projétil, na direção do alvo.
			expect.near((action.position :: Vector3).X, 40)
			expect.near((action.direction :: Vector3).X, 1)
		end)
	end)

	t.describe("lunge", function()
		local LUNGER: any = {
			behavior = "Lunge",
			aggroRange = 40,
			attacks = {
				{
					id = "Pounce",
					shape = "Line",
					range = 9,
					radius = 1.5,
					length = 11,
					lunge = 10,
					dashSpeed = 50,
					windup = 0.5,
					recovery = 0.5,
					cooldown = 2,
				},
			},
		}

		-- A faixa vai do monstro até `length` na direção do alvo, mesmo com o alvo mais perto,
		-- e o golpe sai travado (origem e direção) mesmo se o alvo fugir.
		t.test("locks a full-length line toward the target and strikes along it", function()
			local state = MonsterAI.newState(0)
			local begin = MonsterAI.step(state, sees(4), LUNGER, 0)
			expect.equal(begin.kind, "BeginWindup")
			expect.near((begin.position :: Vector3).X, 11)
			expect.equal(begin.origin, Vector3.zero)
			local strike = MonsterAI.step(state, sees(-20), LUNGER, 0.5)
			expect.equal(strike.kind, "Strike")
			expect.equal(strike.attackIndex, 1)
			expect.near((strike.direction :: Vector3).X, 1)
			expect.near((strike.position :: Vector3).X, 11)
		end)

		-- Recupera pelo tempo do próprio ataque.
		t.test("recovers for the attack's own recovery time", function()
			local state = MonsterAI.newState(0)
			MonsterAI.step(state, sees(4), LUNGER, 0)
			MonsterAI.step(state, sees(4), LUNGER, 0.5)
			expect.equal(MonsterAI.step(state, sees(20), LUNGER, 0.99).kind, "Hold")
			expect.equal(MonsterAI.step(state, sees(20), LUNGER, 1).kind, "MoveTo")
		end)
	end)

	t.describe("boss", function()
		local BOSS: any = {
			behavior = "Boss",
			aggroRange = 50,
			attacks = {
				{ id = "Slam", shape = "Circle", range = 10, radius = 8, windup = 1, recovery = 0, cooldown = 1 },
				{
					id = "Nova",
					shape = "Nova",
					range = 40,
					radius = 1,
					length = 45,
					count = 8,
					windup = 2,
					recovery = 0,
					cooldown = 2,
				},
			},
			boss = {
				enrageThreshold = 0.5,
				enrageWindupMultiplier = 0.5,
				rotation = { "Slam", "Nova" },
				enragedRotation = { "Slam", "Slam", "Nova" },
			},
		}

		local function bossSees(x: number, health: number?): MonsterAI.Perception
			local perception = sees(x)
			perception.healthFraction = health
			return perception
		end

		-- Segue a rotação: o ataque da vez guia a perseguição; não pula para outro no alcance.
		t.test("follows the rotation and chases for the attack in turn", function()
			local state = MonsterAI.newState(0)
			-- Slam é a vez e o alvo está a 30: persegue (mesmo com Nova no alcance).
			local chase = MonsterAI.step(state, bossSees(30), BOSS, 0)
			expect.equal(chase.kind, "MoveTo")
			expect.near(chase.stop :: number, 10 * MonsterConfig.ATTACK_STOP_FRACTION)
			-- Perto: Slam; depois a vez é do Nova.
			local slam = MonsterAI.step(state, bossSees(5), BOSS, 0)
			expect.equal(slam.attackIndex, 1)
			MonsterAI.step(state, bossSees(5), BOSS, 1) -- golpe
			local nova = MonsterAI.step(state, bossSees(30), BOSS, 1.1)
			expect.equal(nova.kind, "BeginWindup")
			expect.equal(nova.attackIndex, 2)
			expect.equal(nova.duration, 2)
		end)

		-- Em fúria (≤ 50%): aviso encurtado e rotação com a pancada extra.
		t.test("enraged windups are shorter and the rotation changes", function()
			local state = MonsterAI.newState(0)
			local first = MonsterAI.step(state, bossSees(5, 0.5), BOSS, 0)
			expect.equal(first.attackIndex, 1)
			expect.near(first.duration :: number, 0.5)
			MonsterAI.step(state, bossSees(5, 0.5), BOSS, 0.5) -- golpe
			-- Na rotação de fúria a segunda vez também é Slam (recarga de 1 s desde 0).
			local second = MonsterAI.step(state, bossSees(5, 0.5), BOSS, 1)
			expect.equal(second.kind, "BeginWindup")
			expect.equal(second.attackIndex, 1)
		end)

		-- Vida acima do limiar: avisos normais.
		t.test("keeps normal windups above the threshold", function()
			local action = MonsterAI.step(MonsterAI.newState(0), bossSees(5, 0.51), BOSS, 0)
			expect.near(action.duration :: number, 1)
		end)
	end)
end
