-- Run ONCE in Studio's command bar (edit mode) in the HUB place.
-- Creates Workspace.Hub.PortalRun: the portal that takes whoever stands on its pad to a new dojo run.
-- Move the model where you want it afterwards. One ChangeHistoryService recording: Ctrl+Z removes it.
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")

local hub = workspace:FindFirstChild("Hub")
assert(hub, "Workspace.Hub not found: run this in the hub place")
assert(not hub:FindFirstChild("PortalRun"), "Workspace.Hub.PortalRun already exists")
local recording = ChangeHistoryService:TryBeginRecording("Run portal")

local model = Instance.new("Model")
model.Name = "PortalRun"

local function part(name, size, position, color, transparency)
	local result = Instance.new("Part")
	result.Name = name
	result.Size = size
	result.Position = position
	result.Color = Color3.fromHex(color)
	result.Material = Enum.Material.Neon
	result.Transparency = transparency
	result.Anchored = true
	result.CanCollide = false
	result.Parent = model
	return result
end

local gate = part("Gate", Vector3.new(6, 9, 1), Vector3.new(0, 4.5, 0), "#FF8A4C", 0.35)
part("Pad", Vector3.new(12, 0.2, 12), Vector3.new(0, 0.1, 7), "#FF8A4C", 0.7)
model.PrimaryPart = gate
gate.PivotOffset = CFrame.new(0, -gate.Size.Y / 2, 0)

local prompt = Instance.new("ProximityPrompt")
prompt.Name = "Prompt"
prompt.KeyboardKeyCode = Enum.KeyCode.E
prompt.MaxActivationDistance = 14
prompt.RequiresLineOfSight = false
prompt:SetAttribute("ActionKey", "interaction.run.action")
prompt:SetAttribute("ObjectKey", "interaction.run.object")
prompt.Parent = gate

model:SetAttribute("Interaction", "Run")
CollectionService:AddTag(model, "Interactable")
model.Parent = hub

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print("Workspace.Hub.PortalRun created. Move it into place, then save the place.")
