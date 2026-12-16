--!strict
-- Aviso "Imune": quando um golpe é recusado pela regra do alvo (ex.: chefe fora da arena).
return table.freeze({
	-- Intervalo mínimo (s) entre dois avisos para o mesmo atacante e alvo: feixes e vários
	-- tiros seguidos não enchem a tela de "Imune".
	NOTIFY_COOLDOWN = 0.4,
})
