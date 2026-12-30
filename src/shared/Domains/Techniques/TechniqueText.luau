--!strict
-- Texto dos tooltips de técnicas e suportes (lógica pura, sem UI). Os números vêm de
-- TechniquePreview (as mesmas contas do servidor); aqui só viram frases em pt-BR, pelas tabelas
-- de strings (CLAUDE.md §3). Servidor e cliente leem o mesmo texto.
local Types = require(script.Parent.Parent.Parent.Core.Types)
local Strings = require(script.Parent.Parent.Parent.Core.Strings.Strings)
local AilmentRules = require(script.Parent.Parent.Combat.AilmentRules)
local Ailments = require(script.Parent.Parent.Combat.Data.Ailments)
local ItemText = require(script.Parent.Parent.Items.ItemText)
local TechniquePreview = require(script.Parent.TechniquePreview)
local TechniqueTypes = require(script.Parent.TechniqueTypes)

export type Description = {
	name: string,
	info: string, -- "Projétil · Golpe · Físico"
	lines: { string },
}

local TechniqueText = {}

local format = ItemText.formatNumber

-- Dano e custo: inteiros (o jogador compara 75 → 124, não 74.62 → 124.3).
local function whole(value: number): string
	return tostring(math.floor(value + 0.5))
end

local function percent(fraction: number): string
	return format(fraction * 100)
end

function TechniqueText.tagName(tag: string): string
	return Strings.get(`tag.{tag}`)
end

function TechniqueText.damageTypeName(damageType: string): string
	return Strings.get(`damageType.{damageType}`)
end

-- "Projétil · Golpe · Físico"
function TechniqueText.info(tags: { Types.Tag }, damageType: Types.DamageType): string
	local parts: { string } = {}
	for _, tag in tags do
		table.insert(parts, TechniqueText.tagName(tag))
	end
	table.insert(parts, TechniqueText.damageTypeName(damageType))
	return table.concat(parts, " · ")
end

-- Linha do efeito elemental que um golpe deste tipo de dano causa (nil = Físico/Sombra: nenhum).
function TechniqueText.ailmentLine(damageType: string): string?
	local kind = AilmentRules.kindFor(damageType)
	if not kind then
		return nil
	end
	local def = Ailments.defs[kind]
	return Strings.format(`tooltip.ailment.{kind}`, {
		percent = percent(def.magnitude),
		seconds = format(def.duration),
	})
end

-- Nome do efeito que o tipo de dano causa (nil = nenhum).
function TechniqueText.ailmentName(damageType: string): string?
	local kind = AilmentRules.kindFor(damageType)
	return if kind then Strings.get(Ailments.defs[kind].displayNameKey) else nil
end

-- Linha de um modificador de suporte. Stat desconhecido vira "Stat: valor" (nunca quebra a UI).
function TechniqueText.modifierLine(modifier: Types.Modifier): string
	local stat, kind, value = modifier.stat, modifier.kind, modifier.value
	if stat == "Damage" and kind == "More" then
		return Strings.format(if value >= 0 then "tooltip.mod.moreDamage" else "tooltip.mod.lessDamage", {
			value = percent(math.abs(value)),
		})
	elseif stat == "ProjectileCount" and kind == "Flat" then
		return Strings.format("tooltip.mod.projectiles", { value = format(value) })
	elseif stat == "Pierce" and kind == "Flat" then
		return Strings.format("tooltip.mod.pierce", { value = format(value) })
	elseif stat == "Spiral" and kind == "Flat" then
		return Strings.get("tooltip.mod.spiral")
	elseif stat == "AreaOfEffect" and kind == "Increased" then
		return Strings.format("tooltip.mod.area", { value = percent(value) })
	elseif stat == "RepeatCount" and kind == "Flat" then
		return Strings.format("tooltip.mod.repeat", { value = format(value) })
	end
	local converted = string.match(stat, "^ConvertTo(%a+)$")
	if converted and kind == "Flat" then
		local type = TechniqueText.damageTypeName(converted)
		if value >= 1 then
			return Strings.format("tooltip.mod.convertAll", { type = type })
		end
		return Strings.format("tooltip.mod.convertPart", { value = percent(value), type = type })
	end
	return Strings.format("tooltip.mod.generic", { stat = stat, value = format(value) })
end

-- Tags da técnica numa linha. As que o suporte focado exige ficam em negrito (RichText), para o
-- jogador ver por que ele afeta (ou não) aquela técnica. Sem suporte, todas normais.
function TechniqueText.tagsLine(tags: { Types.Tag }, support: TechniqueTypes.SupportDef?): string
	local parts: { string } = {}
	for _, tag in tags do
		local name = TechniqueText.tagName(tag)
		if support and table.find(support.requiredTags, tag) then
			name = `<b>{name}</b>`
		end
		table.insert(parts, name)
	end
	return table.concat(parts, " · ")
