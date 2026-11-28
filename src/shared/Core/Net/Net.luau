--!strict
-- Wrapper próprio de RemoteEvents (CLAUDE.md §8). Usado pelos dois lados.
-- O servidor cria as instâncias em ReplicatedStorage.Remotes; o cliente espera por elas.
-- Validate e RateLimiter são injetados pelo Bootstrap do servidor (`guard`),
-- para que este módulo compartilhado nunca dependa de código do servidor.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(script.Parent.Remotes)

export type RateLimiterLike = {
	allow: (self: any, key: any, bucket: string, limit: Remotes.RateLimit, now: number) -> boolean,
	clear: (self: any, key: any) -> (),
}

export type Guard = {
	validate: (schema: Remotes.Schema, payload: any) -> (boolean, string?),
	rateLimiter: RateLimiterLike,
	now: (() -> number)?,
	onReject: ((player: any, name: string, reason: string) -> ())?,
}

local FOLDER_NAME = "Remotes"

local Net = {}

local instances: { [string]: Instance } = {}
local serverGuard: Guard? = nil

local function getDef(name: string, expected: Remotes.Direction): Remotes.RemoteDef
	local def = Remotes[name]
	assert(def, `[Net] remote desconhecido: {name}`)
	assert(def.direction == expected, `[Net] {name} é {def.direction}, não {expected}`)
	return def
end

local function getInstance(name: string): any
	local instance = instances[name]
	assert(instance, `[Net] {name} ainda não existe; chame Net.initServer/initClient antes`)
	return instance
end

local function defaultReject(player: any, name: string, reason: string)
	if RunService:IsStudio() then
		warn(`[Net] {name} rejeitado de {tostring(player)}: {reason}`)
	end
end

-- Pipeline do servidor: RateLimiter → Validate → handler. Função pura para ser testável.
function Net.makeServerHandler(
	name: string,
	def: Remotes.RemoteDef,
	guard: Guard,
	handler: (player: Player, payload: any) -> ()
): (player: Player, payload: any) -> ()
	local schema = def.schema
	local rateLimit = def.rateLimit
	assert(schema and rateLimit, `[Net] {name} precisa de schema e rateLimit`)
	local now = guard.now or os.clock
	local reject = guard.onReject or defaultReject

	return function(player: Player, payload: any)
		if not guard.rateLimiter:allow(player, name, rateLimit, now()) then
			reject(player, name, "rate limit")
			return
		end
		local ok, reason = guard.validate(schema, payload)
		if not ok then
			reject(player, name, reason or "payload inválido")
			return
		end
		handler(player, payload)
	end
end

function Net.initServer(guard: Guard)
	assert(RunService:IsServer(), "[Net] initServer só no servidor")
	serverGuard = guard

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for name, def in Remotes do
		local remote = Instance.new(if def.reliable then "RemoteEvent" else "UnreliableRemoteEvent")
		remote.Name = name
		remote.Parent = folder
		instances[name] = remote
	end
	folder.Parent = ReplicatedStorage

	Players.PlayerRemoving:Connect(function(player)
		guard.rateLimiter:clear(player)
	end)
end

function Net.initClient()
	assert(RunService:IsClient(), "[Net] initClient só no cliente")
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	for name in Remotes do
		instances[name] = folder:WaitForChild(name)
	end
end

-- Servidor ------------------------------------------------------------------

function Net.onServer(name: string, handler: (player: Player, payload: any) -> ())
	local def = getDef(name, "ToServer")
	local guard = serverGuard
	assert(guard, "[Net] chame Net.initServer antes de onServer")
	getInstance(name).OnServerEvent:Connect(Net.makeServerHandler(name, def, guard, handler))
end

function Net.fireClient(player: Player, name: string, payload: any)
	getDef(name, "ToClient")
	getInstance(name):FireClient(player, payload)
end

function Net.fireAllClients(name: string, payload: any)
	getDef(name, "ToClient")
	getInstance(name):FireAllClients(payload)
end

-- Cliente -------------------------------------------------------------------

function Net.fireServer(name: string, payload: any)
	getDef(name, "ToServer")
	getInstance(name):FireServer(payload)
end

function Net.onClient(name: string, handler: (payload: any) -> ())
	getDef(name, "ToClient")
	getInstance(name).OnClientEvent:Connect(handler)
end

export type Net = typeof(Net)

return Net
