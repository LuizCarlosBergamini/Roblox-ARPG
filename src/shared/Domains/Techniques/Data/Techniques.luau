--!strict
-- Definições das técnicas (dados). Valores provisórios para o MVP; balancear aqui.
-- O visual de cada técnica é um template no Studio: ReplicatedStorage.Assets.VFX.<id> (§16).
local TechniqueTypes = require(script.Parent.Parent.TechniqueTypes)

local Techniques: { [string]: TechniqueTypes.TechniqueDef } = {
	-- Corte Vendaval: corte de espada que voa como projétil.
	GaleSlash = {
		id = "GaleSlash",
		unlock = { level = 1, cost = 1 },
		displayNameKey = "technique.GaleSlash.name",
		descriptionKey = "technique.GaleSlash.desc",
		tags = { "Projectile", "Attack" },
		damageType = "Physical",
		baseDamage = 12,
		energyCost = 8,
		cooldown = 0.45,
		range = 55,
		castType = "Instant",
		effect = {
			kind = "Projectile",
			speed = 90,
			radius = 1.5,
			count = 1,
			pierce = 0,
			spread = 15,
			orbitRadius = 6,
			orbitTurnsPerSecond = 1,
			orbitDuration = 2.5,
		},
	},

	-- Núcleo Espiral: esfera giratória na mão que explode à frente do personagem.
	SpiralCore = {
		id = "SpiralCore",
		unlock = { level = 1, cost = 1 },
		displayNameKey = "technique.SpiralCore.name",
		descriptionKey = "technique.SpiralCore.desc",
		tags = { "Melee", "Area", "Attack" },
		damageType = "Physical",
		baseDamage = 30,
		energyCost = 20,
		cooldown = 2,
		range = 10,
		castType = "Instant",
		effect = { kind = "MeleeArea", offset = 4, radius = 7 },
	},

	-- Onda Celeste: segura para carregar, solta para disparar um feixe de energia que se alarga.
	CelestialCannon = {
		id = "CelestialCannon",
		unlock = { level = 3, cost = 1 },
		displayNameKey = "technique.CelestialCannon.name",
		descriptionKey = "technique.CelestialCannon.desc",
		tags = { "Energy", "Channelled", "Beam" },
		damageType = "Lightning",
		baseDamage = 45,
		energyCost = 30,
		cooldown = 3,
		range = 60,
		castType = "Charge",
		charge = {
			minTime = 0.25,
			fullTime = 1.5,
			minMultiplier = 0.5,
			maxMultiplier = 1.5,
			moveSpeedMultiplier = 0.5,
			stages = { 0.4, 0.75 },
		},
		effect = {
			kind = "Beam",
			width = 3,
			widthEndMultiplier = 2,
			duration = 0.4,
			spread = 14,
			sweepDegrees = 360,
			repeatDelay = 0.3,
		},
	},

	-- Eco Fantasma: clones ao seu lado repetem cada técnica que você usar enquanto durarem.
	PhantomEcho = {
		id = "PhantomEcho",
		unlock = { level = 4, cost = 1 },
		displayNameKey = "technique.PhantomEcho.name",
		descriptionKey = "technique.PhantomEcho.desc",
		tags = { "Minion", "Duration" },
		damageType = "Shadow",
		baseDamage = 0,
		energyCost = 35,
		cooldown = 12,
		range = 0,
		castType = "Instant",
		effect = { kind = "Summon", count = 2, duration = 8, formationRadius = 4, damageMore = -0.5 },
		repeatableByEcho = false,
	},

	-- Passo Relâmpago: some e reaparece atrás do inimigo mais perto da mira, golpeia e
	-- explode em área. Recarga cai com velocidade de ataque (tag Attack).
	FlashStep = {
		id = "FlashStep",
		unlock = { level = 2, cost = 1 },
		displayNameKey = "technique.FlashStep.name",
		descriptionKey = "technique.FlashStep.desc",
		tags = { "Movement", "Melee", "Attack", "Area" },
		damageType = "Physical",
		baseDamage = 28,
		energyCost = 12,
		cooldown = 1.5,
		range = 30,
		castType = "Instant",
		effect = { kind = "FlickerStrike", behindOffset = 3, splashRadius = 6, splashDamageMore = -0.5 },
	},
}

for _, def in Techniques do
	table.freeze(def.tags)
	table.freeze(def.effect)
	table.freeze(def.unlock)
	if def.charge then
		if def.charge.stages then
			table.freeze(def.charge.stages)
		end
		table.freeze(def.charge)
	end
	table.freeze(def)
end

return table.freeze(Techniques)
