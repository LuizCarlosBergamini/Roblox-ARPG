--!strict
-- Tipos do mundo: áreas (AreaDef) e seus pacotes de monstros (CLAUDE.md §10).
-- Composição e balanceamento ficam em Data/Areas; posições ficam no Studio (Workspace.<AreaId>).
local Types = require(script.Parent.Parent.Parent.Core.Types)

-- `count` monstros `id` num pacote.
export type PackMonster = {
	id: string,
	count: number,
}

export type PackDef = {
	monsters: { PackMonster },
	-- Chance de cada monstro do pacote nascer raro (MonsterRoller).
	rareChance: number,
	-- Nível dos monstros = AreaDef.level + levelOffset.
	levelOffset: number,
	-- Chance de um monstro RARO do pacote ganhar um mod elemental (Flamejante/Congelante/Eletrizado).
	elementalChance: number,
	-- Depois de TODOS os monstros morrerem, o pacote renasce passados `respawnDelay` s, se nenhum
	-- jogador vivo estiver a menos de `respawnClearRadius` studs do marcador (AreaRules.packReady).
	respawnDelay: number, -- math.huge = não renasce (mapas gerados)
	respawnClearRadius: number,
	-- Ao menos tantos monstros do pacote nascem raros (salas de baú). nil = só a chance.
	minRare: number?,
}

export type AreaBoss = {
	monsterId: string,
	levelOffset: number,
	-- Vitória sobre o chefe → a área dele reinicia (pacotes renascem) depois deste tempo (s).
	resetDelay: number,
}

export type AreaDef = {
	id: string, -- igual ao nome da pasta no Workspace
	displayNameKey: string,
	level: number,
	-- packId → pacote. Cada packId tem um marcador em Workspace.<id>.Packs (Attribute PackId).
	packs: { [string]: PackDef },
	boss: AreaBoss?, -- sem chefe, a área não precisa de arena no Studio e não reinicia
	-- Modificadores da área (mesmo Modifier de tudo). Vazio no MVP; mapas do endgame usam.
	modifiers: { Types.Modifier },
	-- Recompensas da área (XP/loot extra). Vazio no MVP.
	rewards: { [string]: number },
}

return {}
