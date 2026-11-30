--!strict
-- Teste de carga só no Studio: o Attribute `MonsterStressTest` (número) no Workspace cria essa
-- quantidade de Grunts em grade em volta da entrada da área padrão (ou da origem). Pode ser
-- mudado durante o Play; 0 remove todos. Para medir servidor (Heartbeat), FPS e rede do cliente.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Areas = require(ReplicatedStorage.Shared.Domains.World.Data.Areas)

local ATTRIBUTE = "MonsterStressTest"
local SPACING = 6
local MONSTER_ID = "Grunt"

local MonsterStressTest = {
	name = "MonsterStressTest",
	SPEC = table.freeze({
		[ATTRIBUTE] = { default = 0, min = 0, max = 1000 },
	} :: Attributes.Spec),
}

local getModule: (name: string) -> any
type MonsterService = typeof(require(script.Parent.MonsterService))
local monsterService: MonsterService
local spawned: { number } = {}

local function center(): Vector3
	local area = workspace:FindFirstChild(Areas.DEFAULT_AREA)
	local entrance = area and area:FindFirstChild("AreaEntrance")
	return if entrance and entrance:IsA("BasePart") then entrance.Position else Vector3.zero
end

local function apply()
	-- Troca a lista antes: despawn dispara `removed`, que mexeria na lista sendo percorrida.
	local previous = spawned
	spawned = {}
	for _, id in previous do
		monsterService.despawn(id)
	end
	-- Sem o Attribute: teste desligado (sem aviso de "faltando").
	if workspace:GetAttribute(ATTRIBUTE) == nil then
		return
	end
	local count = math.floor(Attributes.read(workspace, MonsterStressTest.SPEC)[ATTRIBUTE])
	local side = math.ceil(math.sqrt(count))
	local origin = center() - Vector3.new(side * SPACING / 2, 0, side * SPACING / 2)
	for index = 0, count - 1 do
		local position = origin + Vector3.new((index % side) * SPACING, 0, math.floor(index / side) * SPACING)
		local id = monsterService.spawn(MONSTER_ID, CFrame.new(position))
		if id then
			table.insert(spawned, id)
		end
	end
	print(`[MonsterStressTest] {#spawned} monstros (total {monsterService.count()})`)
end

function MonsterStressTest:init(ctx: Lifecycle.Context)
	getModule = ctx.get
end

function MonsterStressTest:start()
	if not RunService:IsStudio() then
		return
	end
	monsterService = getModule("MonsterService")
	monsterService.removed:connect(function(id: number)
		local index = table.find(spawned, id)
		if index then
			table.remove(spawned, index)
		end
	end)
	workspace:GetAttributeChangedSignal(ATTRIBUTE):Connect(apply)
	if workspace:GetAttribute(ATTRIBUTE) ~= nil then
		task.defer(apply)
	end
end

return MonsterStressTest
