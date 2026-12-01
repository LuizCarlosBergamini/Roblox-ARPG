--!strict
-- Invariantes do HitConfirmConfig: um ajuste não pode transformar a folga em brecha.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HitConfirmConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.HitConfirmConfig)
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)

return function(t: any)
	local expect = t.expect
	local cfg = HitConfirmConfig

	-- Faixa da espera válida e curta: acima de ~0.5 s o jogador vê o dano chegar tarde demais
	-- e quem tem ping alto ganha uma janela grande demais para fugir.
	t.test("grace range is ordered, non-negative and short", function()
		expect.truthy(cfg.MIN_GRACE >= 0)
		expect.truthy(cfg.MAX_GRACE >= cfg.MIN_GRACE)
		expect.truthy(cfg.MAX_GRACE <= 0.5)
		expect.truthy(cfg.REPLICATION_DELAY >= 0)
		expect.truthy(cfg.REPLICATION_DELAY <= cfg.MAX_GRACE)
	end)

	-- Sondas: intervalo positivo; o prazo cobre pelo menos um intervalo (senão toda sonda
	-- seria esquecida antes do eco de quem tem ping alto) e qualquer espera possível.
	t.test("probe interval and timeout make sense together", function()
		expect.truthy(cfg.PROBE_INTERVAL > 0)
		expect.truthy(cfg.PROBE_TIMEOUT >= cfg.PROBE_INTERVAL)
		expect.truthy(cfg.PROBE_TIMEOUT >= cfg.MAX_GRACE)
	end)

	t.test("rtt smoothing is in (0, 1]", function()
		expect.truthy(cfg.RTT_SMOOTHING > 0)
		expect.truthy(cfg.RTT_SMOOTHING <= 1)
	end)

	-- A espera máxima não passa do buffer máximo dos monstros: o dano não chega muito depois
	-- do golpe que o jogador vê o monstro desenhado dar.
	t.test("max grace does not exceed the monster render buffer cap", function()
		expect.truthy(cfg.MAX_GRACE <= MonsterConfig.MAX_BUFFER)
	end)
end
