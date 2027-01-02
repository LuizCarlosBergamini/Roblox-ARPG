--!strict
-- Places da experiência (CLAUDE.md §17) e ajustes da viagem entre eles. A chave é o nome usado no
-- Attribute `Destination` dos portais. Ato novo = uma linha aqui + o portal no Studio.
local TravelRules = require(script.Parent.Parent.TravelRules)

local defs: { [string]: TravelRules.PlaceDef } = {
	Hub = { placeId = 87518660558431, displayNameKey = "place.Hub.name" },
	Act1 = { placeId = 106869900862585, displayNameKey = "place.Act1.name" },
	Run = { placeId = 133445037140091, displayNameKey = "place.Run.name" },
}

local Travel: TravelRules.TravelConfig = {
	maxAttempts = 4,
	retryDelay = 1,
	floodDelay = 15, -- limite de teleportes do Roblox: esperar bem mais
	-- Teleporte aceito pelo Roblox mas o jogador continua aqui: depois disto pode tentar de novo.
	pendingTimeout = 30,
	failureCooldown = 3,
	-- Folga além do alcance do prompt: o personagem no servidor está atrasado em relação ao cliente.
	distanceSlack = 10,
}

return table.freeze({
	defs = table.freeze(defs),
	Travel = table.freeze(Travel),
})
