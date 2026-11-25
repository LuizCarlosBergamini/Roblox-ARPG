--!strict
export type Context = {
	get: (name: string) -> any,
}

local Lifecycle = {}

function Lifecycle.run(moduleScripts: { ModuleScript })
	local modules = {}
	local byName: { [string]: any } = {}

	for _, moduleScript in moduleScripts do
		local mod = require(moduleScript) :: any
		assert(type(mod.name) == "string", `{moduleScript:GetFullName()} precisa de um campo "name"`)
		assert(byName[mod.name] == nil, `Módulo duplicado: {mod.name}`)
		byName[mod.name] = mod
		table.insert(modules, mod)
	end

	local ctx: Context = {
		get = function(name: string)
			local mod = byName[name]
			assert(mod, `Módulo não encontrado: {name}`)
			return mod
		end,
	}

	for _, mod in modules do
		if mod.init then
			mod:init(ctx)
		end
	end

	for _, mod in modules do
		if mod.start then
			task.spawn(function()
				mod:start()
			end)
		end
	end
end

return Lifecycle
