--!strict
-- Mensagem de expulsão quando a sessão do save termina. O ProfileStore dispara `OnSessionEnd`
-- também quando NÓS encerramos a sessão (save mais novo que o servidor), então quem encerra por
-- um motivo próprio o registra antes e a mensagem sai dele; sem motivo, a sessão foi tomada por
-- outro servidor.
local Strings = require(script.Parent.Parent.Parent.Core.Strings.Strings)

export type Reason = "NewerSave"

local SessionEndRules = {}

function SessionEndRules.kickMessage(reason: Reason?): string
	if reason == "NewerSave" then
		return Strings.get("kick.newerSave")
	end
	return Strings.get("kick.sessionElsewhere")
end

return SessionEndRules
