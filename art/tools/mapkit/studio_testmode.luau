-- Command bar (edit mode), in a place with FIXED areas (Act1): a switch to try the generated map there.
-- Run once  = on:  parks the fixed areas and the Baseplate in ServerStorage and sets MapTheme.
-- Run again = off: puts them back and removes the map Attributes.
-- Needs the greybox templates (studio_greybox.luau) in ServerStorage.Assets.Map.Dojo.
-- Do not save or publish the place while it is on.
local ServerStorage = game:GetService("ServerStorage")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local PARK = "TEMP_ParkedFixedMap"
local PARKED = { "Area1", "Area2", "Area3", "Baseplate" }

local parked = ServerStorage:FindFirstChild(PARK)
if parked then
	for _, child in parked:GetChildren() do
		child.Parent = workspace
	end
	parked:Destroy()
	for _, name in { "MapTheme", "MapSeed", "MapLevel" } do
		workspace:SetAttribute(name, nil)
	end
	print("Generated map OFF: fixed areas are back.")
else
	local folder = Instance.new("Folder")
	folder.Name = PARK
	for _, name in PARKED do
		local child = workspace:FindFirstChild(name)
		if child then
			child.Parent = folder
		end
	end
	folder.Parent = ServerStorage
	workspace:SetAttribute("MapTheme", "Dojo")
	workspace:SetAttribute("MapSeed", 0) -- 0 = a new map on every Play
	workspace:SetAttribute("MapLevel", 0)
	print("Generated map ON: press Play. Run this again to turn it off.")
end
ChangeHistoryService:SetWaypoint("Generated map test mode")
