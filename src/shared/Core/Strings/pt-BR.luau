--!strict
-- Textos para o jogador em português (CLAUDE.md §3: nada de texto hardcoded na UI).
local strings: { [string]: string } = {
	["input.dodge"] = "Rolar",
	["input.technique"] = "—",
	["movement.perfectDodge"] = "Esquiva perfeita!",

	["technique.GaleSlash.name"] = "Corte Vendaval",
	["technique.SpiralCore.name"] = "Núcleo Espiral",
	["technique.CelestialCannon.name"] = "Canhão Celeste",
	["technique.PhantomEcho.name"] = "Eco Fantasma",
	["technique.FlashStep.name"] = "Passo Relâmpago",

	["support.Spiral.name"] = "Espiral",
	["support.Spiral.desc"] = "Projéteis voam em espiral e perfuram 2 inimigos; feixes giram ao seu redor.",
	["support.FireSeal.name"] = "Selo do Fogo",
	["support.FireSeal.desc"] = "Converte todo o dano da técnica em Fogo.",
	["support.Overcharge.name"] = "Sobrecarga",
	["support.Overcharge.desc"] = "Custa muito mais energia e causa muito mais dano.",
	["support.DoubleCharge.name"] = "Carga Dupla",
	["support.DoubleCharge.desc"] = "Técnicas canalizadas disparam duas vezes.",
	["support.Multiply.name"] = "Multiplicar",
	["support.Multiply.desc"] = "+2 projéteis ou feixes em leque, cada um um pouco mais fraco.",
	["support.WidenedArea.name"] = "Área Ampliada",
	["support.WidenedArea.desc"] = "Áreas maiores e feixes mais largos.",

	["supportPanel.title"] = "Suportes",
	["supportPanel.open"] = "Suportes",
	["supportPanel.close"] = "Fechar",
	["supportPanel.hint"] = "Escolha um suporte e depois um slot. Clique num slot ocupado para remover.",
	["supportPanel.techniques"] = "Técnicas",
	["supportPanel.supports"] = "Suportes disponíveis",
	["supportPanel.empty"] = "Vazio",
	["supportPanel.remove"] = "Remover",
	["supportPanel.affects"] = "Afeta: {list}",
	["supportPanel.affectsNone"] = "Não afeta nenhuma técnica da barra",
	["supportPanel.inUse"] = "Em uso: {technique}",
	["supportPanel.moved"] = "{support} saiu de {technique}",
	["supportPanel.reject.NotOwned"] = "Você ainda não tem este suporte.",
	["supportPanel.reject.Incompatible"] = "Este suporte não afeta esta técnica.",
	["supportPanel.reject.InvalidSlot"] = "Slot inválido.",
	["supportPanel.reject.UnknownSupport"] = "Suporte desconhecido.",
	["supportPanel.reject.UnknownTechnique"] = "Técnica desconhecida.",

	["technique.reject.NoTarget"] = "Nenhum inimigo no alcance!",

	["class.Fighter.name"] = "Lutador",
	["monster.Grunt.name"] = "Capanga",
	["monster.Spitter.name"] = "Cuspidor",
	["monster.Skitter.name"] = "Saltitante",
	["monster.Colossus.name"] = "Colosso de Pedra Rachada",
	["monsterRarity.Normal.name"] = "Normal",
	["monsterRarity.Rare.name"] = "Raro",
	["monsterMod.Hasted.name"] = "Acelerado",
	["monsterMod.Armored.name"] = "Blindado",
	["monsterMod.Brutal.name"] = "Brutal",
	["monsterMod.Vital.name"] = "Vigoroso",

	["area.Area1.name"] = "Ravina das Cinzas",
	["area.victory"] = "Chefe derrotado!",

	["hud.health"] = "Vida",
	["hud.energy"] = "Energia",
	["hud.notEnoughEnergy"] = "Energia insuficiente!",
}

return table.freeze(strings)
