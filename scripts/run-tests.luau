--!strict
-- Roda os specs de tests/ fora do Studio, no Lune (chamado pelo scripts/check.sh e pela CI):
--   lune run scripts/run-tests <place.rbxl>
-- Carrega o place gerado pelo `rojo build` e executa o mesmo tests/TestRunner do Play. Só o que
-- falta no Lune e os specs usam é imitado aqui; regra de jogo nunca é.
-- tests/studio (contrato com os assets do place, §16) fica de fora: esses assets não estão no git.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local game = (roblox :: any).deserializePlace(fs.readFile(process.args[1]))

-- Random do Roblox. Mesma seed dá a mesma sequência aqui, mas não os mesmos números do Studio:
-- um spec não pode depender de um valor específico sorteado.
local Random = {}
Random.__index = Random

function Random.new(seed: number?): any
	local self = setmetatable({ state = math.floor(seed or os.time()) % 2147483646 + 1 }, Random)
	-- Seeds pequenas e vizinhas começam quase iguais sem algumas voltas.
	for _ = 1, 8 do
		self:_step()
	end
	return self
end

-- Park-Miller: o produto cabe exato num double.
function Random._step(self: any): number
	self.state = (self.state * 48271) % 2147483647
	return (self.state - 1) / 2147483646
end

function Random.NextNumber(self: any, min: number?, max: number?): number
	local low, high = min or 0, max or 1
	return low + self:_step() * (high - low)
end

function Random.NextInteger(self: any, min: number, max: number): number
	return math.min(max, min + math.floor(self:_step() * (max - min + 1)))
end

function Random.NextUnitVector(self: any): any
	local y = self:NextNumber(-1, 1)
	local angle = self:NextNumber(0, 2 * math.pi)
	local radius = math.sqrt(1 - y * y)
	return (roblox :: any).Vector3.new(radius * math.cos(angle), y, radius * math.sin(angle))
end

function Random.Shuffle(self: any, list: { any })
	for i = #list, 2, -1 do
		local j = self:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

function Random.Clone(self: any): any
	return setmetatable({ state = self.state }, Random)
end

-- Os specs rodam como no Play do Studio, do lado do servidor.
local function answer(value: boolean)
	return function()
		return value
	end
end
(roblox :: any).implementMethod("RunService", "IsStudio", answer(true));
(roblox :: any).implementMethod("RunService", "IsServer", answer(true));
(roblox :: any).implementMethod("RunService", "IsClient", answer(false))

-- Grupos de colisão são configuração do place (§17): aqui existem só os que o place declara.
-- "Spectre" não colide com nada.
local COLLISION_GROUPS = { "Default", "Spectre" }
(roblox :: any).implementMethod("PhysicsService", "IsCollisionGroupRegistered", function(_, name: string)
	return table.find(COLLISION_GROUPS, name) ~= nil
end);
(roblox :: any).implementMethod("PhysicsService", "GetRegisteredCollisionGroups", function()
	local groups = {}
	for _, name in COLLISION_GROUPS do
		table.insert(groups, { name = name })
	end
	return groups
end);
(roblox :: any).implementMethod("PhysicsService", "CollisionGroupsAreCollidable", function(_, a: string, b: string)
	return a ~= "Spectre" and b ~= "Spectre"
end)

-- Tween: só o estado (os specs conferem PlaybackState; nada é animado).
local function newTween()
	local tween = { PlaybackState = (roblox :: any).Enum.PlaybackState.Begin }
	function tween.Play(self: any)
		self.PlaybackState = (roblox :: any).Enum.PlaybackState.Playing
	end
	function tween.Cancel(self: any)
		self.PlaybackState = (roblox :: any).Enum.PlaybackState.Cancelled
	end
	return tween
end
(roblox :: any).implementMethod("TweenService", "Create", newTween)

local TweenInfo = {
	new = function(duration: number?)
		return { Time = duration or 1 }
	end,
}

local environment: { [string]: any } = {
	game = game,
	workspace = game:GetService("Workspace"),
	Random = Random,
	task = task,
	TweenInfo = TweenInfo,
}
for _, name in
	{
		"BrickColor",
		"CFrame",
		"Color3",
		"ColorSequence",
		"ColorSequenceKeypoint",
		"Enum",
		"Font",
		"Instance",
		"NumberRange",
		"NumberSequence",
		"NumberSequenceKeypoint",
		"PhysicalProperties",
		"Ray",
		"Rect",
		"Region3",
		"UDim",
		"UDim2",
		"Vector2",
		"Vector3",
	}
do
	environment[name] = (roblox :: any)[name]
end

-- require por Instance, como no Roblox: cada ModuleScript roda uma vez.
local loaded: { [string]: { value: any } } = {}

local function requireModule(module: any): any
	local path = module:GetFullName()
	local cached = loaded[path]
	if cached then
		return cached.value
	end

	local moduleEnvironment = table.clone(environment)
	moduleEnvironment.script = module
	moduleEnvironment.require = requireModule
	local chunk = luau.load(module.Source, {
		debugName = path,
		environment = moduleEnvironment,
		injectGlobals = true,
	})

	local value = chunk()
	loaded[path] = { value = value }
	return value
end

-- Dependem da física da engine (montagens e passos de simulação): só rodam no Studio.
local NEEDS_ENGINE = {
	["PhantomEchoVFX.spec > loose parts are anchored once the ghost is in the world"] = true,
	["PhantomEchoVFX.spec > ghost stays non-colliding after physics steps in the world"] = true,
}

local tests = game:GetService("ServerStorage").Tests
tests.studio:Destroy()

local totals = requireModule(tests.TestRunner).run(tests, nil, false, NEEDS_ENGINE)
process.exit(if totals.failed > 0 or totals.run == 0 then 1 else 0)
