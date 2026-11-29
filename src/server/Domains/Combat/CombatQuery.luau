--!strict
-- Consultas de mundo usadas pelas estratégias de efeito (projéteis, feixes, Passo Relâmpago):
-- paredes por raycast (ignorando todos os combatentes) e alvos hostis como dados puros.
local CombatRules = require(game:GetService("ReplicatedStorage").Shared.Domains.Combat.CombatRules)
local CombatService = require(script.Parent.CombatService)

export type Target = { id: number, position: Vector3, radius: number }

local CombatQuery = {}

-- Um RaycastParams reaproveitado: ignora todos os combatentes vivos (paredes param golpes,
-- personagens não). O filtro só é refeito quando alguém entra, sai ou morre.
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
local wallParamsVersion = -1

local function refreshWallFilter()
	local version = CombatService.rosterVersion()
	if version == wallParamsVersion then
		return
	end
	wallParamsVersion = version
	local models: { Instance } = {}
	for _, combatant in CombatService.alive() do
		table.insert(models, combatant.model)
	end
	wallParams.FilterDescendantsInstances = models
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

-- Alvos que `team` pode acertar, como dados para as regras puras (lista nova a cada chamada).
function CombatQuery.targets(team: CombatRules.Team): { Target }
	local targets: { Target } = {}
	for _, combatant in CombatService.hostilesOf(team) do
		table.insert(targets, { id = combatant.id, position = combatant.root.Position, radius = combatant.hitRadius })
	end
	return targets
end

return CombatQuery
