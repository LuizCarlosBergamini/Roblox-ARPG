--!strict
-- Efeitos elementais (Combat/AilmentRules). Cada golpe de um elemento causa o efeito dele:
--   • Burn (Fogo): dano contínuo = `magnitude` do dano que o golpe JÁ causou, espalhado por `duration`;
--   • Chill (Gelo): `magnitude` de lentidão de movimento;
--   • Shock (Raio): o alvo recebe `magnitude` a mais de dano.
-- Só a instância mais forte de cada efeito vale. Valores iniciais; a fase de balanceamento ajusta.
local Types = require(script.Parent.Parent.Parent.Parent.Core.Types)

export type AilmentKind = "Burn" | "Chill" | "Shock"

export type AilmentDef = {
	id: AilmentKind,
	displayNameKey: string,
	damageType: Types.DamageType, -- o elemento que causa o efeito
	duration: number, -- segundos
	magnitude: number, -- fração (ver o comentário de cada efeito acima)
	-- A resistência do alvo ao elemento enfraquece o efeito? Burn não: ele já nasce do dano depois da
	-- resistência, e contar de novo seria resistir duas vezes.
	resistable: boolean,
}

local defs: { [string]: AilmentDef } = {
	Burn = {
		id = "Burn",
		displayNameKey = "ailment.Burn.name",
		damageType = "Fire",
		duration = 3,
		magnitude = 0.3,
		resistable = false,
	},
	Chill = {
		id = "Chill",
		displayNameKey = "ailment.Chill.name",
		damageType = "Ice",
		duration = 2,
		magnitude = 0.2,
		resistable = true,
	},
	Shock = {
		id = "Shock",
		displayNameKey = "ailment.Shock.name",
		damageType = "Lightning",
		duration = 3,
		magnitude = 0.15,
		resistable = true,
	},
}

for _, def in defs do
	table.freeze(def)
end

return table.freeze({
	-- Ordem fixa (UI e testes).
	KINDS = table.freeze({ "Burn", "Chill", "Shock" } :: { AilmentKind }),
	-- A queimadura entrega o dano a cada tanto (o último pedaço sai no fim, sem sobrar nem faltar).
	BURN_TICK_INTERVAL = 0.5,
	defs = table.freeze(defs),
})
