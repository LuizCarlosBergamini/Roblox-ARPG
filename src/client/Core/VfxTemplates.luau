--!strict
-- Acesso aos templates visuais feitos no Studio: ReplicatedStorage.Assets.VFX.<Nome> (§16).
-- Nunca monta visual em código: só encontra o template para quem vai clonar.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MonsterRegistry = require(script.Parent.MonsterRegistry)

local VfxTemplates = {}

local warned: { [string]: boolean } = {}

-- Template pelo nome, ou nil (com um único aviso no Output) se o asset estiver faltando.
function VfxTemplates.get(name: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local vfx = assets and assets:FindFirstChild("VFX")
	local template = vfx and vfx:FindFirstChild(name)
	if not template and not warned[name] then
		warned[name] = true
		warn(`[VFX] template ReplicatedStorage.Assets.VFX.{name} não encontrado`)
	end
	return template
end

-- Efeito pintado Assets.VFX.<Nome>.<efeito>, ou nil se faltar (o StudioAssets.spec acusa).
function VfxTemplates.painted(name: string, effect: string): Model?
	local folder = VfxTemplates.get(name)
	local template = folder and folder:FindFirstChild(effect)
	return if template and template:IsA("Model") then template else nil
end

-- Peça de VFX: ancorada e sem colisão/consulta/toque (nunca atrapalha a física nem raycasts).
function VfxTemplates.prepare(root: Instance)
	local parts: { Instance } = root:GetDescendants()
	table.insert(parts, root)
	for _, part in parts do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
end

-- Model de um combatente pelo id: personagens (Attribute CombatantId) e monstros (modelo local
-- do MonsterRenderer).
function VfxTemplates.findCombatantModel(id: number): Model?
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and character:GetAttribute("CombatantId") == id then
			return character
		end
	end
	local monster = MonsterRegistry.get(id)
	return monster and monster.model
end

-- Altura do chão logo abaixo de `position` (para decalques/discos no chão).
function VfxTemplates.groundY(position: Vector3, ignore: { Instance }?): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	local result = workspace:Raycast(position + Vector3.new(0, 2, 0), Vector3.new(0, -50, 0), params)
	return if result then result.Position.Y else position.Y - 3
end

return VfxTemplates
