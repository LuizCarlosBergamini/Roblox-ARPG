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
	-- (O atraso agora é adaptativo: os limites do buffer substituem o antigo INTERPOLATION_DELAY.)
	t.test("interpolation delay covers at least one snapshot interval", function()
		expect.truthy(C.MIN_BUFFER >= C.SNAPSHOT_INTERVAL)
		expect.truthy(C.MAX_BUFFER > C.MIN_BUFFER)
		-- E guarda snapshots suficientes para cobrir o maior atraso.
		expect.truthy(C.MAX_SAMPLES * C.SNAPSHOT_INTERVAL > C.MAX_BUFFER)
	end)

	-- Relógio adaptativo: alfa em (0, 1], velocidade nunca para nem anda para trás, e o pulo só
	-- acontece além do maior buffer (ajuste normal do buffer nunca pula).
	t.test("snapshot clock parameters are coherent", function()
		expect.truthy(C.JITTER_SMOOTHING <= 1)
		expect.truthy(C.CLOCK_SLEW < 1)
		expect.truthy(C.CLOCK_SNAP >= C.MAX_BUFFER)
		expect.truthy(C.GAP_WINDOW >= 1)
	end)

	-- O aquecimento do relógio dura até os atrasos da carga (primeiros pacotes) saírem da janela:
	-- senão o buffer cai depois dele e o relógio volta a levar segundos para alcançar o alvo.
	t.test("clock warm-up outlasts the delay window", function()
		expect.truthy(C.CLOCK_WARMUP >= C.GAP_WINDOW * C.SNAPSHOT_INTERVAL)
		expect.truthy(C.CLOCK_WARMUP <= 5)
	end)

	-- "Parado" = silêncio maior que um envio normal, mas menor que o keyframe dos parados.
	t.test("hold gap sits between the snapshot and keyframe intervals", function()
		expect.truthy(C.HOLD_GAP > C.SNAPSHOT_INTERVAL + C.AI_TICK)
		expect.truthy(C.HOLD_GAP < C.KEYFRAME_INTERVAL)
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
		expect.truthy(C.RETURN_HOME_DELAY > 0)
		expect.truthy(C.ATTACK_STOP_FRACTION <= 1)
		expect.truthy(C.PATH_WAYPOINT_REACH < C.SPATIAL_CELL)
		-- Quem vê o monstro recebe também os avisos dele (fireNear usa o raio de VFX).
		expect.truthy(C.INTEREST_RADIUS <= Constants.VFX_REPLICATION_RADIUS)
	end)

	-- Bug: com 0,4, um monstro (colisor 3 x 3) que girava parado ficava atravessável ao andar.
	t.test("collider release tolerates a monster turning on the spot", function()
		local cornerReach = 1.5 * (math.sqrt(2) - 1)
		expect.truthy(C.COLLIDER_RELEASE > cornerReach)
		expect.truthy(C.COLLIDER_RELEASE < 1.5) -- menos que meio colisor: ainda solta quem está dentro
	end)

	-- Subir e descer para achar o chão cobre o centro do corpo.
	t.test("ground probe reaches below the root", function()
		expect.truthy(C.GROUND_RISE + C.GROUND_DEPTH > C.ROOT_HEIGHT)
	end)
end
