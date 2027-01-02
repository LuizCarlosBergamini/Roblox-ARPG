-- Run ONCE in Studio's command bar (edit mode) in the place that generates maps.
-- Creates greybox templates in ServerStorage.Assets.Map.Dojo and sets the Workspace Attributes, so a
-- generated map can be played before the real art exists. It never overwrites an existing template.
-- One ChangeHistoryService recording: Ctrl+Z removes everything.
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")

local recording = ChangeHistoryService:TryBeginRecording("Map greybox")

local function child(parent, name)
	local folder = parent:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = parent
	end
	return folder
end

local theme = child(child(child(ServerStorage, "Assets"), "Map"), "Dojo")

-- pivotY: where the pivot sits inside the part, from its centre (+ = top face, - = bottom face).
local function template(name, size, pivotY, color, props, className)
	if theme:FindFirstChild(name) then
		return
	end
	local part = Instance.new(className or "Part")
	part.Name = name
	part.Size = size
	part.Anchored = true
	part.Color = Color3.fromHex(color)
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.PivotOffset = CFrame.new(0, pivotY * size.Y / 2, 0)
	for key, value in props or {} do
		part[key] = value
	end
	part.Parent = theme
	return part
end

-- Barreira invisível sobre a mureta: ela é baixa só para a câmera, ninguém passa por cima.
local function addBarrier(wall)
	if not wall or wall:FindFirstChild("Barrier") then
		return
	end
	local barrier = Instance.new("Part")
	barrier.Name = "Barrier"
	barrier.Size = Vector3.new(16, 30, 1.6)
	-- A base fica no chão (o pivô da mureta), e a barreira anda junto no PivotTo.
	barrier.CFrame = wall.CFrame * CFrame.new(0, -wall.Size.Y / 2 + barrier.Size.Y / 2, 0)
	barrier.Anchored = true
	barrier.Transparency = 1
	barrier.CastShadow = false
	barrier.CanTouch = false
	barrier.Parent = wall
end

local ghost = { CanCollide = false, CanQuery = false, CanTouch = false }

template("Floor", Vector3.new(64, 1, 64), 1, "#C1B6A4")
template("WallTall", Vector3.new(16, 10, 1.6), -1, "#7A5D55")
template("WallLow", Vector3.new(16, 3.2, 1.6), -1, "#5F4747")
addBarrier(theme:FindFirstChild("WallLow"))
template("Entrance", Vector3.new(8, 0.4, 8), -1, "#A7BA95", {
	CanCollide = false,
	Neutral = true,
	Duration = 0,
}, "SpawnLocation")
local checkpoint = template("Checkpoint", Vector3.new(6, 0.4, 6), -1, "#6E6E78", ghost)
if checkpoint then
	checkpoint:SetAttribute("ActiveColor", Color3.fromRGB(90, 220, 255))
	checkpoint:SetAttribute("InactiveColor", Color3.fromRGB(110, 110, 120))
end
local gate = template("Gate", Vector3.new(32, 8, 1), -1, "#1C1A2B", ghost)
if gate then
	gate:SetAttribute("LockedTransparency", 0.2)
	gate:SetAttribute("OpenTransparency", 0.85)
end
local marker = template("Marker", Vector3.new(2, 0.2, 2), 0, "#E9E4DA", ghost)
if marker then
	marker.Transparency = 1
end

-- Objeto interativo: Model com prompt "Prompt" (E), a tag Interactable e os Attributes pedidos.
local CollectionService = game:GetService("CollectionService")

local function interactable(name, parts, promptKeys, attributes)
	if theme:FindFirstChild(name) then
		return
	end
	local model = Instance.new("Model")
	model.Name = name
	local base
	for index, spec in parts do
		local part = Instance.new("Part")
		part.Name = spec.name
		part.Size = spec.size
		part.CFrame = CFrame.new(spec.position)
		part.Color = Color3.fromHex(spec.color)
		part.Material = spec.material or Enum.Material.SmoothPlastic
		part.Anchored = true
		for key, value in spec.props or {} do
			part[key] = value
		end
		part.Parent = model
		if index == 1 then
			base = part
		end
	end
	-- Pivô na base (no chão).
	base.PivotOffset = CFrame.new(0, -base.Size.Y / 2, 0)
	model.PrimaryPart = base
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Prompt"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("ActionKey", promptKeys[1])
	prompt:SetAttribute("ObjectKey", promptKeys[2])
	prompt.Parent = base
	for key, value in attributes do
		model:SetAttribute(key, value)
	end
	CollectionService:AddTag(model, "Interactable")
	model.Parent = theme
end

interactable("Chest", {
	{ name = "Base", size = Vector3.new(4, 2.4, 2.6), position = Vector3.new(0, 1.2, 0), color = "#7A4E33" },
	{ name = "Lid", size = Vector3.new(4.2, 0.8, 2.8), position = Vector3.new(0, 2.8, 0), color = "#D9A441" },
}, { "interaction.chest.action", "interaction.chest.object" }, { Interaction = "Chest" })

interactable("ReturnPortal", {
	{
		name = "Gate",
		size = Vector3.new(6, 9, 1),
		position = Vector3.new(0, 4.5, 0),
		color = "#5AC8FF",
		material = Enum.Material.Neon,
		props = { CanCollide = false, Transparency = 0.35 },
	},
}, { "interaction.travel.action", "interaction.travel.Hub" }, { Interaction = "Travel", Destination = "Hub" })

workspace:SetAttribute("HasMonsters", true)
workspace:SetAttribute("AllowsTechniques", true)
workspace:SetAttribute("MapTheme", "Dojo")
workspace:SetAttribute("MapSeed", workspace:GetAttribute("MapSeed") or 0)
workspace:SetAttribute("MapLevel", workspace:GetAttribute("MapLevel") or 0)

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print("Greybox ready in ServerStorage.Assets.Map.Dojo. Delete the Baseplate and any SpawnLocation in Workspace.")
