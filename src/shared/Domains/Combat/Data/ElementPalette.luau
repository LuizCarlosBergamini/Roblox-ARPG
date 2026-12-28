--!strict
-- Cores dos efeitos por tipo de dano (guia de arte, seção 4). Fonte única dos VFX pintados:
-- uma conversão de elemento (Selo do Fogo...) troca as cores sozinha.
local ElementPalette = {}

local PHYSICAL = Color3.fromHex("E9E4DA")
local MAIN: { [string]: Color3 } = {
	Physical = PHYSICAL,
	Fire = Color3.fromHex("FF6A2A"),
	Ice = Color3.fromHex("5AC8FF"),
	Lightning = Color3.fromHex("FFE14A"),
	Shadow = Color3.fromHex("8B5CF6"),
}

ElementPalette.MAIN = table.freeze(MAIN)

-- Cor do elemento. Tipo desconhecido cai no físico: um efeito sem cor nunca quebra o golpe.
function ElementPalette.main(damageType: string?): Color3
	return MAIN[damageType or "Physical"] or PHYSICAL
end

return table.freeze(ElementPalette)
