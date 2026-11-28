--!strict
-- Contrato entre o código e os assets feitos no Studio (CLAUDE.md §16).
-- Se um designer apagar/renomear um asset ou colocar um valor inválido, este spec falha.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local StarterGui = game:GetService("StarterGui")
local StarterPlayer = game:GetService("StarterPlayer")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local ClientDomains = StarterPlayer.StarterPlayerScripts.Client.Domains
local CameraConfig = require(ClientDomains.Camera.CameraConfig)
local MovementController = require(ClientDomains.Movement.MovementController)
local InputController = require(ClientDomains.Input.InputController)
local TouchAimController = require(ClientDomains.Input.TouchAimController)
local HUDController = require(ClientDomains.HUD.HUDController)
local CombatFeedbackController = require(ClientDomains.Combat.CombatFeedbackController)
local SpiralCoreVFX = require(ClientDomains.Techniques.VFX.SpiralCore)
local Spawner = require(ServerScriptService.Server.Domains.World.Spawner)

return function(t: any)
	local expect = t.expect

	local function find(parent: Instance?, path: { string }): Instance?
		local current = parent
		for _, name in path do
			current = current and current:FindFirstChild(name)
		end
		return current
	end

	local function expectNoProblems(instance: Instance, spec: Attributes.Spec)
		local _, problems = Attributes.sanitize(instance:GetAttributes(), spec)
		if #problems > 0 then
			error(`{instance:GetFullName()}: {table.concat(problems, "; ")}`)
		end
	end

	local function expectChild(parent: Instance, name: string, className: string): Instance
		local child = parent:FindFirstChild(name, true)
		if not (child and child:IsA(className)) then
			error(`{parent:GetFullName()}: falta {name} ({className})`)
		end
		return child :: Instance
	end

	local function vfx(name: string): Instance
		local template = find(ReplicatedStorage, { "Assets", "VFX", name })
		if not template then
			error(`falta ReplicatedStorage.Assets.VFX.{name}`)
		end
		return template :: Instance
	end

	-- Config da câmera existe e todos os Attributes são válidos.
	t.test("ReplicatedStorage.Config.Camera exists with valid attributes", function()
		local camera = find(ReplicatedStorage, { "Config", "Camera" })
		expect.truthy(camera)
		local _, problems = CameraConfig.fromAttributes((camera :: Instance):GetAttributes())
		if #problems > 0 then
			error(table.concat(problems, "; "))
		end
	end)

	-- Template da esquiva perfeita: Highlight "Flash" + BillboardGui "Text" com TextLabel "Label".
	t.test("PerfectDodge VFX template has Flash, Text and Label with valid attributes", function()
		local inst = vfx("PerfectDodge")
		expectChild(inst, "Flash", "Highlight")
		local text = expectChild(inst, "Text", "BillboardGui")
		expectChild(text, "Label", "TextLabel")
		expectNoProblems(inst, MovementController.FEEDBACK_SPEC)
		expect.truthy(ptBR[inst:GetAttribute("StringKey") :: string])
	end)

	-- Toda técnica tem um template de VFX com as peças que o módulo de VFX usa.
	t.test("every technique has a VFX template with the parts its module uses", function()
		for id in Techniques do
			vfx(id)
		end
		expectChild(vfx("GaleSlash"), "Projectile", "BasePart")
		local spiral = vfx("SpiralCore")
		expectChild(spiral, "Sphere", "BasePart")
		expectNoProblems(spiral, SpiralCoreVFX.SPEC)
	end)

	-- Templates de feedback de combate e mira.
	t.test("combat feedback and aim templates exist with valid attributes", function()
		local number = vfx("DamageNumber")
		expect.truthy(number:IsA("BillboardGui"))
		expectChild(number, "Label", "TextLabel")
		expectNoProblems(number, CombatFeedbackController.DAMAGE_NUMBER_SPEC)

		local flash = vfx("HitFlash")
		expect.truthy(flash:IsA("Highlight"))
		expectNoProblems(flash, CombatFeedbackController.HIT_FLASH_SPEC)

		local telegraph = vfx("MonsterTelegraph")
		expectChild(telegraph, "Disc", "BasePart")
		expectNoProblems(telegraph, CombatFeedbackController.TELEGRAPH_SPEC)

		local aim = vfx("AimIndicator")
		expectChild(aim, "Arrow", "BasePart")
		expectChild(aim, "Circle", "BasePart")
	end)

	-- Todo monstro tem template com Humanoid, HumanoidRootPart e barra de vida.
	t.test("every monster has a template with Humanoid, root and HealthBar.Fill", function()
		for _, def in Monsters do
			local template = find(ServerStorage, { "Assets", "Monsters", def.templateName })
			if not (template and template:IsA("Model")) then
				error(`falta ServerStorage.Assets.Monsters.{def.templateName}`)
			end
			local model = template :: Model
			expectChild(model, "Humanoid", "Humanoid")
			expectChild(model, "HumanoidRootPart", "BasePart")
			local bar = expectChild(model, "HealthBar", "BillboardGui")
			expectChild(bar, "Fill", "GuiObject")
			-- Bug: com StreamingEnabled e modo Default, o monstro chegava em pedaços e a barra
			-- não era ligada. Atomic faz o modelo chegar inteiro no cliente.
			if model.ModelStreamingMode ~= Enum.ModelStreamingMode.Atomic then
				error(`ServerStorage.Assets.Monsters.{def.templateName} precisa de ModelStreamingMode = Atomic`)
			end
		end
	end)

	-- Rig enxuto: o template não traz o que um inimigo não usa (scripts de avatar, ragdoll,
	-- dados de roupa/rosto). Cada instância a mais é multiplicada por todo monstro no mapa.
	-- Animações de locomoção ficam na pasta Animations (tocadas pelo servidor).
	t.test("every monster template is lean and has Idle and Walk animations", function()
		local FORBIDDEN = {
			"LuaSourceContainer",
			"BindableFunction",
			"HumanoidDescription",
			"BodyPartDescription",
			"WrapTarget",
			"FaceControls",
			"BallSocketConstraint",
			"NoCollisionConstraint",
			"ValueBase",
		}
		for _, def in Monsters do
			local model = find(ServerStorage, { "Assets", "Monsters", def.templateName }) :: Instance
			for _, descendant in model:GetDescendants() do
				for _, className in FORBIDDEN do
					if descendant:IsA(className) then
						error(`{descendant:GetFullName()} ({descendant.ClassName}) não deveria estar no template`)
					end
				end
			end
			local animations = model:FindFirstChild("Animations")
			if not animations then
				error(`{model:GetFullName()}: falta a pasta Animations`)
			end
			for _, name in { "Idle", "Walk" } do
				local animation = animations:FindFirstChild(name)
				if not (animation and animation:IsA("Animation") and animation.AnimationId ~= "") then
					error(`{animations:GetFullName()}: falta a Animation {name}`)
				end
			end
		end
	end)

	-- HUD com as duas barras e os 5 slots da barra de técnicas.
	t.test("HUD has both bars and every technique slot", function()
		local hud = StarterGui:FindFirstChild("HUD")
		expect.truthy(hud and hud:IsA("ScreenGui"))
		local root = hud :: Instance
		for _, barName in { "HealthBar", "EnergyBar" } do
			local bar = expectChild(root, barName, "GuiObject")
			expectChild(bar, "Fill", "GuiObject")
			expectChild(bar, "Label", "TextLabel")
		end
		local techniqueBar = expectChild(root, "TechniqueBar", "GuiObject")
		for _, slotName in HUDController.SLOT_NAMES do
			local slot = expectChild(techniqueBar, slotName, "GuiObject")
			expectChild(slot, "NameLabel", "TextLabel")
			expectChild(slot, "KeyLabel", "TextLabel")
			expectChild(slot, "Cooldown", "GuiObject")
			expectChild(slot, "CooldownText", "TextLabel")
		end
	end)

	-- Cada botão de toque esperado existe em StarterGui.MobileControls, com StringKey válida,
	-- mais o joystick de mira.
	t.test("MobileControls has every touch button and the aim stick", function()
		local gui = StarterGui:FindFirstChild("MobileControls")
		expect.truthy(gui and gui:IsA("ScreenGui"))
		local names: { string } = {}
		for buttonName in InputController.TOUCH_BUTTONS do
			table.insert(names, buttonName)
		end
		for buttonName in TouchAimController.TECH_BUTTONS do
			table.insert(names, buttonName)
		end
		for _, buttonName in names do
			local button = (gui :: Instance):FindFirstChild(buttonName, true)
			if not (button and button:IsA("GuiButton")) then
				error(`falta o botão {buttonName}`)
			end
			local key = button:GetAttribute("StringKey")
			if type(key) ~= "string" or ptBR[key] == nil then
				error(`{buttonName}: StringKey inválida ({tostring(key)})`)
			end
		end
		local stick = expectChild(gui :: Instance, "AimStick", "GuiObject")
		expectChild(stick, "Ring", "GuiObject")
		expectChild(stick, "Knob", "GuiObject")
		expectNoProblems(stick, TouchAimController.STICK_SPEC)
	end)

	-- Todo slot do PC e todo botão de técnica do toque tem custo, véu de desabilitado,
	-- brilho de clique e aviso; a config dos tempos existe e é válida.
	t.test("technique slots and touch buttons have the energy cost widgets", function()
		local function expectParts(root: Instance)
			for partName, className in HUDController.COST_WIDGET_PARTS do
				expectChild(root, partName, className)
			end
		end
		local hud = StarterGui:FindFirstChild("HUD") :: Instance
		local techniqueBar = expectChild(hud, "TechniqueBar", "GuiObject")
		for _, slotName in HUDController.SLOT_NAMES do
			expectParts(expectChild(techniqueBar, slotName, "GuiObject"))
		end
		local mobile = StarterGui:FindFirstChild("MobileControls") :: Instance
		for buttonName in TouchAimController.TECH_BUTTONS do
			expectParts(expectChild(mobile, buttonName, "GuiButton"))
		end
		local config = find(ReplicatedStorage, { "Config", "TechniqueButtons" })
		if not config then
			error("falta ReplicatedStorage.Config.TechniqueButtons")
		end
		expectNoProblems(config :: Instance, HUDController.BUTTON_FEEDBACK_SPEC)
		expect.truthy(ptBR["hud.notEnoughEnergy"])
	end)

	-- Todo ponto de spawn é uma Part com MonsterId conhecido; existe pelo menos um.
	t.test("every MonsterSpawn is a part with a valid MonsterId", function()
		local points = CollectionService:GetTagged(Spawner.TAG)
		expect.truthy(#points > 0)
		for _, instance in points do
			expect.truthy(instance:IsA("BasePart"))
			expectNoProblems(instance, Spawner.SPEC)
		end
	end)
end
