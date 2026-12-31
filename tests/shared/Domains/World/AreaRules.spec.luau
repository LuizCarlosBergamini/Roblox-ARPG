--!strict
-- Luta do chefe (máquina de estados da área), região da arena, portão e formação dos pacotes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AreaRules = require(ReplicatedStorage.Shared.Domains.World.AreaRules)

-- Config fixa do teste: independe do balanceamento em Data/.
local CONFIG = { resetDelay = 10 }

local function input(engaged: boolean, dead: boolean, inside: { number }): AreaRules.AreaInput
	return { bossEngaged = engaged, bossDead = dead, inside = inside }
end

return function(t: any)
	local expect = t.expect

	t.describe("gate progress", function()
		t.test("rounds the required packs up and stays within the total", function()
			expect.equal(AreaRules.packsRequired(10, 0.6), 6)
			expect.equal(AreaRules.packsRequired(14, 0.6), 9)
			expect.equal(AreaRules.packsRequired(10, 0.7), 7)
			expect.equal(AreaRules.packsRequired(0, 0.6), 0)
			expect.equal(AreaRules.packsRequired(3, 2), 3)
		end)

		t.test("a sealed gate is closed and solid for everyone", function()
			local locked, solid = AreaRules.gateFor("Idle", {}, 1, true)
			expect.truthy(locked)
			expect.truthy(solid)
			locked, solid = AreaRules.gateFor("Idle", {}, 1, false)
			expect.falsy(locked)
			expect.falsy(solid)
		end)
	end)

	t.describe("step", function()
		-- Chefe pegou alvo com alguém na arena: a luta começa com quem está dentro.
		t.test("engages when the boss has a target and someone is inside", function()
			local state = AreaRules.newState(0)
			expect.equal(AreaRules.step(state, input(true, false, { 1, 2 }), CONFIG, 1), "Engaged")
			expect.equal(state.phase, "BossEngaged")
			expect.deepEqual(AreaRules.participantList(state), { 1, 2 })
		end)

		-- O chefe atraído por alguém do lado de fora não fecha o portão sem ninguém dentro.
		t.test("does not engage with nobody inside", function()
			local state = AreaRules.newState(0)
			expect.equal(AreaRules.step(state, input(true, false, {}), CONFIG, 1), nil)
			expect.equal(state.phase, "Idle")
		end)

		-- Gente na arena com o chefe parado (sem alvo): nada acontece.
		t.test("does not engage while the boss has no target", function()
			local state = AreaRules.newState(0)
			expect.equal(AreaRules.step(state, input(false, false, { 1 }), CONFIG, 1), nil)
			expect.equal(state.phase, "Idle")
		end)

		-- Quem entra depois vira participante (uma vez só).
		t.test("late joiners become participants once", function()
			local state = AreaRules.newState(0)
			AreaRules.step(state, input(true, false, { 1 }), CONFIG, 1)
			expect.equal(AreaRules.step(state, input(true, false, { 1, 3 }), CONFIG, 2), "Joined")
			expect.deepEqual(AreaRules.participantList(state), { 1, 3 })
			expect.equal(AreaRules.step(state, input(true, false, { 1, 3 }), CONFIG, 3), nil)
		end)

		-- Todos os participantes morreram: o chefe reinicia e a área volta a Idle.
		t.test("all participants dead resets the boss", function()
			local state = AreaRules.newState(0)
			AreaRules.step(state, input(true, false, { 1, 2 }), CONFIG, 1)
			AreaRules.leave(state, 1)
			expect.equal(AreaRules.step(state, input(true, false, { 2 }), CONFIG, 2), nil)
			AreaRules.leave(state, 2)
			expect.equal(AreaRules.step(state, input(true, false, {}), CONFIG, 3), "BossReset")
			expect.equal(state.phase, "Idle")
			expect.deepEqual(AreaRules.participantList(state), {})
		end)

		-- Um participante vivo, mesmo fora (escapou), segura a luta: ele volta para dentro.
		t.test("a living participant outside keeps the fight going", function()
			local state = AreaRules.newState(0)
			AreaRules.step(state, input(true, false, { 1 }), CONFIG, 1)
			expect.equal(AreaRules.step(state, input(true, false, {}), CONFIG, 2), nil)
			expect.equal(state.phase, "BossEngaged")
		end)

		-- Chefe morto: vitória; a área reinicia exatamente em resetDelay (borda incluída).
		t.test("victory resets the area exactly after resetDelay", function()
			local state = AreaRules.newState(0)
			AreaRules.step(state, input(true, false, { 1 }), CONFIG, 1)
			expect.equal(AreaRules.step(state, input(false, true, { 1 }), CONFIG, 5), "Victory")
			expect.equal(state.phase, "BossDefeated")
			expect.equal(AreaRules.step(state, input(false, true, { 1 }), CONFIG, 14.999), nil)
			expect.equal(AreaRules.step(state, input(false, true, {}), CONFIG, 15), "AreaReset")
			expect.equal(state.phase, "Idle")
			expect.deepEqual(AreaRules.participantList(state), {})
		end)

		-- Chefe morto de longe sem nunca pegar alvo: também é vitória.
		t.test("a boss killed while idle is still a victory", function()
			local state = AreaRules.newState(0)
			expect.equal(AreaRules.step(state, input(false, true, { 4 }), CONFIG, 1), "Victory")
			expect.deepEqual(AreaRules.participantList(state), { 4 })
		end)

		-- Depois da vitória, entrar na arena não reabre a luta até o reinício.
		t.test("nobody joins after victory", function()
			local state = AreaRules.newState(0)
			AreaRules.step(state, input(true, false, { 1 }), CONFIG, 1)
			AreaRules.step(state, input(false, true, { 1 }), CONFIG, 2)
			expect.equal(AreaRules.step(state, input(true, false, { 1, 2 }), CONFIG, 3), nil)
			expect.deepEqual(AreaRules.participantList(state), { 1 })
		end)

		-- resetDelay zero: reinicia no passo seguinte à vitória.
		t.test("zero resetDelay resets on the next step", function()
			local state = AreaRules.newState(0)
			AreaRules.step(state, input(false, true, {}), { resetDelay = 0 }, 1)
			expect.equal(AreaRules.step(state, input(false, false, {}), { resetDelay = 0 }, 1), "AreaReset")
		end)
	end)

	t.describe("participants", function()
		-- Sair ou morrer remove; remover quem não é participante não quebra.
		t.test("leave removes and tolerates strangers", function()
			local state = AreaRules.newState(0)
			AreaRules.step(state, input(true, false, { 1, 2 }), CONFIG, 1)
			AreaRules.leave(state, 2)
			AreaRules.leave(state, 99)
			expect.truthy(AreaRules.isParticipant(state, 1))
			expect.falsy(AreaRules.isParticipant(state, 2))
		end)

		-- Fugitivos: participantes fora da arena, só durante a luta.
		t.test("escapees are participants outside, only while engaged", function()
			local state = AreaRules.newState(0)
			expect.deepEqual(AreaRules.escapees(state, {}), {})
			AreaRules.step(state, input(true, false, { 1, 2, 3 }), CONFIG, 1)
			expect.deepEqual(AreaRules.escapees(state, { 2 }), { 1, 3 })
			AreaRules.step(state, input(false, true, { 2 }), CONFIG, 2)
			expect.deepEqual(AreaRules.escapees(state, {}), {})
		end)
	end)

	t.describe("gate", function()
		-- Fechado para todos na luta, sólido só para participantes.
		t.test("locked for everyone, solid only for participants", function()
			local locked, solid = AreaRules.gateFor("BossEngaged", { 1, 2 }, 2)
			expect.truthy(locked)
			expect.truthy(solid)
			locked, solid = AreaRules.gateFor("BossEngaged", { 1, 2 }, 3)
			expect.truthy(locked)
			expect.falsy(solid)
		end)

		t.test("open outside the fight", function()
			for _, phase in { "Idle", "BossDefeated" } do
				local locked, solid = AreaRules.gateFor(phase, { 1 }, 1)
				expect.falsy(locked)
				expect.falsy(solid)
			end
		end)
	end)

	-- Portal de volta ao hub: aparece na vitória e some quando a área reinicia.
	t.test("the boss portal is open only after the victory", function()
		expect.falsy(AreaRules.bossPortalOpen("Idle"))
		expect.falsy(AreaRules.bossPortalOpen("BossEngaged"))
		expect.truthy(AreaRules.bossPortalOpen("BossDefeated"))
	end)

	t.describe("region", function()
		local REGION = CFrame.new(100, 5, -50)
		local SIZE = Vector3.new(20, 10, 40)

		-- Bordas contam como dentro; um pouco além, fora. A altura não importa.
		t.test("edges are inside, height is ignored", function()
			expect.truthy(AreaRules.isInsideRegion(REGION, SIZE, Vector3.new(110, 5, -50)))
			expect.truthy(AreaRules.isInsideRegion(REGION, SIZE, Vector3.new(90, 5, -70)))
			expect.falsy(AreaRules.isInsideRegion(REGION, SIZE, Vector3.new(110.01, 5, -50)))
			expect.falsy(AreaRules.isInsideRegion(REGION, SIZE, Vector3.new(100, 5, -70.01)))
			expect.truthy(AreaRules.isInsideRegion(REGION, SIZE, Vector3.new(100, 500, -50)))
		end)

		-- Região girada: usa o espaço local da caixa.
		t.test("rotated region uses local space", function()
			local rotated = CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(90), 0)
			local size = Vector3.new(40, 10, 4)
			expect.truthy(AreaRules.isInsideRegion(rotated, size, Vector3.new(0, 0, 19)))
			expect.falsy(AreaRules.isInsideRegion(rotated, size, Vector3.new(19, 0, 0)))
		end)

		-- Bug: dava para matar o chefe de fora da arena, de onde ele não reagia.
		t.test("only participants and players inside the arena can damage the boss", function()
			local inside, outside = Vector3.new(100, 5, -50), Vector3.new(100, 5, -20)
			expect.truthy(AreaRules.canDamageBoss(false, REGION, SIZE, inside))
			expect.falsy(AreaRules.canDamageBoss(false, REGION, SIZE, outside))
			-- Participante fora da arena por um instante continua na luta.
			expect.truthy(AreaRules.canDamageBoss(true, REGION, SIZE, outside))
			expect.truthy(AreaRules.canDamageBoss(true, REGION, SIZE, inside))
		end)

		-- clampInside traz o ponto para dentro com margem e mantém a altura.
		t.test("clampInside pulls the point inside with a margin", function()
			local point = AreaRules.clampInside(REGION, SIZE, Vector3.new(130, 7, -50), 4)
			expect.near(point.X, 106)
			expect.near(point.Y, 7)
			expect.near(point.Z, -50)
			expect.truthy(AreaRules.isInsideRegion(REGION, SIZE, point))
		end)

		t.test("clampInside keeps a point already inside", function()
			local point = AreaRules.clampInside(REGION, SIZE, Vector3.new(101, 3, -55), 4)
			expect.near((point - Vector3.new(101, 3, -55)).Magnitude, 0)
		end)

		-- Margem maior que a caixa: centro naquele eixo (nunca sai da caixa).
		t.test("clampInside with a huge margin goes to the center", function()
			local point = AreaRules.clampInside(REGION, SIZE, Vector3.new(130, 5, -90), 100)
			expect.near(point.X, 100)
			expect.near(point.Z, -50)
		end)
	end)

	t.describe("packs", function()
		t.test("formation of zero is empty and one is the center", function()
			expect.deepEqual(AreaRules.formation(Vector3.zero, 0, 5), {})
			expect.deepEqual(AreaRules.formation(Vector3.zero, -2, 5), {})
			local single = AreaRules.formation(Vector3.new(1, 2, 3), 1, 5)
			expect.equal(#single, 1)
			expect.near((single[1] - Vector3.new(1, 2, 3)).Magnitude, 0)
		end)

		-- Vários: todos no anel, na mesma altura, sem dois no mesmo lugar.
		t.test("formation of many is a ring of distinct points", function()
			local center = Vector3.new(10, 1, -10)
			local positions = AreaRules.formation(center, 5, 6)
			expect.equal(#positions, 5)
			for index, position in positions do
				expect.near((position - center).Magnitude, 6)
				expect.near(position.Y, 1)
				for other = index + 1, #positions do
					expect.truthy((positions[other] - position).Magnitude > 1)
				end
			end
		end)

		-- Lista de monstros na ordem dos dados, um por unidade; contagem zero some.
		t.test("packRoster expands counts in order", function()
			expect.deepEqual(
				AreaRules.packRoster({ { id = "A", count = 2 }, { id = "B", count = 0 }, { id = "C", count = 1 } }),
				{ "A", "A", "C" }
			)
			expect.deepEqual(AreaRules.packRoster({}), {})
		end)
	end)

	t.describe("pack respawn", function()
		-- Pacote recém-criado: com vivos, sem relógio de limpeza.
		t.test("a fresh pack has living monsters and no clear time", function()
			local pack = AreaRules.newPack(3)
			expect.equal(pack.alive, 3)
			expect.equal(pack.clearedAt, nil)
			expect.falsy(AreaRules.packReady(pack, 1000, 180, false))
		end)

		-- Só o último a morrer marca o instante de limpeza.
		t.test("the last death marks when the pack was cleared", function()
			local pack = AreaRules.newPack(2)
			AreaRules.packKilled(pack, 10)
			expect.equal(pack.alive, 1)
			expect.equal(pack.clearedAt, nil)
			AreaRules.packKilled(pack, 25)
			expect.equal(pack.alive, 0)
			expect.equal(pack.clearedAt, 25)
		end)

		-- Mortes a mais (ex.: o despawn do reinício) não quebram a conta nem mexem no relógio.
		t.test("extra deaths on an empty pack change nothing", function()
			local pack = AreaRules.newPack(1)
			AreaRules.packKilled(pack, 5)
			AreaRules.packKilled(pack, 99)
			expect.equal(pack.alive, 0)
			expect.equal(pack.clearedAt, 5)
		end)

		-- O atraso conta da limpeza; exatamente no limite já vale, um pouco antes não.
		t.test("ready only after the delay, edge included", function()
			local pack = AreaRules.newPack(1)
			AreaRules.packKilled(pack, 100)
			expect.falsy(AreaRules.packReady(pack, 279.9, 180, false))
			expect.truthy(AreaRules.packReady(pack, 280, 180, false))
			expect.truthy(AreaRules.packReady(pack, 500, 180, false))
		end)

		-- Gente por perto adia sem perder o relógio: assim que sair, renasce.
		t.test("a player nearby only postpones the respawn", function()
			local pack = AreaRules.newPack(1)
			AreaRules.packKilled(pack, 0)
			expect.falsy(AreaRules.packReady(pack, 1000, 180, true))
			expect.truthy(AreaRules.packReady(pack, 1000, 180, false))
		end)

		-- Pacote recriado zera o relógio e nunca fica pronto enquanto tem vivos.
		t.test("a respawned pack is not ready until it is cleared again", function()
			local pack = AreaRules.newPack(2)
			AreaRules.packKilled(pack, 0)
			AreaRules.packKilled(pack, 1)
			AreaRules.packSpawned(pack, 2)
			expect.equal(pack.clearedAt, nil)
			expect.falsy(AreaRules.packReady(pack, 10000, 180, false))
		end)

		-- Spawn sem nenhum monstro criado (falha do serviço) não vira "limpo": evita laço de respawn.
		t.test("a spawn that created nothing never becomes ready", function()
			local pack = AreaRules.newPack(0)
			AreaRules.packSpawned(pack, 0)
			expect.falsy(AreaRules.packReady(pack, 10000, 180, false))
		end)

		t.test("anyoneNear uses the XZ plane and an inclusive radius", function()
			local center = Vector3.new(0, 5, 0)
			expect.truthy(AreaRules.anyoneNear(center, { Vector3.new(90, 100, 0) }, 90))
			expect.falsy(AreaRules.anyoneNear(center, { Vector3.new(90.1, 0, 0) }, 90))
			expect.truthy(AreaRules.anyoneNear(center, { Vector3.new(500, 0, 0), Vector3.new(3, 0, 4) }, 5))
			expect.falsy(AreaRules.anyoneNear(center, {}, 90))
		end)
	end)
end
