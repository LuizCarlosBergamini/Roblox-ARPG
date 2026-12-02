--!strict
-- Geometria pura dos ataques de monstro: quem a forma acerta, direções do anel (Nova), o avanço
-- do bote/investida e o aviso que o cliente desenha. O MonsterService aplica (dano, projéteis,
-- posição); o cliente desenha o aviso com os MESMOS números.
local HitShapes = require(script.Parent.Parent.Combat.HitShapes)
local Monsters = require(script.Parent.Data.Monsters)

-- O que `hits` precisa de um ataque: a forma e o raio (o cliente só tem isso no aviso).
export type HitShape = { shape: Monsters.AttackShape, radius: number }

-- Avanço em linha: de `from` a `to` em `duration` segundos.
export type Dash = { from: Vector3, to: Vector3, start: number, duration: number }

-- O que o cliente precisa para desenhar o aviso (Remotes.MonsterTelegraphPayload sem o id).
export type Telegraph = {
	shape: Monsters.AttackShape,
	position: Vector3, -- Circle: centro; Line/Projectile/Nova: origem
	direction: Vector3?, -- Line/Projectile/Nova: para onde (unitário, no plano)
	radius: number, -- Circle: raio; demais: meia-largura da faixa
	length: number?, -- Line/Projectile/Nova: comprimento da faixa
	count: number?, -- Nova: quantas faixas (em anel, a primeira em `direction`)
	duration: number,
}

local MonsterAttacks = {}

-- Ponto (com raio) dentro da área de um golpe corpo a corpo travado (Circle/Line).
-- Projectile/Nova acertam pelo ProjectileSim, não aqui. `margin` (opcional) alarga a área: serve
-- ao filtro grosso de quem pode ser atingido (a posição do jogador no servidor está atrasada).
function MonsterAttacks.hits(
	attack: HitShape,
	center: Vector3,
	origin: Vector3,
	reachEnd: Vector3,
	point: Vector3,
	pointRadius: number,
	margin: number?
): boolean
	local radius = attack.radius + (margin or 0)
	if attack.shape == "Circle" then
		return HitShapes.inSphere(center, radius, point, pointRadius)
	elseif attack.shape == "Line" then
		return HitShapes.inSegment(origin, reachEnd, radius, point, pointRadius)
	end
	return false
end

-- `count` direções no plano em anel, igualmente espaçadas, a primeira igual a `direction`.
function MonsterAttacks.novaDirections(direction: Vector3, count: number): { Vector3 }
	local flat = HitShapes.flat(direction)
	local first = if flat.Magnitude > 1e-6 then flat.Unit else Vector3.new(0, 0, -1)
	local directions: { Vector3 } = {}
	local total = math.max(1, math.floor(count))
	for index = 0, total - 1 do
		local angle = 2 * math.pi * index / total
		local c, s = math.cos(angle), math.sin(angle)
		table.insert(directions, Vector3.new(first.X * c - first.Z * s, 0, first.X * s + first.Z * c))
	end
	return directions
end

-- Avanço de `distance` studs a `speed` studs/s. Sem velocidade (ou distância ≤ 0), instantâneo.
function MonsterAttacks.newDash(from: Vector3, direction: Vector3, distance: number, speed: number?, now: number): Dash
	local length = math.max(0, distance)
	local duration = if speed and speed > 0 then length / speed else 0
	return { from = from, to = from + HitShapes.flat(direction).Unit * length, start = now, duration = duration }
end

-- Posição no avanço em `now` (presa ao começo antes e ao fim depois); terminou?
function MonsterAttacks.dashPosition(dash: Dash, now: number): (Vector3, boolean)
	if dash.duration <= 0 then
		return dash.to, true
	end
	local alpha = math.clamp((now - dash.start) / dash.duration, 0, 1)
	return dash.from:Lerp(dash.to, alpha), alpha >= 1
end

-- Aviso do golpe que começa (MonsterAI BeginWindup).
function MonsterAttacks.telegraph(
	attack: Monsters.MonsterAttack,
	point: Vector3,
	origin: Vector3,
	direction: Vector3,
	duration: number
): Telegraph
	if attack.shape == "Circle" then
		return { shape = "Circle", position = point, radius = attack.radius, duration = duration }
	end
	return {
		shape = attack.shape,
		position = origin,
		direction = HitShapes.flat(direction).Unit,
		radius = attack.radius,
		length = attack.length,
		count = if attack.shape == "Nova" then attack.count else nil,
		duration = duration,
	}
end

return MonsterAttacks
