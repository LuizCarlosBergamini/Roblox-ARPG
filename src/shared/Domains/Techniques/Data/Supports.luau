--!strict
-- Definições dos suportes (dados). Valores provisórios para o MVP; balancear aqui.
-- Todo efeito de suporte é um Modifier (§9.6): comportamentos novos são stats que as
-- estratégias de efeito leem pelo ModifierStack ("Spiral", "RepeatCount", "ConvertTo<Tipo>"...).
-- Compatibilidade: `requiredTags` — basta UMA tag em comum (TagMatcher.hasAny); vazio = qualquer.
local TechniqueTypes = require(script.Parent.Parent.TechniqueTypes)

local Supports: { [string]: TechniqueTypes.SupportDef } = {
	-- Espiral: projéteis voam em hélice e perfuram; feixes giram ao redor do lançador.
	Spiral = {
		id = "Spiral",
		unlock = { level = 4, cost = 1 },
		displayNameKey = "support.Spiral.name",
		descriptionKey = "support.Spiral.desc",
		requiredTags = { "Projectile", "Beam" },
		modifiers = {
			{ stat = "Spiral", kind = "Flat", value = 1, source = "support:Spiral" },
			{ stat = "Pierce", kind = "Flat", value = 2, source = "support:Spiral" },
			{ stat = "Damage", kind = "More", value = -0.15, source = "support:Spiral" },
		},
		costMultiplier = 1.2,
	},

	-- Selo do Fogo: converte todo o dano da técnica em Fogo.
	FireSeal = {
		id = "FireSeal",
		unlock = { level = 5, cost = 1 },
		displayNameKey = "support.FireSeal.name",
		descriptionKey = "support.FireSeal.desc",
		requiredTags = {},
		modifiers = {
			{ stat = "ConvertToFire", kind = "Flat", value = 1, source = "support:FireSeal" },
			{ stat = "Damage", kind = "More", value = 0.1, source = "support:FireSeal" },
		},
		costMultiplier = 1.1,
	},

	-- Sobrecarga: custa bem mais energia, causa muito mais dano.
	Overcharge = {
		id = "Overcharge",
		unlock = { level = 6, cost = 1 },
		displayNameKey = "support.Overcharge.name",
		descriptionKey = "support.Overcharge.desc",
		requiredTags = {},
		modifiers = {
			{ stat = "Damage", kind = "More", value = 0.6, source = "support:Overcharge" },
		},
		costMultiplier = 1.6,
	},

	-- Carga Dupla: técnicas canalizadas/carregadas disparam uma segunda vez.
	DoubleCharge = {
		id = "DoubleCharge",
		unlock = { level = 6, cost = 1 },
		displayNameKey = "support.DoubleCharge.name",
		descriptionKey = "support.DoubleCharge.desc",
		requiredTags = { "Channelled" },
		modifiers = {
			{ stat = "RepeatCount", kind = "Flat", value = 1, source = "support:DoubleCharge" },
			{ stat = "Damage", kind = "More", value = -0.1, source = "support:DoubleCharge" },
		},
		costMultiplier = 1.3,
	},

	-- Multiplicar: +2 projéteis (ou feixes em leque), cada um mais fraco.
	Multiply = {
		id = "Multiply",
		unlock = { level = 2, cost = 1 },
		displayNameKey = "support.Multiply.name",
		descriptionKey = "support.Multiply.desc",
		requiredTags = { "Projectile", "Beam" },
		modifiers = {
			{ stat = "ProjectileCount", kind = "Flat", value = 2, source = "support:Multiply" },
			{ stat = "Damage", kind = "More", value = -0.3, source = "support:Multiply" },
		},
		costMultiplier = 1.3,
	},

	-- Área Ampliada: áreas maiores e feixes mais largos.
	WidenedArea = {
		id = "WidenedArea",
		unlock = { level = 3, cost = 1 },
		displayNameKey = "support.WidenedArea.name",
		descriptionKey = "support.WidenedArea.desc",
		requiredTags = { "Area", "Beam" },
		modifiers = {
			{ stat = "AreaOfEffect", kind = "Increased", value = 0.5, source = "support:WidenedArea" },
		},
		costMultiplier = 1.2,
	},
}

for _, def in Supports do
	table.freeze(def.requiredTags)
	table.freeze(def.unlock)
	for _, modifier in def.modifiers do
		table.freeze(modifier)
	end
	table.freeze(def.modifiers)
	table.freeze(def)
end

return table.freeze(Supports)
