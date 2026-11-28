--!strict
-- O ÚNICO sistema de modificadores (CLAUDE.md §9.6). Suportes, passivas, itens, nós
-- e áreas produzem Modifiers que entram aqui; nada calcula stats por fora.
--   valor = (base + Σ flat) × max(0, 1 + Σ increased) × Π(1 + more)
local Types = require(script.Parent.Parent.Parent.Core.Types)
local TagMatcher = require(script.Parent.TagMatcher)

export type Totals = {
	flat: number,
	increased: number,
	more: number, -- produto já multiplicado de (1 + more)
}

local ModifierStack = {}
ModifierStack.__index = ModifierStack

export type ModifierStack = typeof(setmetatable({} :: { modifiers: { Types.Modifier } }, ModifierStack))

function ModifierStack.new(modifiers: { Types.Modifier }?): ModifierStack
	local self = setmetatable({ modifiers = {} :: { Types.Modifier } }, ModifierStack)
	if modifiers then
		self:addAll(modifiers)
	end
	return self
end

function ModifierStack.add(self: ModifierStack, modifier: Types.Modifier)
	table.insert(self.modifiers, modifier)
end

function ModifierStack.addAll(self: ModifierStack, modifiers: { Types.Modifier })
	for _, modifier in modifiers do
		self:add(modifier)
	end
end

-- Remove tudo que veio de uma fonte (ex.: ao desequipar "item:<uid>").
function ModifierStack.removeBySource(self: ModifierStack, source: string)
	for index = #self.modifiers, 1, -1 do
		if self.modifiers[index].source == source then
			table.remove(self.modifiers, index)
		end
	end
end

-- Soma os modificadores dos `stats` pedidos cujas conditionTags estão todas em `contextTags`.
function ModifierStack.sum(self: ModifierStack, stats: { Types.Stat }, contextTags: { Types.Tag }): Totals
	local totals: Totals = { flat = 0, increased = 0, more = 1 }
	for _, modifier in self.modifiers do
		if table.find(stats, modifier.stat) and TagMatcher.hasAll(contextTags, modifier.conditionTags) then
			if modifier.kind == "Flat" then
				totals.flat += modifier.value
			elseif modifier.kind == "Increased" then
				totals.increased += modifier.value
			elseif modifier.kind == "More" then
				-- "Less" de 100% ou mais zera, nunca inverte o sinal.
				totals.more *= math.max(0, 1 + modifier.value)
			end
		end
	end
	return totals
end

-- Aplica totais a um valor base. Fonte única da parte (base+flat)×inc×more.
function ModifierStack.apply(base: number, totals: Totals): number
	return (base + totals.flat) * math.max(0, 1 + totals.increased) * totals.more
end

function ModifierStack.evaluate(
	self: ModifierStack,
	stats: { Types.Stat },
	contextTags: { Types.Tag },
	base: number
): number
	return ModifierStack.apply(base, self:sum(stats, contextTags))
end

return ModifierStack
