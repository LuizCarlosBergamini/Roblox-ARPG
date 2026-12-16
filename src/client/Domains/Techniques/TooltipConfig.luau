--!strict
-- Tooltip por toque nos painéis de técnicas e suportes: no celular não existe hover, então o
-- tooltip aparece segurando o dedo no cartão e some ao soltar (tocar rápido só escolhe).
return table.freeze({
	HOLD_TIME = 0.4, -- segundos de dedo parado até o tooltip aparecer
	MOVE_TOLERANCE = 12, -- pixels que o dedo pode andar sem cancelar (rolar a lista não mostra tooltip)
	-- Depois de soltar um toque longo, o Activated do botão ainda chega: este é o tempo (s) em que
	-- ele é ignorado, para soltar o dedo não escolher o suporte nem gastar o ponto.
	CLICK_GUARD = 0.3,
})