end

local function changed(before: number, after: number): boolean
	return math.abs(before - after) > 1e-6
end

-- O feixe muda de largura enquanto dispara?
local function widens(preview: TechniquePreview.Preview): boolean
	return changed(preview.width or 0, preview.widthEnd or preview.width or 0)
end

-- "3", ou "3–6" no feixe que se alarga.
local function widthText(preview: TechniquePreview.Preview): string
	local width = format(preview.width or 0)
	return if widens(preview) then `{width}–{format(preview.widthEnd or 0)}` else width
end

-- Tooltip da técnica com os suportes encaixados: dano, forma do efeito, custo e recarga.
function TechniqueText.technique(def: TechniqueTypes.TechniqueDef, preview: TechniquePreview.Preview): Description
	local lines: { string } = {}
	local typeName = TechniqueText.damageTypeName(preview.damageType)

	if preview.hitCount > 0 or preview.charge then
		local charge = preview.charge
		if charge then
			table.insert(
				lines,
				Strings.format("tooltip.damageCharge", {
					min = whole(charge.minDamage),
					max = whole(charge.maxDamage),
					type = typeName,
				})
			)
		else
			table.insert(lines, Strings.format("tooltip.damage", { value = whole(preview.hitDamage), type = typeName }))
		end
		if preview.hitCount > 1 then
			table.insert(
				lines,
				Strings.format("tooltip.hits", {
					count = tostring(preview.hitCount),
					total = whole(TechniquePreview.headlineDamage(preview)),
				})
			)
		end
		-- Crítico multiplica o golpe todo: na carga total vale a razão entre os dois danos.
		local critDamage = preview.critDamage
		if charge and preview.hitDamage > 0 then
			critDamage *= charge.maxDamage / preview.hitDamage
		end
		table.insert(
			lines,
			Strings.format("tooltip.crit", { chance = percent(preview.critChance), damage = whole(critDamage) })
		)
	end

	-- Golpe elemental também causa o efeito do elemento (Queimadura, Resfriamento, Choque).
	if preview.hitCount > 0 or preview.charge then
		local ailment = TechniqueText.ailmentLine(preview.damageType)
		if ailment then
			table.insert(lines, ailment)
		end
	end

	local kind = preview.kind
	if kind == "Projectile" then
		table.insert(
			lines,
			Strings.format("tooltip.projectiles", {
				count = tostring(preview.projectileCount or 1),
				pierce = tostring(preview.pierce or 0),
			})
		)
		if preview.spiral then
			table.insert(
				lines,
				Strings.format("tooltip.projectilesSpiral", {
					radius = format(preview.orbitRadius or 0),
					duration = format(preview.orbitDuration or 0),
				})
			)
		end
	elseif kind == "Beam" then
		local count = tostring(preview.beamCount or 1)
		if widens(preview) then
			table.insert(lines, Strings.format("tooltip.beamsWidening", { count = count }))
			table.insert(
				lines,
				Strings.format("tooltip.beamWidth", {
					start = format(preview.width or 0),
					finish = format(preview.widthEnd or 0),
				})
			)
		else
			table.insert(lines, Strings.format("tooltip.beams", { count = count, width = widthText(preview) }))
		end
		local repeats = preview.beamRepeats or 0
		if repeats > 0 then
			table.insert(lines, Strings.format("tooltip.beamRepeats", { count = tostring(repeats + 1) }))
		end
		local sweep = preview.sweepDegrees or 0
		if sweep > 0 then
			table.insert(lines, Strings.format("tooltip.beamSweep", { degrees = whole(sweep) }))
		end
	elseif kind == "MeleeArea" then
		table.insert(lines, Strings.format("tooltip.area", { radius = format(preview.radius or 0) }))
	elseif kind == "FlickerStrike" then
		local splash = preview.splash
		if splash then
			table.insert(
				lines,
				Strings.format("tooltip.splash", { damage = whole(splash.damage), radius = format(splash.radius) })
			)
		end
	elseif kind == "Summon" then
		local echo = preview.echo
		if echo then
			table.insert(
				lines,
				Strings.format("tooltip.echo", {
					count = tostring(echo.count),
					duration = format(echo.duration),
					percent = percent(echo.cloneDamage),
				})
			)
			if #echo.sharedSupports > 0 then
				table.insert(lines, Strings.get("tooltip.echoSupports"))
			end
		end
	end

	local charge = preview.charge
	if charge then
		table.insert(
			lines,
			Strings.format("tooltip.charge", { min = format(charge.minTime), full = format(charge.fullTime) })
		)
	end
	table.insert(
		lines,
		Strings.format("tooltip.cost", { cost = whole(preview.energyCost), cooldown = format(preview.cooldown) })
	)
	if preview.range > 0 then
		table.insert(lines, Strings.format("tooltip.range", { range = format(preview.range) }))
	end

	return {
		name = Strings.get(def.displayNameKey),
		info = TechniqueText.info(def.tags, preview.damageType),
		lines = lines,
	}
