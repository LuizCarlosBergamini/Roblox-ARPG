--!strict
-- Áreas de combate (AreaDef). Composição e balanceamento aqui; posições no Studio
-- (Workspace.<id>: AreaEntrance, BossArena, BossGate, BossSpawn, ArenaEntrance, Checkpoints/<Part>
-- e Packs/<marcador com PackId>).
-- Pacotes mortos não renascem sozinhos: só quando a área reinicia depois da vitória sobre o chefe.
local WorldTypes = require(script.Parent.Parent.WorldTypes)

local defs: { [string]: WorldTypes.AreaDef } = {
	Area1 = {
		id = "Area1",
		displayNameKey = "area.Area1.name",
		level = 1,
		packs = {
			Entry = {
				monsters = { { id = "Grunt", count = 3 } },
				rareChance = 0.2,
				levelOffset = 0,
			},
			Corner = {
				monsters = { { id = "Grunt", count = 2 }, { id = "Spitter", count = 2 } },
				rareChance = 0.2,
				levelOffset = 0,
			},
			Swarm = {
				monsters = { { id = "Skitter", count = 5 } },
				rareChance = 0.15,
				levelOffset = 1,
			},
			Gatekeepers = {
				monsters = { { id = "Grunt", count = 2 }, { id = "Spitter", count = 1 }, { id = "Skitter", count = 2 } },
				rareChance = 0.2,
				levelOffset = 1,
			},
		},
		boss = { monsterId = "Colossus", levelOffset = 2 },
		modifiers = {},
		rewards = {},
		-- AJUSTÁVEL (provisório): segundos entre a morte do chefe e o reinício da área. É também
		-- quanto tempo o portal da arena (BossPortal) fica aberto e o tempo para pegar o loot; no
		-- fim, todos voltam para a entrada e os monstros renascem. Cada área tem o seu valor.
		resetDelay = 30,
	},
}

return table.freeze({
	defs = table.freeze(defs),
	-- Área onde o jogador nasce e renasce (até existir o hub).
	DEFAULT_AREA = "Area1",
	-- Cada quanto o AreaService confere quem está na arena (s).
	TICK = 0.2,
	-- Participante que escapou da arena durante a luta volta a esta distância da borda (studs).
	ARENA_RETURN_MARGIN = 4,
	-- Reinício da área: jogadores voltam em anel deste raio em volta da entrada (studs).
	ENTRANCE_SPREAD = 4,
	-- Passar a até esta distância de um checkpoint (Workspace.<AreaId>.Checkpoints) o ativa.
	CHECKPOINT_RADIUS = 10,
})
