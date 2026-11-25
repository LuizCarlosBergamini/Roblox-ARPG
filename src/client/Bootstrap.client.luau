--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)

Lifecycle.run({
	-- controladores entram aqui, em ordem
})

print("[Client] pronto")
