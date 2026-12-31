--!strict
-- Morte e renascimento estilo PoE: sem renascer sozinho (Players.CharacterAutoLoads = false).
-- Ao morrer (Humanoid.Died: combate, queda, reset), o servidor abre a tela de morte do cliente
-- com as opções de RespawnRules (Checkpoint; + ArenaEntrance para quem caiu na luta do chefe) e
-- espera a escolha. Só aceita uma opção oferecida; então recria o personagem e o põe no ponto
-- que o AreaService indicar (MovementService.teleported depois, §13).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Trove = require(ReplicatedStorage.Packages.trove)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local RespawnRules = require(ReplicatedStorage.Shared.Domains.World.RespawnRules)

type AreaService = typeof(require(script.Parent.AreaService))
type PotionService = typeof(require(script.Parent.Parent.Combat.PotionService))
type MovementService = typeof(require(script.Parent.Parent.Movement.MovementService))
type TroveObject = typeof(Trove.new())

local RespawnService = {
	name = "RespawnService",
}

local net: NetModule.Net
local getModule: (name: string) -> any
local areaService: AreaService
local potions: PotionService
local movement: MovementService
-- Opções oferecidas a quem está morto esperando escolher (nil = vivo ou já escolheu).
local pending: { [Player]: { RespawnRules.RespawnOption } } = {}
local playerTroves: { [Player]: TroveObject } = {}
-- Conexões do personagem atual (limpas a cada personagem novo).
local characterTroves: { [Player]: TroveObject } = {}

local function onDied(player: Player)
	if pending[player] then
		return
	end
	local options = RespawnRules.options(areaService.playerDied(player))
	pending[player] = options
	local names: { string } = {}
	for _, option in options do
		table.insert(names, option)
	end
	net.fireClient(player, Remotes.events.PlayerDied, { options = names })
end

local function onCharacterAdded(player: Player, character: Model)
	local trove = characterTroves[player]
	if not trove then
		return
	end
	trove:Clean()
	local humanoid = character:WaitForChild("Humanoid")
	if humanoid:IsA("Humanoid") and character.Parent then
		trove:Connect(humanoid.Died, function()
			onDied(player)
		end)
	end
end

-- Cria o personagem, tentando de novo se o Roblox falhar (RespawnRules.retryDelay). false = o
-- jogador saiu antes.
local function loadCharacter(player: Player): boolean
	local failures = 0
	while player.Parent do
		local ok, problem = pcall(function()
			player:LoadCharacterAsync()
		end)
		if ok then
			return true
		end
		failures += 1
		warn(`[RespawnService] falha {failures} ao carregar o personagem de {player.Name}: {problem}`)
		task.wait(RespawnRules.retryDelay(failures))
	end
	return false
end

-- Recria o personagem e o põe com os pés em `point`.
local function respawnAt(player: Player, point: CFrame?)
	if not loadCharacter(player) then
		return
	end
	local character = player.Character
	if not point or not character then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		return
	end
	local from = root.Position
	character:PivotTo(point + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0))
	movement.teleported(player, from)
end

local function onRespawnRequest(player: Player, payload: Remotes.RespawnRequestPayload)
	local option: RespawnRules.RespawnOption? = RespawnRules.accept(pending[player], payload.option)
	if not option then
		return
	end
	pending[player] = nil
	respawnAt(player, areaService.respawnPoint(player, option))
	-- Renascer enche a poção (as cargas gastas antes da morte voltam).
	potions.refillFull(player)
end

local function onPlayerAdded(player: Player)
	local trove = Trove.new()
	playerTroves[player] = trove
	characterTroves[player] = trove:Construct(Trove)
	trove:Connect(player.CharacterAdded, function(character: Model)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	else
		-- Primeiro personagem: nasce na entrada (RespawnLocation, definido pelo AreaService).
		task.spawn(function()
			areaService.waitUntilReady()
			loadCharacter(player)
		end)
	end
end

local function onPlayerRemoving(player: Player)
	pending[player] = nil
	characterTroves[player] = nil
	local trove = playerTroves[player]
	if trove then
		trove:Destroy()
		playerTroves[player] = nil
	end
end

function RespawnService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
	-- Também desligado no place (Studio); aqui garante mesmo se alguém religar lá.
	Players.CharacterAutoLoads = false
end

function RespawnService:start()
	areaService = getModule("AreaService")
	potions = getModule("PotionService")
	movement = getModule("MovementService")
	net.onServer(Remotes.events.RespawnRequest, onRespawnRequest)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return RespawnService
