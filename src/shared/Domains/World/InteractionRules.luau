--!strict
-- Interação com objetos do mapa (NPC da forja, portais) por ProximityPrompt. Regras puras:
--   • quais interações existem (Attribute `Interaction` do objeto com a tag `Interactable`);
--   • o prompt visível vence a técnica que usa a mesma tecla (E = interagir e slot 2).

export type Interaction = "Forge" | "Travel" | "Run" | "Chest"

-- Teclas de um prompt visível (teclado e gamepad). No toque o prompt é o próprio botão.
export type PromptKeys = { keyboard: Enum.KeyCode, gamepad: Enum.KeyCode }

export type KeyPhase = "Begin" | "End"
-- Press/Release = a tecla é da técnica; Pass = deixa para o prompt (ou não há o que soltar).
export type KeyOutcome = "Press" | "Release" | "Pass"

local InteractionRules = {
	TAG = "Interactable",
	INTERACTIONS = table.freeze({ "Forge", "Travel", "Run", "Chest" }) :: { string },
}

-- Interação declarada no objeto, ou nil se desconhecida (faltando, tipo errado, nome errado).
function InteractionRules.parse(value: any): Interaction?
	if type(value) == "string" and table.find(InteractionRules.INTERACTIONS, value) then
		return value :: Interaction
	end
	return nil
end

function InteractionRules.keyClaimedByPrompt(shown: { PromptKeys }, keyCode: Enum.KeyCode): boolean
	if keyCode == Enum.KeyCode.None then
		return false
	end
	for _, keys in shown do
		if keys.keyboard == keyCode or keys.gamepad == keyCode then
			return true
		end
	end
	return false
end

-- De quem é este aperto/soltura de uma tecla de técnica. `held` guarda as teclas cujo aperto foi
-- para a técnica (é alterada aqui): soltar vai para quem recebeu o aperto, mesmo que um prompt
-- tenha aparecido ou sumido no meio (senão uma técnica carregada ficaria presa carregando).
function InteractionRules.routeKey(
	held: { [Enum.KeyCode]: boolean },
	keyCode: Enum.KeyCode,
	phase: KeyPhase,
	claimed: boolean
): KeyOutcome
	if phase == "End" then
		if held[keyCode] then
			held[keyCode] = nil
			return "Release"
		end
		return "Pass"
	end
	if claimed then
		return "Pass"
	end
	held[keyCode] = true
	return "Press"
end

return InteractionRules
