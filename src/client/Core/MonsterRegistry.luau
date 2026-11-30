--!strict
-- Monstros que este cliente está desenhando, por id de combatente (o mesmo de DamageDealt).
-- O MonsterRenderer escreve; quem precisa achar um monstro (números de dano, flash, auto-mira,
-- VFX) só lê. Monstros não existem como Instances replicadas: o modelo é local, do pool.
export type Entry = {
	id: number,
	defId: string,
	model: Model?, -- nil se o template estiver faltando no Studio
	position: Vector3, -- posição desenhada agora (interpolada)
	hp: number, -- fração 0..1
	alive: boolean, -- false enquanto toca o sumiço da morte
}

local MonsterRegistry = {}

local entries: { [number]: Entry } = {}

function MonsterRegistry.set(entry: Entry)
	entries[entry.id] = entry
end

function MonsterRegistry.get(id: number): Entry?
	return entries[id]
end

function MonsterRegistry.remove(id: number)
	entries[id] = nil
end

function MonsterRegistry.all(): { [number]: Entry }
	return entries
end

-- Posições dos monstros vivos (auto-mira do toque).
function MonsterRegistry.alivePositions(): { Vector3 }
	local positions = {}
	for _, entry in entries do
		if entry.alive and entry.hp > 0 then
			table.insert(positions, entry.position)
		end
	end
	return positions
end

-- Modelos desenhados (para raycasts visuais ignorarem os monstros).
function MonsterRegistry.models(): { Instance }
	local models: { Instance } = {}
	for _, entry in entries do
		if entry.model then
			table.insert(models, entry.model)
		end
	end
	return models
end

return MonsterRegistry
