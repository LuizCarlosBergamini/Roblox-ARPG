--!strict
-- Índice de quem está lutando, por time, com listas de "hostis" em cache.
-- Antes, cada consulta (projétil a cada frame, IA de cada monstro a cada tick) montava uma
-- tabela nova varrendo todos os combatentes. Aqui a lista só é remontada quando alguém
-- entra, sai ou morre, e a mesma lista é devolvida até lá.
--
-- Listas devolvidas são congeladas e nunca mudam depois de criadas (cópia na escrita):
-- quem está iterando uma lista enquanto alguém morre continua vendo a lista antiga, sem pular
-- nem repetir ninguém.
local CombatRules = require(script.Parent.CombatRules)

export type TeamIndex<T> = {
	-- Aumenta a cada mudança; quem guarda derivados (ex.: RaycastParams) compara com ele.
	version: number,
	add: (self: TeamIndex<T>, entry: T, team: CombatRules.Team) -> (),
	remove: (self: TeamIndex<T>, entry: T) -> (),
	has: (self: TeamIndex<T>, entry: T) -> boolean,
	hostilesOf: (self: TeamIndex<T>, team: CombatRules.Team) -> { T },
	all: (self: TeamIndex<T>) -> { T },
}

local TeamIndex = {}

function TeamIndex.new<T>(): TeamIndex<T>
	local members: { [T]: CombatRules.Team } = {}
	local hostileCache: { [CombatRules.Team]: { T } } = {}
	local allCache: { T }? = nil

	local index = { version = 0 } :: TeamIndex<T>

	local function changed()
		index.version += 1
		table.clear(hostileCache)
		allCache = nil
	end

	function index.add(_self: TeamIndex<T>, entry: T, team: CombatRules.Team)
		if members[entry] == team then
			return
		end
		members[entry] = team
		changed()
	end

	-- Idempotente: remover quem não está (ou já saiu) não muda nada.
	function index.remove(_self: TeamIndex<T>, entry: T)
		if members[entry] == nil then
			return
		end
		members[entry] = nil
		changed()
	end

	function index.has(_self: TeamIndex<T>, entry: T): boolean
		return members[entry] ~= nil
	end

	-- Todos que `team` pode acertar (CombatRules.canHit). Mesma tabela até a próxima mudança.
	function index.hostilesOf(_self: TeamIndex<T>, team: CombatRules.Team): { T }
		local cached = hostileCache[team]
		if cached then
			return cached
		end
		local list = {}
		for entry: T, entryTeam: CombatRules.Team in members do
			if CombatRules.canHit(team, entryTeam) then
				table.insert(list, entry)
			end
		end
		table.freeze(list)
		hostileCache[team] = list
		return list
	end

	function index.all(_self: TeamIndex<T>): { T }
		local cached = allCache
		if cached then
			return cached
		end
		local list = {}
		for entry in members do
			table.insert(list, entry)
		end
		table.freeze(list)
		allCache = list
		return list
	end

	return index
end

return TeamIndex
