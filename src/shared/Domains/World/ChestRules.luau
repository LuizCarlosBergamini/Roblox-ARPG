--!strict
-- Baú de uma sala de baú: destranca quando o pacote dele morre e abre uma vez por jogador. Puro.
local RunScaling = require(script.Parent.Data.RunScaling)

export type State = { unlocked: boolean, openedBy: { [number]: boolean } }
export type Result = "Ok" | "Locked" | "AlreadyOpened" | "Dead" | "TooFar"

export type Request = {
	userId: number,
	alive: boolean,
	distance: number, -- do personagem (no servidor) até o baú
	reach: number, -- alcance do prompt
}

local ChestRules = {}

function ChestRules.new(): State
	return { unlocked = false, openedBy = {} }
end

-- Tenta abrir; "Ok" já marca o jogador (o loot sai uma vez só).
function ChestRules.open(state: State, request: Request): Result
	if not request.alive then
		return "Dead"
	end
	-- Comparado ao contrário para NaN também ser recusado.
	if not (request.distance <= request.reach + RunScaling.chestReachSlack) then
		return "TooFar"
	end
	if not state.unlocked then
		return "Locked"
	end
	if state.openedBy[request.userId] then
		return "AlreadyOpened"
	end
	state.openedBy[request.userId] = true
	return "Ok"
end

return ChestRules
