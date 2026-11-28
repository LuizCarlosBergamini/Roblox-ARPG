--!strict
-- ÚNICA lista de eventos de rede (CLAUDE.md §8).
-- Todo evento ToServer precisa de `schema` (checado por server/Core/Validate)
-- e `rateLimit` (checado por server/Core/RateLimiter). Remotes.spec garante isso.
--
-- Cada evento é declarado UMA vez com `define(nome, def) :: Event<Payload>`:
--   • `Remotes.defs[nome]` guarda a definição (Net cria as instâncias, Validate usa o schema);
--   • `Remotes.events.<Nome>` é o handle tipado que se passa ao Net. Assim o checador de tipos
--     garante que o payload enviado/recebido é o do evento (campo errado = erro de tipo).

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

-- Handle tipado de um evento. `__payload` só carrega o tipo (nunca é lido em runtime).
export type Event<T> = { name: string, __payload: T }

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

local defs: { [string]: RemoteDef } = {}

local function define(name: string, def: RemoteDef): any
	assert(defs[name] == nil, `[Remotes] evento duplicado: {name}`)
	defs[name] = table.freeze(def)
	return table.freeze({ name = name })
end

local events = {
	-- Intenção do cliente: rolar na direção dada. O servidor decide se aceita.
	Dodge = define("Dodge", {
		direction = "ToServer",
		reliable = true,
		schema = {
			direction = { type = "Vector3" },
		},
		rateLimit = { count = 4, window = 1 },
	}) :: Event<DodgePayload>,

	-- Feedback visual: um golpe foi evitado pela esquiva perfeita.
	PerfectDodge = define("PerfectDodge", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<PerfectDodgePayload>,

	-- Intenção do cliente: usar a técnica do slot na direção dada.
	-- slot max = TechniqueTypes.BAR_SIZE (Remotes.spec garante que batem).
	UseTechnique = define("UseTechnique", {
		direction = "ToServer",
		reliable = true,
		schema = {
			slot = { type = "integer", min = 1, max = 5 },
			direction = { type = "Vector3", max = 1.01 },
		},
		rateLimit = { count = 12, window = 1 },
	}) :: Event<UseTechniquePayload>,

	-- Estado: a barra de técnicas do jogador (no join e quando muda).
	Loadout = define("Loadout", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<LoadoutPayload>,

	-- O servidor recusou um uso; o cliente desfaz a recarga prevista.
	TechniqueRejected = define("TechniqueRejected", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<TechniqueRejectedPayload>,

	-- Energia atual (só exibição; até 10 por segundo).
	Resources = define("Resources", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<ResourcesPayload>,

	-- Visual: alguém usou uma técnica (animação/área). Só para jogadores perto (Net.fireNear).
	TechniqueCast = define("TechniqueCast", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<TechniqueCastPayload>,

	-- Visual: projétil criado / terminou. Só para jogadores perto (Net.fireNear).
	ProjectileFired = define("ProjectileFired", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<ProjectileFiredPayload>,
	ProjectileEnded = define("ProjectileEnded", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<ProjectileEndedPayload>,

	-- Visual: número de dano. Só para jogadores perto (Net.fireNear).
	DamageDealt = define("DamageDealt", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<DamageDealtPayload>,

	-- Visual: aviso do golpe de um monstro (disco vermelho). Só para jogadores perto (Net.fireNear).
	MonsterTelegraph = define("MonsterTelegraph", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<MonsterTelegraphPayload>,
}

return table.freeze({
	defs = table.freeze(defs),
	events = table.freeze(events),
})
