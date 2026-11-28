--!strict
-- Textos para o jogador em português (CLAUDE.md §3: nada de texto hardcoded na UI).
local strings: { [string]: string } = {
	["input.dodge"] = "Rolar",
	["input.technique"] = "—",
	["movement.perfectDodge"] = "Esquiva perfeita!",

	["technique.GaleSlash.name"] = "Corte Vendaval",
	["technique.SpiralCore.name"] = "Núcleo Espiral",

	["class.Fighter.name"] = "Lutador",
	["monster.Grunt.name"] = "Capanga",

	["hud.health"] = "Vida",
	["hud.energy"] = "Energia",
	["hud.notEnoughEnergy"] = "Energia insuficiente!",
}

return table.freeze(strings)
