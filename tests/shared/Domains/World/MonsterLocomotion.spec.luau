--!strict
-- Animação de locomoção dos monstros: parado/andando e ritmo da caminhada.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MonsterLocomotion = require(ReplicatedStorage.Shared.Domains.World.MonsterLocomotion)

return function(t: any)
	local expect = t.expect
	local MIN = MonsterLocomotion.MIN_WALK_SPEED

	-- Abaixo do mínimo é Idle; no mínimo exato já é Walk.
	t.test("pick is Idle below the minimum and Walk from exactly the minimum", function()
		expect.equal(MonsterLocomotion.pick(0), "Idle")
		expect.equal(MonsterLocomotion.pick(MIN - 0.01), "Idle")
		expect.equal(MonsterLocomotion.pick(MIN), "Walk")
		expect.equal(MonsterLocomotion.pick(12), "Walk")
	end)

	-- Ritmo proporcional à velocidade, preso entre os limites.
	t.test("walk playback follows speed and is clamped", function()
		expect.equal(MonsterLocomotion.walkPlaybackSpeed(MonsterLocomotion.AUTHORED_WALK_SPEED), 1)
		expect.equal(MonsterLocomotion.walkPlaybackSpeed(12), 12 / MonsterLocomotion.AUTHORED_WALK_SPEED)
		expect.equal(MonsterLocomotion.walkPlaybackSpeed(0), MonsterLocomotion.MIN_PLAYBACK)
		expect.equal(MonsterLocomotion.walkPlaybackSpeed(1000), MonsterLocomotion.MAX_PLAYBACK)
	end)

	-- Estado do snapshot → animação; sem animação de ataque, o aviso fica parado.
	t.test("trackFor maps snapshot states and falls back without an attack animation", function()
		expect.equal(MonsterLocomotion.trackFor("Move", true), "Walk")
		expect.equal(MonsterLocomotion.trackFor("Idle", true), "Idle")
		expect.equal(MonsterLocomotion.trackFor("Windup", true), "Attack")
		expect.equal(MonsterLocomotion.trackFor("Windup", false), "Idle")
		expect.equal(MonsterLocomotion.trackFor("Recover", true), "Idle")
	end)
end
