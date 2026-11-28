--!strict
-- Definições das técnicas (dados). Valores provisórios para o MVP; balancear aqui.
-- O visual de cada técnica é um template no Studio: ReplicatedStorage.Assets.VFX.<id> (§16).
local TechniqueTypes = require(script.Parent.Parent.TechniqueTypes)

local Techniques: { [string]: TechniqueTypes.TechniqueDef } = {
	-- Corte Vendaval: corte de espada que voa como projétil.
	GaleSlash = {
		id = "GaleSlash",
		displayNameKey = "technique.GaleSlash.name",
		tags = { "Projectile" },
		damageType = "Physical",
		baseDamage = 12,
		energyCost = 8,
		cooldown = 0.45,
		range = 55,
		castType = "Instant",
		effect = { kind = "Projectile", speed = 90, radius = 1.5, count = 1, pierce = 0, spread = 15 },
	},

	-- Núcleo Espiral: esfera giratória na mão que explode à frente do personagem.
	SpiralCore = {
		id = "SpiralCore",
		displayNameKey = "technique.SpiralCore.name",
		tags = { "Melee", "Area" },
		damageType = "Physical",
		baseDamage = 30,
		energyCost = 20,
		cooldown = 2,
		range = 10,
		castType = "Instant",
		effect = { kind = "MeleeArea", offset = 4, radius = 7 },
	},
}

for _, def in Techniques do
	table.freeze(def.tags)
	table.freeze(def.effect)
	table.freeze(def)
end

return table.freeze(Techniques)
