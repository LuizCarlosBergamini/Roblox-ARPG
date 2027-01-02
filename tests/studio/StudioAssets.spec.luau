--!strict
-- Contrato entre o código e os assets feitos no Studio (CLAUDE.md §16).
-- Se um designer apagar/renomear um asset ou colocar um valor inválido, este spec falha.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local StarterPlayer = game:GetService("StarterPlayer")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local PlaceConfig = require(ReplicatedStorage.Shared.Core.PlaceConfig)
local ptBR: { [string]: string } = require(ReplicatedStorage.Shared.Core.Strings["pt-BR"]) :: any
local AreaRules = require(ReplicatedStorage.Shared.Domains.World.AreaRules)
local Areas = require(ReplicatedStorage.Shared.Domains.World.Data.Areas)
local WorldTypes = require(ReplicatedStorage.Shared.Domains.World.WorldTypes)
local InteractionRules = require(ReplicatedStorage.Shared.Domains.World.InteractionRules)
local RespawnRules = require(ReplicatedStorage.Shared.Domains.World.RespawnRules)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local Themes = require(ReplicatedStorage.Shared.Domains.World.Data.Themes)
local Places = require(ReplicatedStorage.Shared.Domains.World.Data.Places)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local EquipmentSlots = require(ReplicatedStorage.Shared.Domains.Items.Data.EquipmentSlots)
local Rarities = require(ReplicatedStorage.Shared.Domains.Items.Data.Rarities)
local ClientDomains = StarterPlayer.StarterPlayerScripts.Client.Domains
local CameraConfig = require(ClientDomains.Camera.CameraConfig)
local MovementController = require(ClientDomains.Movement.MovementController)
local InputController = require(ClientDomains.Input.InputController)
local PotionController = require(ClientDomains.Combat.PotionController)
local AilmentController = require(ClientDomains.Combat.AilmentController)
local Ailments = require(ReplicatedStorage.Shared.Domains.Combat.Data.Ailments)
local TooltipHost = require(ClientDomains.Techniques.TooltipHost)
local TouchAimController = require(ClientDomains.Input.TouchAimController)
local HUDController = require(ClientDomains.HUD.HUDController)
local CombatFeedbackController = require(ClientDomains.Combat.CombatFeedbackController)
local ImpactConfig = require(ClientDomains.Combat.ImpactConfig)
local AnimationRules = require(ReplicatedStorage.Shared.Domains.Techniques.AnimationRules)
local TechniqueAnimator = require(ClientDomains.Techniques.TechniqueAnimator)
local GaleSlashVFX = require(ClientDomains.Techniques.VFX.GaleSlash)
local SpiralCoreVFX = require(ClientDomains.Techniques.VFX.SpiralCore)
local CelestialCannonVFX = require(ClientDomains.Techniques.VFX.CelestialCannon)
local PhantomEchoVFX = require(ClientDomains.Techniques.VFX.PhantomEcho)
local FlashStepVFX = require(ClientDomains.Techniques.VFX.FlashStep)
local SupportPanelController = require(ClientDomains.Techniques.SupportPanelController)
local UnlockPanelController = require(ClientDomains.Progression.UnlockPanelController)
local LootController = require(ClientDomains.Loot.LootController)
local InventoryPanelController = require(ClientDomains.Items.InventoryPanelController)
local ForgePanelController = require(ClientDomains.Forge.ForgePanelController)
local MonsterRenderer = require(ClientDomains.World.MonsterRenderer)
local MonsterVfxController = require(ClientDomains.World.MonsterVfxController)
local AreaController = require(ClientDomains.World.AreaController)
local InteractionController = require(ClientDomains.World.InteractionController)
local RespawnController = require(ClientDomains.World.RespawnController)
local AreaService = require(ServerScriptService.Server.Domains.World.AreaService)
local InstanceService = require(ServerScriptService.Server.Domains.World.InstanceService)

