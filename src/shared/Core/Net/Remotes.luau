--!strict
-- ÚNICA lista de eventos de rede (CLAUDE.md §8).
-- Todo evento ToServer precisa de `schema` (checado por server/Core/Validate)
-- e `rateLimit` (checado por server/Core/RateLimiter). Remotes.spec garante isso.

export type Direction = "ToServer" | "ToClient"

export type FieldType = "number" | "integer" | "string" | "boolean" | "Vector3"

export type FieldSchema = {
	type: FieldType,
	min: number?, -- number/integer: valor mínimo
	max: number?, -- number/integer: valor máximo; Vector3: magnitude máxima
	maxLen: number?, -- string: tamanho máximo
	optional: boolean?,
}

export type Schema = { [string]: FieldSchema }

export type RateLimit = {
	count: number, -- chamadas permitidas...
	window: number, -- ...a cada `window` segundos
}

export type RemoteDef = {
	direction: Direction,
	reliable: boolean, -- false = UnreliableRemoteEvent (só visual)
	schema: Schema?,
	rateLimit: RateLimit?,
}

-- Payloads ------------------------------------------------------------------

export type DodgePayload = { direction: Vector3 }
export type PerfectDodgePayload = {}

export type UseTechniquePayload = { slot: number, direction: Vector3 }
-- Barra do jogador: slot → id da técnica ("" = vazio) e quantos slots de suporte cada uma tem.
-- Leva também a energia, porque Resources é não-confiável e pode se perder no join.
export type LoadoutPayload = {
	slots: { [number]: { techniqueId: string, supportSlots: number } },
	energy: number,
	maxEnergy: number,
}
export type TechniqueRejectedPayload = { slot: number, reason: string }
export type ResourcesPayload = { energy: number, maxEnergy: number }
export type TechniqueCastPayload = { casterId: number, techniqueId: string, origin: Vector3, direction: Vector3 }
export type ProjectileFiredPayload = {
	id: number,
	techniqueId: string,
	origin: Vector3,
	velocity: Vector3,
	range: number,
}
export type ProjectileEndedPayload = { id: number, position: Vector3 }
export type DamageDealtPayload = {
	targetId: number, -- Attribute CombatantId do Model atingido
	position: Vector3,
	amount: number,
	isCrit: boolean,
	damageType: string,
}
export type MonsterTelegraphPayload = { position: Vector3, radius: number, duration: number }

-- Eventos -------------------------------------------------------------------

local Remotes: { [string]: RemoteDef } = {
	-- Intenção do cliente: rolar na direção dada. O servidor decide se aceita.
	Dodge = {
		direction = "ToServer",
		reliable = true,
		schema = {
			direction = { type = "Vector3" },
		},
		rateLimit = { count = 4, window = 1 },
	},

	-- Feedback visual: um golpe foi evitado pela esquiva perfeita.
	PerfectDodge = {
		direction = "ToClient",
		reliable = false,
	},

	-- Intenção do cliente: usar a técnica do slot na direção dada.
	-- slot max = TechniqueTypes.BAR_SIZE (Remotes.spec garante que batem).
	UseTechnique = {
		direction = "ToServer",
		reliable = true,
		schema = {
			slot = { type = "integer", min = 1, max = 5 },
			direction = { type = "Vector3", max = 1.01 },
		},
		rateLimit = { count = 12, window = 1 },
	},

	-- Estado: a barra de técnicas do jogador (no join e quando muda).
	Loadout = {
		direction = "ToClient",
		reliable = true,
	},

	-- O servidor recusou um uso; o cliente desfaz a recarga prevista.
	TechniqueRejected = {
		direction = "ToClient",
		reliable = true,
	},

	-- Energia atual (só exibição; até 10 por segundo).
	Resources = {
		direction = "ToClient",
		reliable = false,
	},

	-- Visual: alguém usou uma técnica (animação/área).
	TechniqueCast = {
		direction = "ToClient",
		reliable = false,
	},

	-- Visual: projétil criado / terminou.
	ProjectileFired = {
		direction = "ToClient",
		reliable = false,
	},
	ProjectileEnded = {
		direction = "ToClient",
		reliable = false,
	},

	-- Visual: número de dano.
	DamageDealt = {
		direction = "ToClient",
		reliable = false,
	},

	-- Visual: aviso do golpe de um monstro (disco vermelho).
	MonsterTelegraph = {
		direction = "ToClient",
		reliable = false,
	},
}

return table.freeze(Remotes)
