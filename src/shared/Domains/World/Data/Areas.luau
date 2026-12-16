--!strict
-- Áreas de combate (AreaDef). Composição e balanceamento aqui; posições no Studio
-- (Workspace.<id>: AreaEntrance, Checkpoints/<Part> e Packs/<marcador com PackId>; com chefe, também
-- AreaBounds, BossArena, BossGate, BossSpawn e ArenaEntrance).
-- O ato 1 são três áreas seguidas no mesmo place (layout C): o pátio do dojo (monstros de nível 1-2),
-- o bambuzal (3-4) e o santuário (5-6, chefe 7). O comentário de cada pacote é o número no diagrama.
-- Pacote morto renasce sozinho depois de `respawnDelay` s, se nenhum jogador estiver perto (AreaRules.packReady);
-- a área do chefe também reinicia tudo depois da vitória.
local WorldTypes = require(script.Parent.Parent.WorldTypes)

-- Chance de cada monstro nascer raro. Pacotes opcionais (fora do caminho principal) pagam o desvio.
local RARE_CHANCE = 0.2
local OPTIONAL_RARE_CHANCE = 0.35
-- Chance de um raro ter um mod elemental: rara no pátio, comum no bambuzal e no santuário.
local ELEMENTAL_CHANCE = { Area1 = 0.1, Area2 = 0.35, Area3 = 0.5 }
-- Pacote renasce 180 s depois de morto, mas só com nenhum jogador a menos de 90 studs (mais que o alcance de
-- aggro de 40-45: ninguém vê o pacote aparecer). Valor inicial; a fase de balanceamento ajusta.
local PACK_RESPAWN_DELAY = 180
local RESPAWN_CLEAR_RADIUS = 90

local defs: { [string]: WorldTypes.AreaDef } = {
	Area1 = {
		id = "Area1",
		displayNameKey = "area.Area1.name",
		level = 1,
		packs = {
			Entry = { -- P1
				monsters = { { id = "Grunt", count = 3 } },
				rareChance = RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area1,
				levelOffset = 0,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			Courtyard = { -- P2
				monsters = { { id = "Grunt", count = 2 }, { id = "Spitter", count = 2 } },
				rareChance = RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area1,
				levelOffset = 0,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			Swarm = { -- P3
				monsters = { { id = "Skitter", count = 5 } },
				rareChance = RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area1,
				levelOffset = 1,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			NorthRuin = { -- P4
				monsters = { { id = "Grunt", count = 2 }, { id = "Spitter", count = 1 } },
				rareChance = OPTIONAL_RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area1,
				levelOffset = 1,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			SouthRuin = { -- P5
				monsters = { { id = "Skitter", count = 4 } },
				rareChance = OPTIONAL_RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area1,
				levelOffset = 1,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
		},
		modifiers = {},
		rewards = {},
	},
	Area2 = {
		id = "Area2",
		displayNameKey = "area.Area2.name",
		level = 3,
		packs = {
			Trailhead = { -- P6
				monsters = { { id = "Grunt", count = 3 }, { id = "Spitter", count = 1 } },
				rareChance = RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area2,
				levelOffset = 0,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			Thicket = { -- P7
				monsters = { { id = "Skitter", count = 5 } },
				rareChance = RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area2,
				levelOffset = 0,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			Crossing = { -- P8
				monsters = { { id = "Grunt", count = 2 }, { id = "Spitter", count = 2 } },
				rareChance = RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area2,
				levelOffset = 1,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			LoopPath = { -- P9
				monsters = { { id = "Grunt", count = 2 }, { id = "Skitter", count = 2 } },
				rareChance = OPTIONAL_RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area2,
				levelOffset = 1,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			HiddenClearing = { -- P10
				monsters = { { id = "Grunt", count = 1 }, { id = "Spitter", count = 3 } },
				rareChance = OPTIONAL_RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area2,
				levelOffset = 1,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
		},
		modifiers = {},
		rewards = {},
	},
	Area3 = {
		id = "Area3",
		displayNameKey = "area.Area3.name",
		level = 5,
		packs = {
			FirstTurn = { -- P11
				monsters = { { id = "Grunt", count = 3 }, { id = "Spitter", count = 2 } },
				rareChance = RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area3,
				levelOffset = 0,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			SecondTurn = { -- P12
				monsters = { { id = "Skitter", count = 4 }, { id = "Spitter", count = 1 } },
				rareChance = RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area3,
				levelOffset = 0,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			Gatekeepers = { -- P13
				monsters = { { id = "Grunt", count = 2 }, { id = "Spitter", count = 2 } },
				rareChance = RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area3,
				levelOffset = 1,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			EastLedge = { -- P14
				monsters = { { id = "Grunt", count = 3 } },
				rareChance = OPTIONAL_RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area3,
				levelOffset = 1,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
			WestLedge = { -- P15
				monsters = { { id = "Grunt", count = 2 }, { id = "Skitter", count = 2 } },
				rareChance = OPTIONAL_RARE_CHANCE,
				elementalChance = ELEMENTAL_CHANCE.Area3,
				levelOffset = 1,
				respawnDelay = PACK_RESPAWN_DELAY,
				respawnClearRadius = RESPAWN_CLEAR_RADIUS,
			},
		},
		-- AJUSTÁVEL (provisório): `resetDelay` é também quanto tempo o portal da arena (BossPortal)
		-- fica aberto e o tempo para pegar o loot; no fim, quem está nesta área volta para a entrada
		-- dela e os monstros dela renascem.
		boss = { monsterId = "Colossus", levelOffset = 2, resetDelay = 30 },
		modifiers = {},
		rewards = {},
	},
}

return table.freeze({
	defs = table.freeze(defs),
	-- Área onde o jogador nasce (e renasce, sem checkpoint).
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
