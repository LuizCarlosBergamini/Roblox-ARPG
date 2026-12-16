--!strict
-- Mods de monstro raro (dados). Cada mod é uma lista de Modifiers que entra no ModifierStack
-- do monstro (MonsterScaling.build) — o mesmo sistema de suportes, itens e passivas.
-- Stats que o monstro lê: MaxHealth, MoveSpeed, AttackSpeed (recarga), Mitigation (Flat, em
-- fração) e os de dano (Damage, <Tipo>Damage), lidos pelo DamageCalculator.
local Types = require(script.Parent.Parent.Parent.Parent.Core.Types)

export type MonsterModDef = {
	id: string,
	displayNameKey: string,
	modifiers: { Types.Modifier },
	-- "Elemental": no máximo UM por monstro, sorteado à parte (MonsterRoller); nil = mod comum.
	group: string?,
}

local function mod(
	id: string,
	modifiers: { { stat: string, kind: Types.ModifierKind, value: number } },
	group: string?
): MonsterModDef
	local list: { Types.Modifier } = {}
	for _, entry in modifiers do
		table.insert(
			list,
			table.freeze({
				stat = entry.stat,
				kind = entry.kind,
				value = entry.value,
				source = `monsterMod:{id}`,
			})
		)
	end
	return table.freeze({
		id = id,
		displayNameKey = `monsterMod.{id}.name`,
		modifiers = table.freeze(list),
		group = group,
	})
end

local MonsterMods: { [string]: MonsterModDef } = {
	-- Anda e ataca mais rápido (o aviso não encurta: continua dando para reagir).
	Hasted = mod("Hasted", {
		{ stat = "MoveSpeed", kind = "Increased", value = 0.35 },
		{ stat = "AttackSpeed", kind = "Increased", value = 0.3 },
	}),
	-- Reduz o dano recebido.
	Armored = mod("Armored", {
		{ stat = "Mitigation", kind = "Flat", value = 0.3 },
	}),
	-- Bate mais forte.
	Brutal = mod("Brutal", {
		{ stat = "Damage", kind = "More", value = 0.5 },
	}),
	-- Mais vida.
	Vital = mod("Vital", {
		{ stat = "MaxHealth", kind = "More", value = 0.6 },
	}),

	-- Elementais: os golpes dele viram do elemento (mesmo ConvertTo<Tipo> dos suportes), com um pouco
	-- mais de dano, e cada golpe causa o efeito do elemento no jogador (Burn/Chill/Shock). Sorteados
	-- à parte dos outros mods, no máximo um por monstro.
	Burning = mod("Burning", {
		{ stat = "ConvertToFire", kind = "Flat", value = 1 },
		{ stat = "Damage", kind = "More", value = 0.15 },
	}, "Elemental"),
	Frozen = mod("Frozen", {
		{ stat = "ConvertToIce", kind = "Flat", value = 1 },
		{ stat = "Damage", kind = "More", value = 0.15 },
	}, "Elemental"),
	Charged = mod("Charged", {
		{ stat = "ConvertToLightning", kind = "Flat", value = 1 },
		{ stat = "Damage", kind = "More", value = 0.15 },
	}, "Elemental"),
}

return table.freeze(MonsterMods)