-- Telas do StarterGui compartilhadas entre os places como Packages (§17).
local SHARED_SCREENS = {
	"AreaBanner",
	"Banner",
	"DeathScreen",
	"ForgePanel",
	"HUD",
	"InventoryPanel",
	"LootMessage",
	"MobileControls",
	"SupportPanel",
	"UnlockPanel",
}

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
		expect.falsy(#problems > 0, `{instance:GetFullName()}: {table.concat(problems, "; ")}`)
	end

	local function expectChild(parent: Instance, name: string, className: string): Instance
		local child = parent:FindFirstChild(name, true)
		expect.falsy(not (child and child:IsA(className)), `{parent:GetFullName()}: falta {name} ({className})`)
		return child :: Instance
	end

	local function vfx(name: string): Instance
		local template = find(ReplicatedStorage, { "Assets", "VFX", name })
		expect.truthy(template, `falta ReplicatedStorage.Assets.VFX.{name}`)
		return template :: Instance
	end

	-- Config da câmera existe e todos os Attributes são válidos.
	t.test("ReplicatedStorage.Config.Camera exists with valid attributes", function()
		local camera = find(ReplicatedStorage, { "Config", "Camera" })
		expect.truthy(camera)
		local _, problems = CameraConfig.fromAttributes((camera :: Instance):GetAttributes())
		expect.falsy(#problems > 0, table.concat(problems, "; "))
	end)

	-- Peso dos golpes (congelada e tremor): a config existe e todos os Attributes são válidos.
	t.test("ReplicatedStorage.Config.ImpactFeel exists with valid attributes", function()
		local impact = find(ReplicatedStorage, { "Config", "ImpactFeel" })
		expect.truthy(impact, "falta ReplicatedStorage.Config.ImpactFeel")
		expectNoProblems(impact :: Instance, ImpactConfig.SPEC)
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

	-- Molde de efeito pintado: traços com ao menos um estágio e âncoras que só soltam partículas
	-- quando o código manda.
	local function expectPainted(model: Instance, strokes: { string }, anchors: { string })
		for _, name in strokes do
			local stroke = expectChild(model, name, "Model")
			local stages = 0
			for _, piece in stroke:GetChildren() do
				if string.match(piece.Name, "^Stage[123]$") then
					stages += 1
				elseif not string.match(piece.Name, "^Core[123]$") then
					error(`{piece:GetFullName()}: o nome deve ser Stage1-3 ou Core1-3`)
				end
				-- Bola lisa (miolo de energia) é a única peça sem pincelada.
				if not (piece:IsA("Part") and piece.Shape == Enum.PartType.Ball) then
					expect.truthy(piece:IsA("MeshPart"), `{piece:GetFullName()} deveria ser MeshPart`)
					expectChild(piece, "SurfaceAppearance", "SurfaceAppearance")
				end
			end
			expect.truthy(stages > 0)
		end
		for _, name in anchors do
			local anchor = expectChild(model, name, "BasePart") :: BasePart
			expect.equal(anchor.Transparency, 1)
			for _, emitter in anchor:GetDescendants() do
				if emitter:IsA("ParticleEmitter") then
					expect.falsy(emitter.Enabled)
					expect.equal(type(emitter:GetAttribute("EmitCount")), "number")
				end
			end
		end
	end

	-- Toda técnica tem um template de VFX com as peças que o módulo de VFX usa.
	t.test("every technique has a VFX template with the parts its module uses", function()
		for id in Techniques do
			vfx(id)
		end
		expectChild(vfx("GaleSlash"), "Projectile", "BasePart")
		local spiral = vfx("SpiralCore")
		expectChild(spiral, "Sphere", "BasePart")
		expectNoProblems(spiral, SpiralCoreVFX.SPEC)

		local cannon = vfx("CelestialCannon")
		expectChild(cannon, "ChargeOrb", "BasePart")
		expectChild(cannon, "Beam", "BasePart")
		expectNoProblems(cannon, CelestialCannonVFX.SPEC)

		local echo = vfx("PhantomEcho")
		expectChild(echo, "Ghost", "Highlight")
		expectNoProblems(echo, PhantomEchoVFX.SPEC)
		-- Clones são espectros: o grupo existe e não colide com nenhum grupo (inclusive os
		-- criados depois — um grupo novo colide com todos por padrão e quebra este teste).
		local PhysicsService = game:GetService("PhysicsService")
		local spectre = PhantomEchoVFX.COLLISION_GROUP
		expect.truthy(PhysicsService:IsCollisionGroupRegistered(spectre))
		for _, group in PhysicsService:GetRegisteredCollisionGroups() do
			expect.falsy(PhysicsService:CollisionGroupsAreCollidable(spectre, group.name))
		end

		local flash = vfx("FlashStep")
		expectNoProblems(flash, FlashStepVFX.SPEC)
		local strike = expectChild(flash, "Strike", "Model")
		expectPainted(strike, FlashStepVFX.STROKES, FlashStepVFX.ANCHORS)
	end)

	-- Cada clipe de TechniqueAnimations existe nas duas camadas, publicado (AnimationId) e com as
	-- transições válidas.
	t.test("every technique clip and its legs layer are published animations", function()
		local folder = expectChild(expectChild(ReplicatedStorage, "Assets", "Folder"), "Animations", "Folder")
		for id in Techniques do
			local clips = expectChild(folder, id, "Folder")
			for _, name in AnimationRules.clipNames(id) do
				for _, full in { name, name .. AnimationRules.LEGS_SUFFIX } do
					local animation = expectChild(clips, full, "Animation") :: Animation
					expect.truthy(
						string.match(animation.AnimationId, "%d+"),
						`{animation:GetFullName()}: AnimationId vazio (publicar o clipe)`
					)
				end
				expectNoProblems(expectChild(clips, name, "Animation"), TechniqueAnimator.SPEC)
			end
		end
	end)

	-- Efeitos pintados: cada módulo lista os moldes (TEMPLATES) que clona, com traços e âncoras.
	t.test("every painted effect has the strokes and anchors its module draws", function()
		expectNoProblems(vfx("GaleSlash"), GaleSlashVFX.SPEC)
		for id, module in
			{
				GaleSlash = GaleSlashVFX,
				SpiralCore = SpiralCoreVFX,
				CelestialCannon = CelestialCannonVFX,
				PhantomEcho = PhantomEchoVFX,
			} :: { [string]: any }
		do
			for name, contract in module.TEMPLATES do
				expectPainted(expectChild(vfx(id), name, "Model"), contract.strokes, contract.anchors)
			end
		end
	end)

	-- Painel de suportes: peças que o controlador procura, templates com os filhos certos
	-- (escondidos; o código mostra os clones), Attributes válidos e StringKeys conhecidas.
	t.test("SupportPanel has its parts, hidden templates and valid string keys", function()
		local panel = StarterGui:FindFirstChild("SupportPanel")
		expect.truthy(panel and panel:IsA("ScreenGui"))
		local root = panel :: ScreenGui
		expect.falsy(root.ResetOnSpawn)
		for partName, className in SupportPanelController.PARTS do
			expectChild(root, partName, className)
		end
		local templates = expectChild(root, "Templates", "Folder")
		for templateName, parts in SupportPanelController.TEMPLATE_PARTS do
			local template = expectChild(templates, templateName, "GuiObject") :: GuiObject
			expect.falsy(template.Visible, `{template:GetFullName()} deveria estar invisível (é só molde)`)
			for partName, className in parts do
				expectChild(template, partName, className)
			end
		end
		expectNoProblems(root, SupportPanelController.SPEC)
		for _, descendant in root:GetDescendants() do
			local key = descendant:GetAttribute("StringKey")
			expect.falsy(
				key ~= nil and (type(key) ~= "string" or ptBR[key] == nil),
				`{descendant:GetFullName()}: StringKey inválida ({tostring(key)})`
			)
		end
	end)

	-- Tela de desbloqueios: peças, template escondido, Attributes e StringKeys válidas.
	t.test("UnlockPanel has its parts, a hidden card template and valid string keys", function()
		local panel = StarterGui:FindFirstChild("UnlockPanel")
		expect.truthy(panel and panel:IsA("ScreenGui"))
		local root = panel :: ScreenGui
		expect.falsy(root.ResetOnSpawn)
		for partName, className in UnlockPanelController.PARTS do
			expectChild(root, partName, className)
		end
		for _, listName in UnlockPanelController.LISTS do
			expectChild(root, listName, "GuiObject")
		end
		local templates = expectChild(root, "Templates", "Folder")
		for templateName, parts in UnlockPanelController.TEMPLATE_PARTS do
			local template = expectChild(templates, templateName, "GuiObject") :: GuiObject
			expect.falsy(template.Visible, `{template:GetFullName()} deveria estar invisível (é só molde)`)
			for partName, className in parts do
				expectChild(template, partName, className)
			end
		end
		expectNoProblems(root, UnlockPanelController.SPEC)
		for _, descendant in root:GetDescendants() do
			local key = descendant:GetAttribute("StringKey")
			expect.falsy(
				key ~= nil and (type(key) ~= "string" or ptBR[key] == nil),
				`{descendant:GetFullName()}: StringKey inválida ({tostring(key)})`
			)
		end
	end)

	-- O inventário fica encaixado ao lado da forja e seus tooltips (comparação) podem passar por cima
	-- dela: ele precisa ficar na frente, senão a forja (mesma ordem) cobre o tooltip.
	t.test("InventoryPanel is drawn above ForgePanel", function()
		local inventory = StarterGui:FindFirstChild("InventoryPanel")
		local forge = StarterGui:FindFirstChild("ForgePanel")
		expect.truthy(inventory and inventory:IsA("ScreenGui"))
		expect.truthy(forge and forge:IsA("ScreenGui"))
		expect.falsy(
			(inventory :: ScreenGui).DisplayOrder <= (forge :: ScreenGui).DisplayOrder,
			"InventoryPanel.DisplayOrder precisa ser maior que o de ForgePanel (tooltip acima da forja)"
		)
	end)

	-- Tela de inventário: peças, moldes escondidos, Attributes e StringKeys válidas; os ícones
	-- de slot (Config.ItemIcons, um por iconKey de EquipmentSlots) e as cores por raridade
	-- (Config.Loot, as mesmas do rótulo no chão) existem.
	t.test("InventoryPanel has its parts, hidden templates, icons and valid string keys", function()
		local panel = StarterGui:FindFirstChild("InventoryPanel")
		expect.truthy(panel and panel:IsA("ScreenGui"))
		local root = panel :: ScreenGui
		expect.falsy(root.ResetOnSpawn)
		for partName, className in InventoryPanelController.PARTS do
			expectChild(root, partName, className)
		end
		local templates = expectChild(root, "Templates", "Folder")
		for templateName, parts in InventoryPanelController.TEMPLATE_PARTS do
			local template = expectChild(templates, templateName, "GuiObject") :: GuiObject
			expect.falsy(template.Visible, `{template:GetFullName()} deveria estar invisível (é só molde)`)
			for partName, className in parts do
				expectChild(template, partName, className)
			end
		end
		expect.truthy(expectChild(templates, "ItemCell", "GuiButton"))
		expect.truthy(expectChild(templates, "AffixLine", "TextLabel"))
		expectNoProblems(root, InventoryPanelController.SPEC)
		for _, descendant in root:GetDescendants() do
			local key = descendant:GetAttribute("StringKey")
			expect.falsy(
				key ~= nil and (type(key) ~= "string" or ptBR[key] == nil),
				`{descendant:GetFullName()}: StringKey inválida ({tostring(key)})`
			)
		end

		local icons = find(ReplicatedStorage, { "Config", InventoryPanelController.ICON_CONFIG })
		expect.truthy(icons, `falta ReplicatedStorage.Config.{InventoryPanelController.ICON_CONFIG}`)
		expectNoProblems(icons :: Instance, InventoryPanelController.ICON_SPEC)
		for _, slotDef in EquipmentSlots do
			local id = (icons :: Instance):GetAttribute(slotDef.iconKey)
			expect.falsy(type(id) ~= "string" or id == "", `Config.ItemIcons.{slotDef.iconKey}: sem imagem`)
		end
		local rarityConfig = find(ReplicatedStorage, { "Config", InventoryPanelController.RARITY_CONFIG })
		expect.truthy(rarityConfig, `falta ReplicatedStorage.Config.{InventoryPanelController.RARITY_CONFIG}`)
		for rarity in Rarities do
			expect.falsy(
				typeof((rarityConfig :: Instance):GetAttribute(`{rarity}Color`)) ~= "Color3",
				`Config.{InventoryPanelController.RARITY_CONFIG}: falta {rarity}Color`
			)
		end
	end)

	-- Tela da forja: peças, moldes escondidos, Attributes e StringKeys válidas.
	t.test("ForgePanel has its parts, hidden templates and valid string keys", function()
		local panel = StarterGui:FindFirstChild("ForgePanel")
		expect.truthy(panel and panel:IsA("ScreenGui"))
		local root = panel :: ScreenGui
		expect.falsy(root.ResetOnSpawn)
		for partName, className in ForgePanelController.PARTS do
			expectChild(root, partName, className)
		end
		local templates = expectChild(root, "Templates", "Folder")
		for templateName, parts in ForgePanelController.TEMPLATE_PARTS do
			local template = expectChild(templates, templateName, "GuiObject") :: GuiObject
			expect.falsy(template.Visible, `{template:GetFullName()} deveria estar invisível (é só molde)`)
			for partName, className in parts do
				expectChild(template, partName, className)
			end
		end
		expectChild(templates, "ShardEntry", "GuiButton")
		expectNoProblems(root, ForgePanelController.SPEC)
		for _, descendant in root:GetDescendants() do
			local key = descendant:GetAttribute("StringKey")
			expect.falsy(
				key ~= nil and (type(key) ~= "string" or ptBR[key] == nil),
				`{descendant:GetFullName()}: StringKey inválida ({tostring(key)})`
			)
		end
		for _, key in { "forge.addSymbol", "forge.upgradeSymbol", "forge.cost", "forge.costExact" } do
			expect.truthy(ptBR[key])
		end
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
		expectChild(telegraph, "Line", "BasePart")
		expectNoProblems(telegraph, CombatFeedbackController.TELEGRAPH_SPEC)

		local aim = vfx("AimIndicator")
		expectChild(aim, "Arrow", "BasePart")
		expectChild(aim, "Circle", "BasePart")
	end)

	-- Visual dos monstros além do corpo: contorno dos raros e o projétil de cada ataque à
	-- distância (Assets.VFX.<vfxId>.Projectile, MonsterVfxController).
	t.test("rare highlight and every monster projectile template exist", function()
		local highlight = vfx("RareHighlight")
		expect.truthy(highlight:IsA("Highlight"))
		expectNoProblems(highlight, MonsterRenderer.RARE_HIGHLIGHT_SPEC)
		expect.truthy(#MonsterVfxController.VFX_IDS > 0)
		for _, vfxId in MonsterVfxController.VFX_IDS do
			expectChild(vfx(vfxId), "Projectile", "BasePart")
		end
	end)

	-- Monstros são desenhados pelo cliente (MonsterRenderer): todo monstro tem template em
	-- ReplicatedStorage.Assets.Monsters com Root, animação, barra de vida e colisor local.
	-- Sem Humanoid: o servidor não simula corpo e o Humanoid é o custo mais caro por monstro.
	t.test("every monster has a client template with Root, animator, HealthBar and Collider", function()
		local templates = find(ReplicatedStorage, { "Assets", "Monsters" })
		expect.truthy(templates, "falta ReplicatedStorage.Assets.Monsters")
		expectNoProblems(templates :: Instance, MonsterRenderer.SPEC)
		for _, def in Monsters do
			local template = (templates :: Instance):FindFirstChild(def.templateName)
			expect.falsy(
				not (template and template:IsA("Model")),
				`falta ReplicatedStorage.Assets.Monsters.{def.templateName}`
			)
			local model = template :: Model
			local root = model:FindFirstChild("Root")
			expect.falsy(not (root and root:IsA("BasePart")), `{model:GetFullName()}: falta a parte Root`)
			expect.falsy(
				model.PrimaryPart ~= root,
				`{model:GetFullName()}: PrimaryPart precisa ser Root (o pivot do monstro)`
			)
			local controller = expectChild(model, "AnimationController", "AnimationController")
			expectChild(controller, "Animator", "Animator")
			local bar = expectChild(model, "HealthBar", "BillboardGui")
			expectChild(bar, "Fill", "GuiObject")
			expectChild(model, "Collider", "BasePart")
			expect.falsy(
				model:FindFirstChildWhichIsA("Humanoid", true),
				`{model:GetFullName()}: template de monstro não usa Humanoid`
			)
		end
	end)

	-- Rig enxuto: o template não traz o que um inimigo não usa (scripts, Humanoid, dados de
	-- avatar, ragdoll) e tem poucas instâncias — cada uma é multiplicada por todo monstro na tela.
	-- Partes além da Root ficam presas por juntas (o código só move a Root).
	t.test("every monster template is lean and has Idle and Walk animations", function()
		local FORBIDDEN = {
			"LuaSourceContainer",
			"Humanoid",
			"BindableFunction",
			"HumanoidDescription",
			"BodyPartDescription",
			"WrapTarget",
			"FaceControls",
			"BallSocketConstraint",
			"NoCollisionConstraint",
			"ValueBase",
		}
		local MAX_INSTANCES = 60
		for _, def in Monsters do
			local model = find(ReplicatedStorage, { "Assets", "Monsters", def.templateName }) :: Instance
			local descendants = model:GetDescendants()
			expect.falsy(
				#descendants > MAX_INSTANCES,
				`{model:GetFullName()}: {#descendants} instâncias (máximo {MAX_INSTANCES})`
			)
			for _, descendant in descendants do
				for _, className in FORBIDDEN do
					expect.falsy(
						descendant:IsA(className),
						`{descendant:GetFullName()} ({descendant.ClassName}) não deveria estar no template`
					)
				end
			end
			local animations = model:FindFirstChild("Animations") :: Instance
			expect.truthy(animations, `{model:GetFullName()}: falta a pasta Animations`)
			for _, name in { "Idle", "Walk" } do
				local animation = animations:FindFirstChild(name)
				expect.falsy(
					not (animation and animation:IsA("Animation") and animation.AnimationId ~= ""),
					`{animations:GetFullName()}: falta a Animation {name}`
				)
			end
		end
	end)

	-- HUD com as duas barras e os 5 slots da barra de técnicas.
	t.test("HUD has the bars, XP/level parts and every technique slot", function()
		local hud = StarterGui:FindFirstChild("HUD")
		expect.truthy(hud and hud:IsA("ScreenGui"))
		local root = hud :: Instance
		for _, barName in { "HealthBar", "EnergyBar" } do
			local bar = expectChild(root, barName, "GuiObject")
			expectChild(bar, "Fill", "GuiObject")
			expectChild(bar, "Label", "TextLabel")
		end
		for partName, className in HUDController.PROGRESS_PARTS do
			expectChild(root, partName, className)
		end
		local xpBar = expectChild(root, "XpBar", "GuiObject")
		expectChild(xpBar, "Fill", "GuiObject")
		expectChild(xpBar, "Label", "TextLabel")
		expectNoProblems(expectChild(root, "LevelUp", "TextLabel"), HUDController.LEVEL_UP_SPEC)
		local techniqueBar = expectChild(root, "TechniqueBar", "GuiObject")
		for _, slotName in HUDController.SLOT_NAMES do
			local slot = expectChild(techniqueBar, slotName, "GuiObject")
			expectChild(slot, "NameLabel", "TextLabel")
			expectChild(slot, "KeyLabel", "TextLabel")
			expectChild(slot, "Cooldown", "GuiObject")
			expectChild(slot, "CooldownText", "TextLabel")
		end
	end)

	-- Poção de vida: o slot da HUD (cargas, barra da próxima carga, brilho de cura, véu de vazio).
	t.test("HUD has the potion slot with its parts", function()
		local hud = StarterGui:FindFirstChild("HUD")
		expect.truthy(hud and hud:IsA("ScreenGui"))
		local slot = expectChild(hud :: Instance, PotionController.HUD_SLOT, "GuiObject")
		for partName, className in PotionController.SLOT_PARTS do
			expectChild(slot, partName, className)
		end
	end)

	-- Efeitos elementais: um template de VFX por efeito (um Attachment com partículas, clonado no corpo do
	-- alvo) e a fileira de ícones da HUD com um ícone por efeito.
	t.test("every ailment has a VFX template and a HUD icon", function()
		for _, kind in Ailments.KINDS do
			local template = vfx(AilmentController.vfxName(kind))
			expect.truthy(
				template:IsA("Attachment"),
				`{template:GetFullName()} deveria ser um Attachment (o código o prende no corpo do alvo)`
			)
			local emitter = template:FindFirstChildWhichIsA("ParticleEmitter", true)
			expect.truthy(emitter, `{template:GetFullName()} precisa de um ParticleEmitter`)
		end
		local hud = StarterGui:FindFirstChild("HUD") :: Instance
		local row = expectChild(hud, AilmentController.ICONS, "GuiObject")
		for _, kind in Ailments.KINDS do
			local icon = expectChild(row, kind, "GuiObject")
			for partName, className in AilmentController.ICON_PARTS do
				expectChild(icon, partName, className)
			end
		end
	end)

	-- Tooltip de técnicas e suportes: o mesmo molde nas três telas que o usam (TooltipHost clona).
	t.test("SupportPanel, UnlockPanel and HUD each have a hidden, auto-sized Tooltip template", function()
		for _, screenName in { "SupportPanel", "UnlockPanel", "HUD" } do
			local screen = StarterGui:FindFirstChild(screenName)
			expect.truthy(screen and screen:IsA("ScreenGui"))
			local templates = expectChild(screen :: Instance, "Templates", "Folder")
			local tooltip = expectChild(templates, "Tooltip", "GuiObject") :: GuiObject
			expect.falsy(tooltip.Visible, `{tooltip:GetFullName()} deveria estar invisível (é só molde)`)
			expect.falsy(
				tooltip.AutomaticSize ~= Enum.AutomaticSize.Y,
				`{tooltip:GetFullName()} precisa de AutomaticSize = Y (o texto define a altura)`
			)
			for partName, className in TooltipHost.PARTS do
				expectChild(tooltip, partName, className)
			end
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
			local button = (gui :: Instance):FindFirstChild(buttonName, true) :: Instance
			expect.falsy(not (button and button:IsA("GuiButton")), `falta o botão {buttonName}`)
			local key = button:GetAttribute("StringKey")
			expect.falsy(
				type(key) ~= "string" or ptBR[key] == nil,
				`{buttonName}: StringKey inválida ({tostring(key)})`
			)
		end
		local stick = expectChild(gui :: Instance, "AimStick", "GuiObject")
		expectChild(stick, "Ring", "GuiObject")
		expectChild(stick, "Knob", "GuiObject")
		expectNoProblems(stick, TouchAimController.STICK_SPEC)
	end)

	-- No menor celular (área segura de um Galaxy A06 deitado), nenhum botão de toque cobre outro nem
	-- as barras da HUD, e nenhum sai da tela.
	-- Bug: com 5 técnicas, o arco delas ficava embaixo dos botões Itens/Forja/Suportes/Desbloqueios.
	t.test("touch buttons fit the smallest phone without overlapping", function()
		local screen = Vector2.new(705, 280)
		local rects: { { name: string, min: Vector2, max: Vector2 } } = {}
		local function add(object: GuiObject, position: UDim2)
			local size = Vector2.new(
				object.Size.X.Scale * screen.X + object.Size.X.Offset,
				object.Size.Y.Scale * screen.Y + object.Size.Y.Offset
			)
			local corner = Vector2.new(
				position.X.Scale * screen.X + position.X.Offset,
				position.Y.Scale * screen.Y + position.Y.Offset
			) - size * object.AnchorPoint
			table.insert(rects, { name = object.Name, min = corner, max = corner + size })
		end
		local mobile = StarterGui:FindFirstChild("MobileControls") :: Instance
		for _, names in { InputController.TOUCH_BUTTONS :: any, TouchAimController.TECH_BUTTONS :: any } do
			for name in names do
				local button = mobile:FindFirstChild(name, true) :: GuiObject
				add(button, button.Position)
			end
		end
		local hud = StarterGui:FindFirstChild("HUD") :: Instance
		for _, name in { "HealthBar", "EnergyBar", "XpBar", AilmentController.ICONS } do
			local bar = hud:FindFirstChild(name, true) :: GuiObject
			add(bar, bar:GetAttribute("TouchPosition") :: any)
		end
		for index, a in rects do
			expect.falsy(
				a.min.X < 0 or a.min.Y < 0 or a.max.X > screen.X or a.max.Y > screen.Y,
				`{a.name} sai da tela ({a.min} a {a.max})`
			)
			for other = index + 1, #rects do
				local b = rects[other]
				-- Botões redondos vizinhos podem ter os cantos dos retângulos sobrepostos.
				local overlap = a.max:Min(b.max) - a.min:Max(b.min)
				if overlap.X > 0 and overlap.Y > 0 then
					local distance = ((a.min + a.max) / 2 - (b.min + b.max) / 2).Magnitude
					local round = string.match(a.name, "^Tech") or a.name == "DodgeButton"
					local otherRound = string.match(b.name, "^Tech") or b.name == "DodgeButton"
					local radii = ((a.max.X - a.min.X) + (b.max.X - b.min.X)) / 2
					expect.falsy(not (round and otherRound and distance >= radii), `{a.name} e {b.name} se sobrepõem`)
				end
			end
		end
	end)

	-- Todo slot do PC e todo botão de técnica do toque tem custo, véu de desabilitado, brilho
	-- de clique e véu/número de recarga (com FillMode válido); o aviso fica em cada slot do PC
	-- e, no toque, num só label acima dos botões; a config dos tempos existe e é válida.
	-- Bug: no toque não havia recarga, e o aviso de cada botão ficava sob o polegar e sob os
	-- botões vizinhos.
	t.test("technique slots and touch buttons have the technique widgets", function()
		local function expectParts(root: Instance)
			for partName, className in HUDController.TECHNIQUE_WIDGET_PARTS do
				expectChild(root, partName, className)
			end
			expectNoProblems(expectChild(root, "Cooldown", "GuiObject"), HUDController.COOLDOWN_SPEC)
		end
		local hud = StarterGui:FindFirstChild("HUD") :: Instance
		local techniqueBar = expectChild(hud, "TechniqueBar", "GuiObject")
		for _, slotName in HUDController.SLOT_NAMES do
			local slot = expectChild(techniqueBar, slotName, "GuiObject")
			expectParts(slot)
			expectChild(slot, HUDController.SLOT_MESSAGE, "TextLabel")
		end
		local mobile = StarterGui:FindFirstChild("MobileControls") :: Instance
		for buttonName in TouchAimController.TECH_BUTTONS do
			expectParts(expectChild(mobile, buttonName, "GuiButton"))
		end
		local touchMessage = expectChild(mobile, HUDController.TOUCH_MESSAGE, "TextLabel")
		expect.equal(touchMessage.Parent, mobile)
		local config = find(ReplicatedStorage, { "Config", "TechniqueButtons" })
		expect.truthy(config, "falta ReplicatedStorage.Config.TechniqueButtons")
		expectNoProblems(config :: Instance, HUDController.BUTTON_FEEDBACK_SPEC)
		expect.truthy(ptBR["hud.notEnoughEnergy"])
	end)

	-- Greybox da área padrão (Workspace.<AreaId>): entrada, arena, portão, chefe e marcadores.
	local function areaPart(folder: Instance, name: string, className: string): BasePart
		local part = folder:FindFirstChild(name)
		expect.falsy(not (part and part:IsA(className)), `{folder:GetFullName()}: falta {name} ({className})`)
		return part :: BasePart
	end

	-- Cada place (hub, atos) declara no Workspace se tem monstros (sem monstros, sem greybox) e se
	-- permite técnicas.
	local function placeHasMonsters(): boolean
		return PlaceConfig.current().hasMonsters
	end

	-- Mapa gerado: os templates de cada tema, com o pivô e a colisão que o InstanceService espera.
	t.test("a generated-map place has every theme template", function()
		local map = PlaceConfig.map()
		if not map then
			expect.equal(map, nil) -- este place não gera mapa
			return
		end
		expectNoProblems(workspace, PlaceConfig.MAP_SPEC)
		expect.truthy(Themes.defs[map.theme])
		for id in Themes.defs do
			local folder = find(ServerStorage, { "Assets", "Map", id })
			expect.truthy(folder, `falta ServerStorage.Assets.Map.{id}`)
			for _, name in InstanceService.TEMPLATES do
				local template = (folder :: Instance):FindFirstChild(name)
				expect.falsy(
					not (template and template:IsA("PVInstance")),
					`falta ServerStorage.Assets.Map.{id}.{name}`
				)
			end
			local entrance = (folder :: Instance):FindFirstChild("Entrance") :: Instance
			expect.truthy(entrance:IsA("SpawnLocation"))
			-- A mureta é baixa só para a câmera: uma barreira invisível impede passar por cima.
			local barrier = find(folder :: Instance, { "WallLow", "Barrier" }) :: BasePart
			expect.truthy(barrier, `falta ServerStorage.Assets.Map.{id}.WallLow.Barrier`)
			expect.truthy(barrier.CanCollide and barrier.Anchored and barrier.Transparency == 1)
			expect.truthy(barrier.Size.X >= 16 and barrier.Size.Y >= 20)
			for _, name in { "Marker", "Gate" } do
				local part = (folder :: Instance):FindFirstChild(name) :: BasePart
				expect.truthy(part:IsA("BasePart"))
				expect.falsy(part.CanCollide)
				expect.falsy(part.CanQuery)
			end
			for name, interaction in { Chest = "Chest", ReturnPortal = "Travel" } :: { [string]: string } do
				local model = (folder :: Instance):FindFirstChild(name) :: Instance
				expect.truthy(CollectionService:HasTag(model, InteractionRules.TAG))
				expect.equal(model:GetAttribute("Interaction"), interaction)
				expect.truthy(model:FindFirstChild("Prompt", true))
			end
			expectNoProblems((folder :: Instance):FindFirstChild("Gate") :: Instance, AreaController.GATE_SPEC)
			expectNoProblems(
				(folder :: Instance):FindFirstChild("Checkpoint") :: Instance,
				AreaController.CHECKPOINT_SPEC
			)
		end
	end)

	t.test("the Workspace declares whether this place has monsters and allows techniques", function()
		expectNoProblems(workspace, PlaceConfig.SPEC)
	end)

	t.test("a place without the HasMonsters attribute keeps its monsters", function()
		expect.truthy(PlaceConfig.fromAttributes({}).hasMonsters)
		expect.falsy(PlaceConfig.fromAttributes({ HasMonsters = false }).hasMonsters)
		expect.truthy(PlaceConfig.fromAttributes({ HasMonsters = true }).hasMonsters)
		-- Tipo errado vale o padrão (com aviso), não desliga os monstros.
		expect.truthy(PlaceConfig.fromAttributes({ HasMonsters = 0 }).hasMonsters)
	end)

	-- Todo objeto interativo (tag Interactable) tem uma interação conhecida e um prompt com textos.
	t.test("every interactable has a known interaction and a localized prompt", function()
		local checked = 0
		for _, owner in CollectionService:GetTagged(InteractionRules.TAG) do
			if not owner:IsDescendantOf(workspace) then
				continue
			end
			checked += 1
			local interaction = InteractionRules.parse(owner:GetAttribute("Interaction"))
			expect.truthy(interaction, `{owner:GetFullName()}: Attribute Interaction desconhecido`)
			local prompt = owner:FindFirstChild("Prompt", true) :: ProximityPrompt
			expect.truthy(prompt and prompt:IsA("ProximityPrompt"), `{owner:GetFullName()}: falta o Prompt`)
			expectNoProblems(prompt, InteractionController.PROMPT_SPEC)
			expect.truthy(ptBR[prompt:GetAttribute("ActionKey") :: string])
			expect.truthy(ptBR[prompt:GetAttribute("ObjectKey") :: string])
			expect.equal(prompt.KeyboardKeyCode, Enum.KeyCode.E)
			if interaction == "Travel" then
				local destination = owner:GetAttribute("Destination")
				local place = if type(destination) == "string" then Places.defs[destination] else nil
				expect.truthy(place, `{owner:GetFullName()}: Destination não está em Data/Places`)
				expect.truthy((place :: any).placeId ~= game.PlaceId)
				expect.truthy(prompt.Enabled)
			end
		end
		-- No mapa gerado, baús e portal de volta só nascem com o mapa; hub e atos têm os seus no place.
		expect.truthy(checked > 0 or PlaceConfig.map(), "nenhum objeto interativo no Workspace")
	end)

	local function expectPortal(folderName: string, name: string, destination: string)
		local portal = find(workspace, { folderName, name })
		expect.truthy(portal, `falta Workspace.{folderName}.{name}`)
		expect.truthy(CollectionService:HasTag(portal :: Instance, InteractionRules.TAG))
		expect.equal((portal :: Instance):GetAttribute("Interaction"), "Travel")
		expect.equal((portal :: Instance):GetAttribute("Destination"), destination)
	end

	-- Ninguém fica preso: o hub leva ao ato 1, e o ato volta ao hub pela entrada e pela arena.
	t.test("the hub and the act are connected by portals", function()
		if game.PlaceId == Places.defs.Hub.placeId then
			expectPortal("Hub", "PortalAct1", "Act1")
		elseif game.PlaceId == Places.defs.Act1.placeId then
			expectPortal(Areas.DEFAULT_AREA, "PortalHub", "Hub")
			for id, def in Areas.defs do
				if def.boss then
					expectPortal(id, AreaService.PARTS.BossPortal, "Hub")
				end
			end
		else
			expect.truthy(game.PlaceId ~= Places.defs.Hub.placeId) -- nem hub nem ato 1
		end
	end)

	-- O portal de partida tem o tapete de onde o grupo sai.
	t.test("the hub has the run portal with its pad", function()
		if game.PlaceId ~= Places.defs.Hub.placeId then
			expect.truthy(game.PlaceId ~= Places.defs.Hub.placeId) -- só o hub tem portal de partida
			return
		end
		local portal = find(workspace, { "Hub", "PortalRun" })
		if not portal then
			error("falta Workspace.Hub.PortalRun (art/tools/mapkit/studio_runportal.luau)")
		end
		expect.equal((portal :: Instance):GetAttribute("Interaction"), "Run")
		expect.truthy((portal :: Instance):FindFirstChild("Pad"))
	end)

	-- O hub (zona segura) tem o NPC que abre a forja; ele é cenário: ancorado e sem scripts.
	t.test("a safe-zone place has the forge NPC", function()
		if PlaceConfig.current().allowsTechniques then
			expect.truthy(PlaceConfig.current().allowsTechniques) -- não é zona segura
			return
		end
		local npc = find(workspace, { "Hub", "ForgeNpc" })
		expect.falsy(not (npc and npc:IsA("Model")), "falta Workspace.Hub.ForgeNpc (Model)")
		local model = npc :: Model
		expect.truthy(CollectionService:HasTag(model, InteractionRules.TAG))
		expect.equal(model:GetAttribute("Interaction"), "Forge")
		for _, descendant in model:GetDescendants() do
			expect.falsy(descendant:IsA("LuaSourceContainer"))
			if descendant:IsA("BasePart") then
				expect.truthy(descendant.Anchored)
				-- Só o Collider (invisível) bloqueia, como nos monstros: membros sólidos sobrepostos
				-- dão quinas em que o jogador engancha ao rolar contra o NPC.
				expect.equal(descendant.CanCollide, descendant.Name == "Collider")
			end
		end
		expectChild(model, "Collider", "BasePart")
	end)

	-- Roda o teste em toda área dos dados, que precisa existir num place com monstros (o erro diz qual).
	local function eachArea(check: (def: WorldTypes.AreaDef, folder: Instance) -> ())
		if not placeHasMonsters() or PlaceConfig.map() then
			expect.truthy(not placeHasMonsters() or PlaceConfig.map()) -- não há áreas fixas aqui
			return
		end
		for id, def in Areas.defs do
			local folder = workspace:FindFirstChild(id)
			expect.truthy(folder, `falta Workspace.{id}`)
			local ok, err = pcall(check :: (WorldTypes.AreaDef, Instance) -> any, def, folder :: Instance)
			if not ok then
				error(`{id}: {err}`)
			end
		end
	end

	-- Uma única SpawnLocation no Workspace: a entrada da área padrão (o jogador nasce nela).
	t.test("every area has an entrance and only the default one is the spawn", function()
		eachArea(function(def, folder)
			local entrance = areaPart(folder, AreaService.PARTS.Entrance, "BasePart")
			expect.equal(entrance:IsA("SpawnLocation"), def.id == Areas.DEFAULT_AREA)
			if entrance:IsA("SpawnLocation") then
				expect.truthy(entrance.Enabled)
				expect.truthy(entrance.Neutral)
				for _, instance in workspace:GetDescendants() do
					if instance:IsA("SpawnLocation") then
						expect.equal(instance, entrance)
					end
				end
			end
		end)
	end)

	t.test("the boss area has bounds, arena, gate and boss spawn", function()
		eachArea(function(def, folder)
			if not def.boss then
				return
			end
			local parts = AreaService.PARTS
			local bounds = areaPart(folder, parts.Bounds, "BasePart")
			local arena = areaPart(folder, parts.Arena, "BasePart")
			local gate = areaPart(folder, parts.Gate, "BasePart")
			-- O portão é sólido só no cliente do participante; nenhum bloqueia golpes e monstros.
			for _, part in { bounds, arena, gate } do
				expect.falsy(part.CanCollide)
				expect.falsy(part.CanQuery)
			end
			expectNoProblems(gate, AreaController.GATE_SPEC)
			local entrance = areaPart(folder, parts.Entrance, "BasePart")
			local bossSpawn = areaPart(folder, parts.BossSpawn, "BasePart")
			expect.falsy(AreaRules.isInsideRegion(arena.CFrame, arena.Size, entrance.Position))
			expect.truthy(AreaRules.isInsideRegion(arena.CFrame, arena.Size, bossSpawn.Position))
			-- O reinício leva à entrada quem está nesta área, e ninguém das outras.
			for _, part in { entrance, arena, gate, bossSpawn } do
				expect.truthy(AreaRules.isInsideRegion(bounds.CFrame, bounds.Size, part.Position))
			end
			for id in Areas.defs do
				local packs = find(workspace, { id, parts.Packs }) :: Instance
				for _, marker in packs:GetChildren() do
					local position = (marker :: BasePart).Position
					expect.equal(AreaRules.isInsideRegion(bounds.CFrame, bounds.Size, position), id == def.id)
				end
			end
		end)
	end)

	-- Um marcador por pacote dos dados, sem colisão nem raycast (o chão é achado por raycast).
	t.test("every pack of every area has exactly one valid marker", function()
		eachArea(function(def, folder)
			local packs = expectChild(folder, AreaService.PARTS.Packs, "Folder")
			local seen: { [string]: number } = {}
			for _, marker in packs:GetChildren() do
				expect.truthy(marker:IsA("BasePart"))
				local part = marker :: BasePart
				expectNoProblems(part, AreaService.PACK_SPEC)
				local packId = part:GetAttribute("PackId") :: string
				expect.truthy(def.packs[packId], `{part:GetFullName()}: pacote desconhecido {packId}`)
				seen[packId] = (seen[packId] or 0) + 1
				expect.falsy(part.CanCollide)
				expect.falsy(part.CanQuery)
			end
			for packId in def.packs do
				expect.falsy(seen[packId] ~= 1, `pacote {packId}: {seen[packId] or 0} marcadores (esperado 1)`)
			end
		end)
	end)

	-- Faixa de vitória: ScreenGui desligada com um Label que tem StringKey conhecida.
	t.test("StarterGui.Banner exists with a localized label", function()
		local banner = StarterGui:FindFirstChild(AreaController.BANNER_NAME)
		expect.falsy(not (banner and banner:IsA("ScreenGui")), "falta StarterGui.Banner (ScreenGui)")
		expect.falsy(banner.Enabled)
		expectNoProblems(banner, AreaController.BANNER_SPEC)
		local label = expectChild(banner, AreaController.BANNER_LABEL, "TextLabel")
		expectNoProblems(label, AreaController.LABEL_SPEC)
		expect.truthy(ptBR[label:GetAttribute("StringKey") :: string])
	end)

	-- Faixa com o nome da área: ScreenGui desligada com um Label e os tempos em Attributes.
	t.test("StarterGui.AreaBanner exists with a label and valid timings", function()
		local banner = StarterGui:FindFirstChild(AreaController.AREA_BANNER_NAME)
		expect.falsy(not (banner and banner:IsA("ScreenGui")), "falta StarterGui.AreaBanner (ScreenGui)")
		expect.falsy(banner.Enabled)
		expectNoProblems(banner, AreaController.AREA_BANNER_SPEC)
		expectChild(banner, AreaController.BANNER_LABEL, "TextLabel")
	end)

	-- Toda área tem um checkpoint, nenhum dentro da arena. Renascer na entrada da arena: fora dela.
	t.test("every area has checkpoints and the arena entrance is outside the arena", function()
		eachArea(function(def, folder)
			local parts = AreaService.PARTS
			local arena = if def.boss then areaPart(folder, parts.Arena, "BasePart") else nil
			local checkpoints = expectChild(folder, parts.Checkpoints, "Folder")
			expect.truthy(#checkpoints:GetChildren() > 0)
			for _, checkpoint in checkpoints:GetChildren() do
				expect.truthy(checkpoint:IsA("BasePart"))
				local part = checkpoint :: BasePart
				expectNoProblems(part, AreaController.CHECKPOINT_SPEC)
				expect.falsy(arena and AreaRules.isInsideRegion(arena.CFrame, arena.Size, part.Position))
			end
			if arena then
				local arenaEntrance = areaPart(folder, parts.ArenaEntrance, "BasePart")
				expect.falsy(AreaRules.isInsideRegion(arena.CFrame, arena.Size, arenaEntrance.Position))
				expect.falsy(arenaEntrance.CanCollide)
				expect.falsy(arenaEntrance.CanQuery)
			end
		end)
	end)

	-- Tela de morte: título e um botão por opção de renascimento, textos com StringKey conhecida.
	t.test("StarterGui.DeathScreen has a title and a button per respawn option", function()
		local screen = StarterGui:FindFirstChild(RespawnController.GUI_NAME)
		expect.falsy(not (screen and screen:IsA("ScreenGui")), "falta StarterGui.DeathScreen (ScreenGui)")
		expect.falsy(screen.Enabled)
		expect.falsy(screen.ResetOnSpawn)
		local title = expectChild(screen, RespawnController.TITLE, "TextLabel")
		expect.truthy(ptBR[title:GetAttribute("StringKey") :: string])
		local options = expectChild(screen, RespawnController.OPTIONS, "GuiObject")
		for _, option in RespawnRules.OPTIONS do
			local button = options:FindFirstChild(option) :: Instance
			expect.falsy(
				not (button and button:IsA("TextButton")),
				`{options:GetFullName()}: falta o botão {option} (TextButton)`
			)
			expect.truthy(ptBR[button:GetAttribute("StringKey") :: string])
		end
	end)

	-- Loot no chão: template GroundItem (peça + feixe + rótulo clicável), Config.Loot e a
	-- mensagem de "inventário cheio".
	t.test("the ground loot assets exist with valid attributes", function()
		local template = find(ReplicatedStorage, { "Assets", "Loot", "GroundItem" })
		expect.falsy(
			not (template and template:IsA("BasePart")),
			"falta ReplicatedStorage.Assets.Loot.GroundItem (BasePart)"
		)
		expect.truthy((template :: BasePart).Anchored)
		expect.falsy((template :: BasePart).CanCollide)
		expect.falsy((template :: BasePart).CanQuery)
		local billboard = expectChild(template :: Instance, LootController.BILLBOARD_NAME, "BillboardGui")
		-- O fundo do rótulo acompanha o tamanho do nome (AutomaticSize X).
		local itemLabel = expectChild(billboard, LootController.LABEL_NAME, "TextButton") :: TextButton
		expect.equal(itemLabel.AutomaticSize, Enum.AutomaticSize.X)
		local config = find(ReplicatedStorage, { "Config", "Loot" })
		expect.truthy(config, "falta ReplicatedStorage.Config.Loot")
		expectNoProblems(config :: Instance, LootController.SPEC)
		local screen = StarterGui:FindFirstChild(LootController.MESSAGE_GUI)
		expect.falsy(not (screen and screen:IsA("ScreenGui")), "falta StarterGui.LootMessage (ScreenGui)")
		expect.falsy((screen :: ScreenGui).ResetOnSpawn)
		expectChild(screen, LootController.MESSAGE_LABEL, "TextLabel")
		-- Lista de coletas à esquerda: linhas clonadas do Template, empilhadas por um UIListLayout.
		local feed = expectChild(screen, LootController.PICKUP_FEED, "GuiObject")
		expectChild(feed, "UIListLayout", "UIListLayout")
		local line = expectChild(feed, LootController.FEED_TEMPLATE, "TextLabel") :: TextLabel
		expect.equal(line.AutomaticSize, Enum.AutomaticSize.X)
		for _, code in { "InventoryFull", "TooFar", "Unknown", "NotReady" } do
			expect.truthy(ptBR["loot.error." .. code])
		end
	end)

	-- Shard de affix no chão: peça sem colisão + rótulo (não clicável: a coleta é automática).
	t.test("the ground shard template exists", function()
		local template = find(ReplicatedStorage, { "Assets", "Loot", "GroundShard" })
		expect.falsy(
			not (template and template:IsA("BasePart")),
			"falta ReplicatedStorage.Assets.Loot.GroundShard (BasePart)"
		)
		expect.truthy((template :: BasePart).Anchored)
		expect.falsy((template :: BasePart).CanCollide)
		expect.falsy((template :: BasePart).CanQuery)
		local billboard = expectChild(template :: Instance, LootController.BILLBOARD_NAME, "BillboardGui")
		local shardLabel = expectChild(billboard, LootController.LABEL_NAME, "TextLabel") :: TextLabel
		expect.equal(shardLabel.AutomaticSize, Enum.AutomaticSize.X)
		expect.truthy(ptBR["loot.shard"] and ptBR["loot.shardPicked"] and ptBR["loot.shardPickedMany"])
	end)

	-- Assets compartilhados entre places (§17) são Roblox Packages: uma cópia solta num place
	-- (sem PackageLink) deixaria de receber as mudanças publicadas no outro.
	t.test("shared assets are Packages", function()
		local shared: { Instance? } = {
			ReplicatedStorage:FindFirstChild("Config"),
			ReplicatedStorage:FindFirstChild("Assets"),
		}
		local names: { string } = { "Config", "Assets" }
		for _, screenName in SHARED_SCREENS do
			table.insert(shared, StarterGui:FindFirstChild(screenName))
			table.insert(names, screenName)
		end
		for index, name in names do
			local instance = shared[index]
			expect.truthy(instance, `falta o asset compartilhado {name}`)
			expect.truthy(
				(instance :: Instance):FindFirstChildOfClass("PackageLink"),
				`{(instance :: Instance):GetFullName()} não é Package (Convert to Package)`
			)
		end
	end)

	-- Celular: analógico que aparece onde o polegar toca, e só deitado (as telas são feitas para isso).
	t.test("touch uses the dynamic thumbstick and the game is landscape only", function()
		expect.equal(StarterPlayer.DevTouchMovementMode, Enum.DevTouchMovementMode.DynamicThumbstick)
		expect.equal(StarterGui.ScreenOrientation, Enum.ScreenOrientation.LandscapeSensor)
	end)

	-- Renascer é escolha do jogador (RespawnService): o Roblox não recria o personagem sozinho.
	t.test("Players.CharacterAutoLoads is off", function()
		expect.falsy(Players.CharacterAutoLoads)
	end)
end
