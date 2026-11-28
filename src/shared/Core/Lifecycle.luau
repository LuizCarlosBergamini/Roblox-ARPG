--!strict
-- Ciclo de vida próprio (CLAUDE.md §7): carrega os módulos na ordem dada,
-- chama `init` em todos e depois `start` em todos. Erros nunca são engolidos:
-- são relançados com o nome do módulo para aparecerem claramente no Output.
local NetModule = require(script.Parent.Net.Net)

export type Context = {
	net: NetModule.Net,
	get: (name: string) -> any,
}

export type Deps = {
	net: NetModule.Net,
}

export type Module = {
	name: string,
	init: ((self: any, ctx: Context) -> ())?, -- criar estado, registrar remotes; NÃO chamar outros módulos
	start: ((self: any) -> ())?, -- começar a rodar; pode usar outros módulos
}

local Lifecycle = {}

local function phaseError(moduleName: string, phase: string, err: any): never
	error(`[Lifecycle] {moduleName}.{phase} falhou: {tostring(err)}`, 0)
end

-- Versão com tabelas já carregadas (testável sem ModuleScripts).
function Lifecycle.runModules(modules: { any }, deps: Deps)
	local byName: { [string]: any } = {}

	for index, mod in modules do
		assert(type(mod) == "table", `[Lifecycle] módulo na posição {index} não é uma tabela`)
		assert(type(mod.name) == "string", `[Lifecycle] módulo na posição {index} precisa de um campo "name"`)
		assert(byName[mod.name] == nil, `[Lifecycle] módulo duplicado: {mod.name}`)
		byName[mod.name] = mod
	end

	local ctx: Context = {
		net = deps.net,
		get = function(name: string): any
			local mod = byName[name]
			assert(mod, `[Lifecycle] módulo não encontrado: {name}`)
			return mod
		end,
	}

	for _, mod in modules do
		if mod.init then
			local ok, err = pcall(mod.init, mod, ctx)
			if not ok then
				phaseError(mod.name, "init", err)
			end
		end
	end

	for _, mod in modules do
		if mod.start then
			task.spawn(function()
				local ok, err = pcall(mod.start, mod)
				if not ok then
					phaseError(mod.name, "start", err)
				end
			end)
		end
	end
end

function Lifecycle.run(moduleScripts: { ModuleScript }, deps: Deps)
	local modules = {}
	for _, moduleScript in moduleScripts do
		local ok, mod = pcall(require, moduleScript)
		if not ok then
			error(`[Lifecycle] falha ao carregar {moduleScript:GetFullName()}: {tostring(mod)}`, 0)
		end
		assert(
			type(mod) == "table" and type((mod :: any).name) == "string",
			`[Lifecycle] {moduleScript:GetFullName()} precisa retornar uma tabela com campo "name"`
		)
		table.insert(modules, mod)
	end
	Lifecycle.runModules(modules, deps)
end

return Lifecycle
