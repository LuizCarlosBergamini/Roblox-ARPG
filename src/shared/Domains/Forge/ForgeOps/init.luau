--!strict
-- Registro explícito das operações da forja (CLAUDE.md §3). Op nova (glyph, rune, selar affix)
-- = um módulo em ForgeOps/ e uma linha aqui.
local ForgeTypes = require(script.Parent.ForgeTypes)
local AddAffix = require(script.AddAffix)
local Salvage = require(script.Salvage)
local UpgradeAffix = require(script.UpgradeAffix)

local ForgeOps: { [ForgeTypes.ForgeOpId]: ForgeTypes.ForgeOp } = {
	[AddAffix.id] = AddAffix,
	[UpgradeAffix.id] = UpgradeAffix,
	[Salvage.id] = Salvage,
}

return table.freeze(ForgeOps)
