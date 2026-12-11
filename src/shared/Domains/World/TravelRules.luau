--!strict
-- Regras puras da viagem entre places (portais): quem pode viajar, para onde e o que fazer quando
-- o teleporte falha. Quem teleporta é o TravelService (servidor).

export type PlaceDef = { placeId: number, displayNameKey: string }

export type TravelConfig = {
	maxAttempts: number, -- tentativas por viagem (a primeira conta)
	retryDelay: number,
	floodDelay: number,
	pendingTimeout: number,
	failureCooldown: number,
	distanceSlack: number,
}

export type TravelResult = "Ok" | "UnknownPlace" | "SamePlace" | "Dead" | "TooFar" | "Busy"

export type TravelRequest = {
	destination: any, -- Attribute do portal: pode vir faltando ou de tipo errado
	currentPlaceId: number,
	alive: boolean,
	distance: number, -- do personagem (no servidor) até o prompt
	reach: number, -- alcance do prompt
	busyUntil: number?, -- viagem em andamento ou recém-falhada
	now: number,
}

-- Retry: tentar de novo depois da espera. GiveUp: avisar o jogador. Ignore: já está indo.
export type FailureAction = "Retry" | "GiveUp" | "Ignore"

local TravelRules = {}

-- Pode viajar? Devolve também o destino quando "Ok".
function TravelRules.check(
	request: TravelRequest,
	places: { [string]: PlaceDef },
	config: TravelConfig
): (TravelResult, PlaceDef?)
	local place = if type(request.destination) == "string" then places[request.destination] else nil
	if not place then
		return "UnknownPlace", nil
	end
	if place.placeId == request.currentPlaceId then
		return "SamePlace", nil
	end
	if not request.alive then
		return "Dead", nil
	end
	-- Comparado ao contrário para NaN (posição quebrada) também ser recusado.
	if not (request.distance <= request.reach + config.distanceSlack) then
		return "TooFar", nil
	end
	if request.busyUntil and request.now < request.busyUntil then
		return "Busy", nil
	end
	return "Ok", place
end

-- O teleporte falhou. `result` = nome do Enum.TeleportResult; `attempts` = tentativas já feitas.
-- Só falhas passageiras repetem; destino inexistente, cheio ou proibido não melhora tentando.
function TravelRules.onFailure(result: string, attempts: number, config: TravelConfig): (FailureAction, number)
	if result == "IsTeleporting" then
		return "Ignore", 0
	end
	local delay = if result == "Flooded"
		then config.floodDelay
		elseif result == "Failure" then config.retryDelay
		else nil
	if not delay or attempts >= config.maxAttempts then
		return "GiveUp", 0
	end
	return "Retry", delay
end

return TravelRules
