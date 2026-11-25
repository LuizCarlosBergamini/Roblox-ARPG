--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)

local Domains = script.Parent.Domains

Lifecycle.run({
	Domains.Hello.HelloService,
})

print("[Server] pronto")
