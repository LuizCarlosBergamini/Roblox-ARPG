--!strict
-- Mensagem de expulsão ao fim da sessão do save.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SessionEndRules = require(ReplicatedStorage.Shared.Domains.Player.SessionEndRules)
local Strings = require(ReplicatedStorage.Shared.Core.Strings.Strings)

return function(t: any)
	local expect = t.expect

	-- Sem motivo nosso, a sessão foi tomada por outro servidor.
	t.test("no reason means the session was opened elsewhere", function()
		expect.equal(SessionEndRules.kickMessage(nil), Strings.get("kick.sessionElsewhere"))
	end)

	-- Regressão: save mais novo que o servidor lia "sessão aberta em outro servidor".
	t.test("a newer save gets its own message, not the elsewhere one", function()
		local message = SessionEndRules.kickMessage("NewerSave")
		expect.equal(message, Strings.get("kick.newerSave"))
		expect.truthy(message ~= SessionEndRules.kickMessage(nil))
	end)

	t.test("both messages exist in the string table", function()
		for _, key in { "kick.sessionElsewhere", "kick.newerSave" } do
			expect.truthy(Strings.get(key) ~= key)
		end
	end)
end
