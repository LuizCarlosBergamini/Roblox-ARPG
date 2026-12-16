--!strict
-- Consultas de mundo usadas pelas estratégias de efeito (projéteis, feixes, Passo Relâmpago):
-- paredes por raycast (ignorando todos os combatentes) e alvos hostis como dados puros.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatRules = require(ReplicatedStorage.Shared.Domains.Combat.CombatRules)
local WallFilterRules = require(ReplicatedStorage.Shared.Domains.Combat.WallFilterRules)
local CombatService = require(script.Parent.CombatService)

export type Target = { id: number, position: Vector3, radius: number }

local CombatQuery = {}

-- Um RaycastParams reaproveitado: ignora os combatentes vivos e os personagens dos jogadores (paredes param golpes,
-- personagens não). O filtro só é refeito quando alguém entra, sai ou morre.
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
-- Corpos (monstros andando, chão embaixo deles) só esbarram no que tem colisão: marcadores
-- invisíveis do Studio (pontos de spawn) não viram parede nem degrau.
local bodyParams = RaycastParams.new()
bodyParams.FilterType = Enum.RaycastFilterType.Exclude
bodyParams.RespectCanCollide = true
local wallParamsVersion = -1

local function refreshWallFilter()
	local version = CombatService.rosterVersion()
	if version == wallParamsVersion then
		return
	end
	wallParamsVersion = version
	local aliveModels: { Instance } = {}
	for _, combatant in CombatService.alive() do
		local model = combatant.model -- combatentes virtuais não têm corpo no servidor
		if model then
			table.insert(aliveModels, model)
		end
	end
	-- Corpo de jogador morto fica no mapa até renascer: também não é parede (a morte e o novo
	-- personagem mudam o rosterVersion, então o filtro é refeito).
	local characters: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	local models = WallFilterRules.ignored(aliveModels, characters)
	wallParams.FilterDescendantsInstances = models
	bodyParams.FilterDescendantsInstances = models
end

-- Distância de `from` até a primeira parede ao longo de `delta` (nil = caminho livre).
function CombatQuery.wallDistance(from: Vector3, delta: Vector3): number?
	if delta.Magnitude <= 0 then
		return nil
	end
	refreshWallFilter()
	local result = workspace:Raycast(from, delta, wallParams)
	return result and (result.Position - from).Magnitude
end

-- Parede no caminho de um corpo andando (só partes com colisão): distância e normal (para
-- deslizar ao longo dela), ou nil se o caminho está livre.
function CombatQuery.bodyWallHit(from: Vector3, delta: Vector3): (number?, Vector3?)
	if delta.Magnitude <= 0 then
		return nil, nil
	end
	refreshWallFilter()
	local result = workspace:Raycast(from, delta, bodyParams)
	if not result then
		return nil, nil
	end
	return (result.Position - from).Magnitude, result.Normal
end

-- Altura do chão sob `position` (procura de `rise` acima até `depth` abaixo), ou nil.
function CombatQuery.groundY(position: Vector3, rise: number, depth: number): number?
	refreshWallFilter()
	local result = workspace:Raycast(position + Vector3.new(0, rise, 0), Vector3.new(0, -(rise + depth), 0), bodyParams)
	return result and result.Position.Y
end

-- Alvos que `team` pode acertar, como dados para as regras puras (lista nova a cada chamada).
-- Com `time` (relógio do servidor), cada alvo vem na posição que tinha nesse instante (rewind).
function CombatQuery.targets(team: CombatRules.Team, time: number?): { Target }
	local targets: { Target } = {}
	for _, combatant in CombatService.hostilesOf(team) do
		table.insert(targets, {
			id = combatant.id,
			position = CombatService.positionAt(combatant, time),
			radius = combatant.hitRadius,
		})
	end
	return targets
end

return CombatQuery
