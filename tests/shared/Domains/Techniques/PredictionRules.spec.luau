--!strict
-- Previsão do próprio lançamento: o cliente desenha na hora e reconhece o eco do servidor.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PredictionRules = require(ReplicatedStorage.Shared.Domains.Techniques.PredictionRules)
local PredictionConfig = require(ReplicatedStorage.Shared.Domains.Techniques.Data.PredictionConfig)
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)

-- Config fixa do teste: independe do balanceamento em Data/.
local CFG: PredictionConfig.PredictionConfig = {
	ttl = 2,
	maxCastId = 3,
	matchAngle = math.rad(3),
	adoptOffset = 1.5,
}

local ME = 7
local OTHER = 8
local FORWARD = Vector3.new(0, 0, -1)

local function rotated(degrees: number): Vector3
	return CFrame.fromAxisAngle(Vector3.yAxis, math.rad(degrees)):VectorToWorldSpace(FORWARD)
end

return function(t: any)
	local expect = t.expect

	t.describe("book", function()
		-- Confirmado: o eco do servidor do meu lançamento pendente não é desenhado de novo.
		t.test("the server echo of my pending cast is recognized", function()
			local book = PredictionRules.new()
			local id = PredictionRules.begin(book, 10, CFG)
			expect.truthy(PredictionRules.isOwnEcho(book, id, ME, ME, 10.2))
			-- Vários eventos do mesmo lançamento (golpe + projéteis + feixes): todos reconhecidos.
			expect.truthy(PredictionRules.isOwnEcho(book, id, ME, ME, 10.5))
		end)

		-- Eventos que NÃO são eco: outro jogador com o mesmo número, clone (castId nil), id
		-- desconhecido, ou eu ainda sem id de combatente.
		t.test("other players, echo clones and unknown ids are drawn normally", function()
			local book = PredictionRules.new()
			local id = PredictionRules.begin(book, 10, CFG)
			expect.falsy(PredictionRules.isOwnEcho(book, id, OTHER, ME, 10.1))
			expect.falsy(PredictionRules.isOwnEcho(book, nil, ME, ME, 10.1))
			expect.falsy(PredictionRules.isOwnEcho(book, id + 1, ME, ME, 10.1))
			expect.falsy(PredictionRules.isOwnEcho(book, id, ME, nil, 10.1))
			expect.falsy(PredictionRules.isOwnEcho(book, id, nil, ME, 10.1))
		end)

		-- Recusado: sai do livro na hora (um evento atrasado dele é desenhado normalmente).
		t.test("a rejected cast is settled", function()
			local book = PredictionRules.new()
			local id = PredictionRules.begin(book, 10, CFG)
			expect.truthy(PredictionRules.settle(book, id, 10.1))
			expect.falsy(PredictionRules.isPending(book, id, 10.1))
			expect.falsy(PredictionRules.settle(book, id, 10.2))
			expect.falsy(PredictionRules.settle(book, nil, 10.2))
		end)

		-- Expirado: passado o ttl (borda incluída) o id não é mais reconhecido e o prune o apaga.
		t.test("a cast expires after ttl", function()
			local book = PredictionRules.new()
			local id = PredictionRules.begin(book, 10, CFG)
			expect.truthy(PredictionRules.isPending(book, id, 11.99))
			expect.falsy(PredictionRules.isPending(book, id, 12))
			expect.falsy(PredictionRules.isOwnEcho(book, id, ME, ME, 12.5))
			PredictionRules.prune(book, 12)
			expect.equal(book.pending[id], nil)
		end)

		-- O prune só apaga os expirados.
		t.test("prune keeps pending casts", function()
			local book = PredictionRules.new()
			local old = PredictionRules.begin(book, 10, CFG)
			local fresh = PredictionRules.begin(book, 11.5, CFG)
			PredictionRules.prune(book, 12.5)
			expect.equal(book.pending[old], nil)
			expect.truthy(PredictionRules.isPending(book, fresh, 12.5))
		end)

		-- Ids crescem e voltam a 1 depois de maxCastId (nunca 0 nem acima do limite do schema).
		t.test("ids wrap within 1..maxCastId", function()
			local book = PredictionRules.new()
			local ids = {}
			for _ = 1, 4 do
				table.insert(ids, PredictionRules.begin(book, 10, CFG))
			end
			expect.equal(ids[1], 1)
			expect.equal(ids[3], 3)
			expect.equal(ids[4], 1)
		end)
	end)

	t.describe("energy", function()
		-- Bug: usar uma técnica recusada com a energia cheia gastava a energia prevista e ela nunca
		-- voltava; repetindo, todas as técnicas travavam por falta de energia.
		t.test("a refused cast gives its predicted cost back", function()
			local ledger: PredictionRules.EnergyLedger = {}
			PredictionRules.spendEnergy(ledger, 1, 30, 10, CFG)
			expect.equal(PredictionRules.reconcileEnergy(ledger, 100, 1, 10.2), 100)
			expect.equal(#ledger, 0)
		end)

		-- A recusa do 1º chega com o 2º ainda a caminho: só o custo do 2º continua descontado.
		t.test("casts still in flight stay discounted", function()
			local ledger: PredictionRules.EnergyLedger = {}
			PredictionRules.spendEnergy(ledger, 1, 30, 10, CFG)
			PredictionRules.spendEnergy(ledger, 2, 12, 10.1, CFG)
			expect.equal(PredictionRules.reconcileEnergy(ledger, 100, 1, 10.2), 88)
			-- O servidor aceitou o 2º: a energia dele já vem descontada.
			expect.equal(PredictionRules.reconcileEnergy(ledger, 88, 2, 10.3), 88)
		end)

		-- O servidor processou até o 2º: o 1º (cuja resposta se perdeu) sai junto.
		t.test("processing a cast settles the earlier ones", function()
			local ledger: PredictionRules.EnergyLedger = {}
			PredictionRules.spendEnergy(ledger, 1, 30, 10, CFG)
			PredictionRules.spendEnergy(ledger, 2, 12, 10.1, CFG)
			expect.equal(PredictionRules.reconcileEnergy(ledger, 58, 2, 10.2), 58)
			expect.equal(#ledger, 0)
		end)

		-- O id volta a 1 depois de maxCastId: vale a ordem de lançamento, não o número.
		t.test("settles in cast order across the id wrap", function()
			local ledger: PredictionRules.EnergyLedger = {}
			PredictionRules.spendEnergy(ledger, 3, 10, 10, CFG)
			PredictionRules.spendEnergy(ledger, 1, 20, 10, CFG)
			expect.equal(PredictionRules.reconcileEnergy(ledger, 100, 3, 10.1), 80)
		end)

		-- Sem lançamento processado (nil) ou falando de um que já saiu: nada é dado como processado.
		t.test("an unknown or missing last cast settles nothing", function()
			local ledger: PredictionRules.EnergyLedger = {}
			PredictionRules.spendEnergy(ledger, 2, 10, 10, CFG)
			expect.equal(PredictionRules.reconcileEnergy(ledger, 100, nil, 10.1), 90)
			expect.equal(PredictionRules.reconcileEnergy(ledger, 100, 1, 10.1), 90)
		end)

		-- Pedido que o servidor nunca processou (limite de chamadas) expira no ttl, borda incluída.
		t.test("a cast that never reaches the server expires after ttl", function()
			local ledger: PredictionRules.EnergyLedger = {}
			PredictionRules.spendEnergy(ledger, 1, 30, 10, CFG)
			expect.equal(PredictionRules.reconcileEnergy(ledger, 100, nil, 11.99), 70)
			expect.equal(PredictionRules.reconcileEnergy(ledger, 100, nil, 12), 100)
		end)

		-- Nunca negativa; custo negativo não dá energia.
		t.test("the shown energy is never negative and negative costs add nothing", function()
			local ledger: PredictionRules.EnergyLedger = {}
			PredictionRules.spendEnergy(ledger, 1, 30, 10, CFG)
			expect.equal(PredictionRules.reconcileEnergy(ledger, 10, nil, 10), 0)
			local negative: PredictionRules.EnergyLedger = {}
			PredictionRules.spendEnergy(negative, 1, -5, 10, CFG)
			expect.equal(PredictionRules.reconcileEnergy(negative, 10, nil, 10), 10)
		end)
	end)

	t.describe("projectiles", function()
		-- O projétil do servidor corresponde ao previsto de direção mais próxima.
		t.test("matchDirection picks the closest predicted direction", function()
			local candidates = { rotated(-15), rotated(0), rotated(15) }
			expect.equal(PredictionRules.matchDirection(candidates, rotated(14.5) * 90, CFG), 3)
			expect.equal(PredictionRules.matchDirection(candidates, FORWARD, CFG), 2)
		end)

		-- Nenhum previsto perto o bastante (o servidor lançou um a mais): nil, e o dele é desenhado.
		t.test("matchDirection returns nil beyond matchAngle or for a zero direction", function()
			local candidates = { rotated(0) }
			expect.equal(PredictionRules.matchDirection(candidates, rotated(10), CFG), nil)
			expect.equal(PredictionRules.matchDirection({}, FORWARD, CFG), nil)
			expect.equal(PredictionRules.matchDirection(candidates, Vector3.zero, CFG), nil)
		end)

		-- O servidor aceitou minha origem: adota. Lançou de outro lugar: não adota.
		t.test("canAdopt only when the server launched from the predicted origin", function()
			local origin = Vector3.new(10, 3, 5)
			expect.truthy(PredictionRules.canAdopt(origin, origin, CFG))
			expect.truthy(PredictionRules.canAdopt(origin, origin + Vector3.new(1.5, 0, 0), CFG))
			expect.falsy(PredictionRules.canAdopt(origin, origin + Vector3.new(4, 0, 0), CFG))
		end)
	end)

	t.describe("charges", function()
		-- Bug: soltar e apertar de novo antes de uma ida e volta; o fim da carga anterior chegava
		-- depois e encerrava a nova no cliente (o servidor seguia carregando: técnicas "Busy").
		t.test("the end of a previous charge does not end the current one", function()
			expect.falsy(PredictionRules.endsCurrentCharge(2, 1))
			expect.truthy(PredictionRules.endsCurrentCharge(2, 2))
		end)

		-- Sem carga, nada a encerrar; evento sem id (recusa de um disparo já solto, de outro pedido)
		-- nunca encerra a carga atual.
		t.test("no current charge never ends; an event without id never ends the current one", function()
			expect.falsy(PredictionRules.endsCurrentCharge(nil, 1))
			expect.falsy(PredictionRules.endsCurrentCharge(nil, nil))
			expect.falsy(PredictionRules.endsCurrentCharge(3, nil))
		end)

		-- Ids de carga crescem e voltam a 1 depois de maxCastId (nunca 0, dentro do schema).
		t.test("charge ids wrap within 1..maxCastId", function()
			expect.equal(PredictionRules.nextChargeId(0, CFG), 1)
			expect.equal(PredictionRules.nextChargeId(2, CFG), 3)
			expect.equal(PredictionRules.nextChargeId(3, CFG), 1)
		end)
	end)

	t.describe("config", function()
		-- O lançamento previsto espera mais que o maior recuo (a resposta do servidor cabe nele),
		-- e os limites são positivos.
		t.test("ttl covers the rewind window and limits are positive", function()
			expect.truthy(PredictionConfig.ttl > RewindConfig.MAX_REWIND)
			expect.truthy(PredictionConfig.maxCastId >= 1000 and PredictionConfig.maxCastId % 1 == 0)
			expect.truthy(PredictionConfig.matchAngle > 0 and PredictionConfig.matchAngle < math.rad(15))
			expect.truthy(PredictionConfig.adoptOffset > 0)
		end)
	end)
end
