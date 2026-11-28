--!strict
-- Mantém um monstro vivo por ponto de spawn. Pontos são Parts posicionadas no Studio com a
-- tag "MonsterSpawn" e Attributes MonsterId/RespawnDelay (§16). Nos dias 7–8 os monstros
-- de cada área passam a vir de AreaDef (Data/Areas).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)

local TAG = "MonsterSpawn"

local monsterIds: { string } = {}
for id in Monsters do
	table.insert(monsterIds, id)
end
table.sort(monsterIds)

local Spawner = {
	name = "Spawner",
	TAG = TAG,
	SPEC = table.freeze({
		MonsterId = { default = "Grunt", oneOf = monsterIds },
		RespawnDelay = { default = 5, min = 0 },
	} :: Attributes.Spec),
}

local getModule: (name: string) -> any
type MonsterService = typeof(require(script.Parent.MonsterService))
local monsterService: MonsterService
local occupant: { [BasePart]: Model } = {}

local function spawnAt(point: BasePart)
	if not point.Parent then
		return
	end
	local values = Attributes.read(point, Spawner.SPEC)
	local model = monsterService.spawn(values.MonsterId, point.CFrame + Vector3.new(0, 3, 0))
	if model then
		occupant[point] = model
	end
end

local function track(instance: Instance)
	if instance:IsA("BasePart") then
		task.spawn(spawnAt, instance)
	else
		warn(`[Spawner] {instance:GetFullName()} tem a tag {TAG} mas não é uma Part`)
	end
end

function Spawner:init(ctx: Lifecycle.Context)
	getModule = ctx.get
end

function Spawner:start()
	monsterService = getModule("MonsterService")
	monsterService.removed:connect(function(model: Model)
		for point, current in occupant do
			if current == model then
				occupant[point] = nil
				local values = Attributes.read(point, Spawner.SPEC)
				task.delay(values.RespawnDelay, spawnAt, point)
			end
		end
	end)
	CollectionService:GetInstanceAddedSignal(TAG):Connect(track)
	for _, instance in CollectionService:GetTagged(TAG) do
		track(instance)
	end
end

return Spawner
