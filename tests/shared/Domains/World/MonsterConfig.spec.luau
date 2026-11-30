--!strict
-- Invariantes dos parâmetros do runtime de monstros.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)
local MonsterSnapshot = require(ReplicatedStorage.Shared.Domains.World.MonsterSnapshot)

return function(t: any)
	local expect = t.expect
	local C = MonsterConfig

	-- Todo número é positivo (zero travaria ticks, divisões ou o índice espacial).
	t.test("every number is positive", function()
		for name, value in C :: any do
			if type(value) == "number" and value <= 0 then
				error(`{name} = {value} precisa ser positivo`)
			end
		end
	end)

	-- O cliente desenha no passado o bastante para sempre ter dois snapshots para interpolar.
	t.test("interpolation delay covers at least one snapshot interval", function()
		expect.truthy(C.INTERPOLATION_DELAY >= C.SNAPSHOT_INTERVAL)
		-- E guarda snapshots suficientes para cobrir o atraso.
		expect.truthy(C.MAX_SAMPLES * C.SNAPSHOT_INTERVAL > C.INTERPOLATION_DELAY)
	end)

	-- Keyframe nunca mais frequente que o próprio snapshot.
	t.test("keyframe interval is not shorter than the snapshot interval", function()
		expect.truthy(C.KEYFRAME_INTERVAL >= C.SNAPSHOT_INTERVAL)
	end)

	-- Pacote cabe no limite do UnreliableRemoteEvent e leva pelo menos uma entrada.
	t.test("packets fit the unreliable limit and carry entries", function()
		expect.truthy(C.MAX_PACKET_BYTES <= 1000)
		expect.truthy(MonsterSnapshot.capacity(C.MAX_PACKET_BYTES) >= 1)
	end)

	-- Raios coerentes: casa < coleira; parar dentro do alcance (fração ≤ 1).
	t.test("radii and fractions are coherent", function()
		expect.truthy(C.HOME_ARRIVE_RADIUS < C.LEASH_RADIUS)
		expect.truthy(C.ATTACK_STOP_FRACTION <= 1)
		expect.truthy(C.PATH_WAYPOINT_REACH < C.SPATIAL_CELL)
		-- Quem vê o monstro recebe também os avisos dele (fireNear usa o raio de VFX).
		expect.truthy(C.INTEREST_RADIUS <= Constants.VFX_REPLICATION_RADIUS)
	end)

	-- Subir e descer para achar o chão cobre o centro do corpo.
	t.test("ground probe reaches below the root", function()
		expect.truthy(C.GROUND_RISE + C.GROUND_DEPTH > C.ROOT_HEIGHT)
	end)
end
