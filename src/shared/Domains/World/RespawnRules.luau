--!strict
-- Regras puras de morte e renascimento (tela "Você morreu", estilo PoE):
--   • "Checkpoint" sempre: renasce no último checkpoint ativado (ou na entrada da área);
--   • "ArenaEntrance" só para quem morreu participando da luta do chefe: renasce do lado de fora
--     do portão. Vale mesmo se a luta acabou (sozinho, o chefe reinicia ao morrer: é o atalho
--     para tentar de novo).
-- O servidor oferece as opções e só aceita uma das oferecidas (o cliente só escolhe).
local RespawnRules = {}

export type RespawnOption = "Checkpoint" | "ArenaEntrance"

RespawnRules.OPTIONS = table.freeze({ "Checkpoint", "ArenaEntrance" } :: { RespawnOption })

-- Espera entre tentativas de carregar o personagem: dobra a cada falha, até o teto.
RespawnRules.RETRY_BASE = 1
RespawnRules.RETRY_MAX = 8

export type Checkpoint = {
	id: string,
	position: Vector3,
}

-- O checkpoint ativo do jogador: um só em todas as áreas.
export type ActiveCheckpoint = { areaId: string, checkpointId: string }

-- Opções da tela de morte, na ordem dos botões.
function RespawnRules.options(diedInBossFight: boolean): { RespawnOption }
	local options: { RespawnOption } = { "Checkpoint" }
	if diedInBossFight then
		table.insert(options, "ArenaEntrance")
	end
	return options
end

-- A escolha do cliente, se for uma das opções oferecidas (já com o tipo certo); senão nil.
-- offered nil/vazio = não morreu (ou já escolheu): nada é aceito.
function RespawnRules.accept(offered: { RespawnOption }?, choice: string): RespawnOption?
	if not offered then
		return nil
	end
	for index, option in offered do
		if option == choice then
			-- offered[index], não `option`: a comparação refina `option` para string.
			return offered[index]
		end
	end
	return nil
end

-- Segundos até tentar carregar o personagem de novo depois da falha número `failures` (1, 2...).
-- Não desiste: a tela de morte já fechou, e sem personagem o jogador ficaria preso.
function RespawnRules.retryDelay(failures: number): number
	local doublings = math.max(0, failures - 1)
	return math.min(RespawnRules.RETRY_MAX, RespawnRules.RETRY_BASE * 2 ^ doublings)
end

-- Checkpoint ativo depois de um aviso do servidor. Ativar um apaga o anterior, mesmo de outra área;
-- `checkpointId` vazio = a área reiniciou: só apaga se o ativo era dela.
function RespawnRules.nextActive(current: ActiveCheckpoint?, update: ActiveCheckpoint): ActiveCheckpoint?
	if update.checkpointId ~= "" then
		return update
	end
	return if current and current.areaId ~= update.areaId then current else nil
end

-- Mostrar o nome da área? Quando o checkpoint ativado é de uma área diferente da do anterior (ou
-- é o primeiro). Aviso de reinício (`checkpointId` vazio) e outro checkpoint da mesma área não.
function RespawnRules.announcesArea(current: ActiveCheckpoint?, update: ActiveCheckpoint): boolean
	if update.checkpointId == "" then
		return false
	end
	return current == nil or current.areaId ~= update.areaId
end

-- Checkpoint ativado por estar a até `radius` dele (plano XZ, borda incluída). Com vários no
-- alcance, o mais perto (empate: menor id, para ser determinístico). nil = nenhum perto.
function RespawnRules.checkpointAt(position: Vector3, checkpoints: { Checkpoint }, radius: number): string?
	local bestId: string? = nil
	local bestDistance = math.huge
	for _, checkpoint in checkpoints do
		local offset = checkpoint.position - position
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
		if distance <= radius then
			if distance < bestDistance or (distance == bestDistance and bestId ~= nil and checkpoint.id < bestId) then
				bestId, bestDistance = checkpoint.id, distance
			end
		end
	end
	return bestId
end

return RespawnRules
