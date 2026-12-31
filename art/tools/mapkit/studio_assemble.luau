-- Run in Studio's command bar (edit mode) in a place that generates maps. Builds the Dojo templates
-- from the uploaded kit (art/export/kit/dojo) into ServerStorage.Assets.Map.Dojo, replacing the
-- greybox Floor/WallTall/WallLow. Entrance, Checkpoint, Gate and Marker stay as studio_greybox made them.
-- One ChangeHistoryService recording: Ctrl+Z undoes everything.
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")

local PALETTE = "rbxassetid://129855166283040"

-- template name, asset id, pivot height (1 = top face, -1 = bottom face), collides, folder
local PIECES = {
	{ "Floor", 140004355964834, 1, true },
	{ "WallTall", 72833239314946, -1, true },
	{ "WallLow", 105642150371388, -1, true },
	{ "Post_Wood_Tall", 118691142967696, -1, true, "Props" },
	{ "Post_Wood_Low", 76738829696734, -1, true, "Props" },
	{ "Training_Post", 129578283276875, -1, true, "Props" },
	{ "Staff_Rack", 91478798564739, -1, true, "Props" },
	{ "Floor_Lamp", 120756976531562, -1, false, "Props" },
}

local function child(parent: Instance, name: string): Instance
	local folder = parent:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = parent
	end
	return folder
end

-- Barreira invisível sobre a mureta: ela é baixa só para a câmera, ninguém passa por cima.
local function addBarrier(wall: MeshPart)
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

-- Carrega tudo antes de mexer no place: se um asset falhar, nada muda.
local meshes = {}
for _, piece in PIECES do
	local model = InsertService:LoadAsset(piece[2])
	local mesh = model:FindFirstChildWhichIsA("MeshPart", true)
	assert(mesh, `{piece[1]}: o asset {piece[2]} não tem MeshPart`)
	meshes[piece[1]] = mesh
end

local recording = ChangeHistoryService:TryBeginRecording("Dojo kit templates")
local theme = child(child(child(ServerStorage, "Assets"), "Map"), "Dojo")

for _, piece in PIECES do
	local name, pivot, collides, folderName = piece[1], piece[3], piece[4], piece[5]
	local parent = if folderName then child(theme, folderName) else theme
	local mesh = meshes[name]
	mesh.Name = name
	mesh.TextureID = PALETTE
	mesh.Color = Color3.new(1, 1, 1)
	mesh.Material = Enum.Material.SmoothPlastic
	mesh.Anchored = true
	mesh.CanCollide = collides
	mesh.CanQuery = collides
	mesh.CanTouch = false
	mesh.CollisionFidelity = Enum.CollisionFidelity.Box
	mesh.CFrame = CFrame.identity
	-- Meia volta: o importador traz a frente das peças para −Z, e o gerador espera +Z.
	mesh.PivotOffset = CFrame.new(0, pivot * mesh.Size.Y / 2, 0) * CFrame.Angles(0, math.pi, 0)
	local old = parent:FindFirstChild(name)
	if old then
		old.Parent = nil
	end
	mesh.Parent = parent
	if name == "WallLow" then
		addBarrier(mesh)
	end
end

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print(`{#PIECES} templates do dojo em {theme:GetFullName()}`)
