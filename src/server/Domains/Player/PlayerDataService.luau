--!strict
-- Persistência do jogador (CLAUDE.md §9.9): ProfileStore com session lock, `dataVersion`
-- e migrações (SaveSchema), dados por realm e por personagem.
-- Dono do save: outros domínios leem o personagem ativo por funções públicas e gravam de
-- volta por funções públicas (nunca mexem no profile direto).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local ProfileStore = require(ServerScriptService.ServerPackages.profilestore)
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local SaveSchema = require(ReplicatedStorage.Shared.Domains.Player.SaveSchema)
local SessionEndRules = require(ReplicatedStorage.Shared.Domains.Player.SessionEndRules)
local Classes = require(ReplicatedStorage.Shared.Domains.Progression.Data.Classes)
local Affixes = require(ReplicatedStorage.Shared.Domains.Items.Data.Affixes)
local ItemTypes = require(ReplicatedStorage.Shared.Domains.Items.ItemTypes)
local Materials = require(ReplicatedStorage.Shared.Domains.Items.Materials)
local Supports = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Supports)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)

-- O pacote (via pesde) não reexporta os tipos; só o que este serviço usa.
type Profile = {
	Data: SaveSchema.SaveData,
	Reconcile: (self: any) -> (),
	EndSession: (self: any) -> (),
	AddUserId: (self: any, userId: number) -> (),
	OnSessionEnd: { Connect: (self: any, listener: () -> ()) -> any },
}
type Store = {
	StartSessionAsync: (self: any, key: string, params: { Cancel: () -> boolean }) -> Profile?,
}

local PlayerDataService = {
	name = "PlayerDataService",
	-- (player, personagem ativo) — o save do jogador está pronto para uso.
	loaded = Signal.new() :: Signal.Signal<Player, SaveSchema.CharacterData>,
}

local store: Store
local mockStore: Store
local profiles: { [Player]: Profile } = {}
-- Por que NÓS encerramos a sessão deste jogador (lido pelo OnSessionEnd; limpo ao sair).
local endReasons: { [Player]: SessionEndRules.Reason } = {}

local function useMock(): boolean
	return RunService:IsStudio() and not Constants.USE_REAL_DATASTORE_IN_STUDIO
end

local function activeCharacter(profile: Profile): SaveSchema.CharacterData
	local classDef = Classes.defs[Classes.DEFAULT_CLASS]
	local character = SaveSchema.ensureActiveCharacter(profile.Data, Constants.DEFAULT_REALM, classDef)
	return character
end

local function onPlayerAdded(player: Player)
	local source = if useMock() then mockStore else store
	local profile = source:StartSessionAsync(`Player_{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if not profile then
		-- Outro servidor segurou a sessão ou o DataStore falhou: sem save, não joga.
		player:Kick("Não foi possível carregar seus dados. Tente entrar de novo.")
		return
	end
	profile:AddUserId(player.UserId) -- GDPR
	profile:Reconcile()
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick(SessionEndRules.kickMessage(endReasons[player]))
	end)
	if player.Parent ~= Players then
		profile:EndSession()
		return
	end

	local ok, err = pcall(SaveSchema.migrate, profile.Data)
	if not ok then
		-- Save mais novo que este servidor: não sobrescrever.
		warn(`[PlayerDataService] {player.Name}: {err}`)
		-- EndSession dispara o OnSessionEnd acima na hora: o motivo vai antes, senão a mensagem
		-- sairia como "sessão aberta em outro servidor".
		endReasons[player] = "NewerSave"
		profile:EndSession()
		return
	end
	local character = activeCharacter(profile)
	local classDef = Classes.defs[character.classId] or Classes.defs[Classes.DEFAULT_CLASS]
	local fixes = SaveSchema.ensureStartingKit(character, classDef)
	fixes += SaveSchema.sanitize(character, Techniques, Supports)
	local realm = profile.Data.realms[Constants.DEFAULT_REALM]
	fixes += SaveSchema.sanitizeItems(character, realm.stash)
	local materials, materialFixes = Materials.sanitize(realm.materials, Affixes)
	realm.materials = materials
	fixes += materialFixes
	if fixes > 0 then
		warn(`[PlayerDataService] {player.Name}: {fixes} correção(ões) no save`)
	end

	profiles[player] = profile
	PlayerDataService.loaded:fire(player, character)
end

local function onPlayerRemoving(player: Player)
	endReasons[player] = nil
	local profile = profiles[player]
	profiles[player] = nil
	if profile then
		profile:EndSession()
	end
end

-- API pública: personagem ativo do jogador (nil enquanto o save carrega).
-- Leitura: quem precisa mudar o save chama uma função de escrita abaixo.
function PlayerDataService.getCharacter(player: Player): SaveSchema.CharacterData?
	local profile = profiles[player]
	return profile and activeCharacter(profile)
end

-- API pública: grava a barra de técnicas (com suportes) do personagem ativo.
function PlayerDataService.setTechniqueBar(player: Player, loadout: TechniqueTypes.Loadout)
	local character = PlayerDataService.getCharacter(player)
	if character then
		SaveSchema.writeLoadout(character, loadout)
	end
end

-- API pública: grava o que o personagem ativo possui (desbloqueios; a barra vai à parte).
function PlayerDataService.setOwned(player: Player, ownedTechniques: { string }, ownedSupports: { string })
	local character = PlayerDataService.getCharacter(player)
	if character then
		SaveSchema.writeOwned(character, ownedTechniques, ownedSupports)
	end
end

-- API pública: grava nível e XP (XP dentro do nível) do personagem ativo.
function PlayerDataService.setProgress(player: Player, level: number, xp: number)
	local character = PlayerDataService.getCharacter(player)
	if character then
		character.level = level
		character.xp = xp
	end
end

-- API pública: grava inventário e equipamento do personagem ativo (cópias rasas das listas;
-- os itens são imutáveis).
function PlayerDataService.setItems(
	player: Player,
	inventory: { ItemTypes.ItemInstance | false },
	equipment: { [string]: ItemTypes.ItemInstance }
)
	local character = PlayerDataService.getCharacter(player)
	if character then
		character.inventory = table.clone(inventory)
		character.equipment = table.clone(equipment)
	end
end

-- API pública: materiais de crafting do realm atual (leitura; nil enquanto o save carrega).
function PlayerDataService.getMaterials(player: Player): Materials.Materials?
	local profile = profiles[player]
	local realm = profile and profile.Data.realms[Constants.DEFAULT_REALM]
	return realm and realm.materials
end

-- API pública: grava os materiais de crafting do realm atual (cópia).
function PlayerDataService.setMaterials(player: Player, materials: Materials.Materials)
	local profile = profiles[player]
	local realm = profile and profile.Data.realms[Constants.DEFAULT_REALM]
	if realm then
		realm.materials = table.clone(materials)
	end
end

function PlayerDataService:init(_ctx: Lifecycle.Context)
	local profileStore: any = ProfileStore.New(Constants.PROFILE_STORE_NAME, SaveSchema.template() :: any)
	store = profileStore
	mockStore = profileStore.Mock
end

function PlayerDataService:start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return PlayerDataService
