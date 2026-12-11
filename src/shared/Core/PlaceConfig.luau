--!strict
-- O que cada place (hub, atos) declara nos Attributes do Workspace (CLAUDE.md §17). O Workspace é
-- replicado, então servidor e cliente leem a mesma coisa; quem decide continua sendo o servidor.
-- Faltando, valem os padrões de um place de combate (um place antigo não fica vazio nem travado).
local Attributes = require(script.Parent.Attributes)

export type PlaceConfig = {
	hasMonsters: boolean,
	allowsTechniques: boolean,
}

local PlaceConfig = {
	SPEC = table.freeze({
		HasMonsters = { default = true }, -- monta as áreas de combate de Data/Areas?
		AllowsTechniques = { default = true }, -- false = zona segura: ninguém lança técnica
	} :: Attributes.Spec),
}

-- Pura: Attributes crus → configuração (valor faltando ou de tipo errado vale o padrão).
function PlaceConfig.fromAttributes(raw: { [string]: any }): PlaceConfig
	local values = Attributes.sanitize(raw, PlaceConfig.SPEC)
	return {
		hasMonsters = values.HasMonsters,
		allowsTechniques = values.AllowsTechniques,
	}
end

-- Configuração deste place agora (sem avisos: é lida a cada uso de técnica).
function PlaceConfig.current(): PlaceConfig
	return PlaceConfig.fromAttributes(workspace:GetAttributes())
end

-- Avisa no Output o que falta ou está errado (o servidor chama uma vez, ao iniciar).
function PlaceConfig.report()
	Attributes.read(workspace, PlaceConfig.SPEC)
end

-- Chama `callback` quando a zona segura liga ou desliga (ajuste ao vivo no Play).
function PlaceConfig.onAllowsTechniquesChanged(callback: () -> ()): RBXScriptConnection
	return workspace:GetAttributeChangedSignal("AllowsTechniques"):Connect(callback)
end

return PlaceConfig