end

-- Linhas fixas do suporte: o que cada modificador faz e o custo de Energia.
function TechniqueText.support(support: TechniqueTypes.SupportDef): Description
	local lines: { string } = {}
	for _, modifier in support.modifiers do
		table.insert(lines, TechniqueText.modifierLine(modifier))
	end
	if math.abs(support.costMultiplier - 1) > 1e-9 then
		table.insert(lines, Strings.format("tooltip.supportCost", { value = format(support.costMultiplier) }))
	end
	local tags: { string } = {}
	for _, tag in support.requiredTags do
		table.insert(tags, TechniqueText.tagName(tag))
	end
	return {
		name = Strings.get(support.displayNameKey),
		info = table.concat(tags, " · "),
		lines = lines,
	}
end

-- Uma linha "antes → depois" de um suporte numa técnica: o dano total, e só o que mudou entre
-- custo, recarga, área e tipo. Ex.: "Onda Celeste: 75 → 124 (3 × 41, se todos acertarem)".
function TechniqueText.supportEffect(techniqueName: string, effect: TechniquePreview.SupportEffect): string
	local before, after = effect.before, effect.after
	local head = techniqueName
	local parts: { string } = {}

	local damageBefore = TechniquePreview.headlineDamage(before)
	local damageAfter = TechniquePreview.headlineDamage(after)
	-- Só entra o dano se mudou; senão "30 → 30" polui as linhas de custo, área e tipo.
	if changed(damageBefore, damageAfter) then
		head = Strings.format("tooltip.effect.damage", {
			name = techniqueName,
			before = whole(damageBefore),
			after = whole(damageAfter),
		})
		if after.hitCount > 1 then
			local perHit = if after.charge then after.charge.maxDamage else after.hitDamage
			table.insert(
				parts,
				Strings.format("tooltip.effect.hits", { count = tostring(after.hitCount), hit = format(perHit) })
			)
		end
	end
	if before.damageType ~= after.damageType then
		table.insert(
			parts,
			Strings.format("tooltip.effect.type", { type = TechniqueText.damageTypeName(after.damageType) })
		)
		local ailment = TechniqueText.ailmentName(after.damageType)
		if ailment and (damageBefore > 0 or damageAfter > 0) then
			table.insert(parts, Strings.format("tooltip.effect.ailment", { name = ailment }))
		end
	end
	local beforeEcho, afterEcho = before.echo, after.echo
	if beforeEcho and afterEcho and beforeEcho.count ~= afterEcho.count then
		table.insert(
			parts,
			Strings.format(
				"tooltip.effect.echo",
				{ before = tostring(beforeEcho.count), after = tostring(afterEcho.count) }
			)
		)
	end
	if changed(before.energyCost, after.energyCost) then
		table.insert(
			parts,
			Strings.format(
				"tooltip.effect.cost",
				{ before = whole(before.energyCost), after = whole(after.energyCost) }
			)
		)
	end
	if changed(before.cooldown, after.cooldown) then
		table.insert(
			parts,
			Strings.format(
				"tooltip.effect.cooldown",
				{ before = format(before.cooldown), after = format(after.cooldown) }
			)
		)
	end
	if before.radius and after.radius and changed(before.radius, after.radius) then
		table.insert(
			parts,
			Strings.format("tooltip.effect.radius", { before = format(before.radius), after = format(after.radius) })
		)
	end
	if before.width and after.width and changed(before.width, after.width) then
		table.insert(
			parts,
			Strings.format("tooltip.effect.width", { before = widthText(before), after = widthText(after) })
		)
	end

	if #parts == 0 and head == techniqueName then
		return `{techniqueName}: {Strings.get("tooltip.effect.none")}`
	end
	if #parts == 0 then
		return head
	end
	local joined = table.concat(parts, " · ")
	-- Sem linha de dano (Eco Fantasma), as mudanças vêm depois de "Nome: ".
	if head == techniqueName then
		return `{head}: {joined}`
	end
	return `{head} ({joined})`
end

return TechniqueText
