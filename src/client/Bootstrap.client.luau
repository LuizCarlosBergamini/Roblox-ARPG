--!strict
-- Único LocalScript do cliente. Ordem: rede → controladores.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Net = require(ReplicatedStorage.Shared.Core.Net.Net)

Net.initClient()

local Domains = script.Parent.Domains

Lifecycle.run({
	Domains.Input.InputController,
	Domains.Camera.CameraController,
	Domains.Movement.MovementController,
	Domains.Movement.AutoWalk,
	Domains.Loot.LootController,
	Domains.Techniques.TechniqueController,
	Domains.Techniques.SupportPanelController,
	Domains.Progression.ProgressionController,
	Domains.Progression.UnlockPanelController,
	Domains.Items.InventoryController,
	Domains.Items.InventoryPanelController,
	Domains.Forge.ForgeController,
	Domains.Forge.ForgePanelController,
	Domains.Input.TouchAimController,
	Domains.World.MonsterRenderer,
	Domains.World.MonsterVfxController,
	Domains.World.AreaController,
	Domains.World.RespawnController,
	Domains.World.InteractionController,
	Domains.Combat.CombatFeedbackController,
	Domains.Combat.PotionController,
	Domains.Combat.AilmentController,
	Domains.HUD.HUDController,
}, { net = Net })

print("[Client] pronto")
