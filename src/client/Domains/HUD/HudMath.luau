--!strict
-- Contas puras da HUD (testáveis; o HUDController só aplica o resultado).

export type CooldownFill = "Vertical" | "Shrink"

local HudMath = {
	-- Valores do Attribute "FillMode" do véu de recarga (Cooldown) feito no Studio:
	--   • Vertical: a altura encolhe de cima para baixo (slot quadrado do PC);
	--   • Shrink: encolhe por igual a partir do centro (botão redondo do toque).
	COOLDOWN_FILLS = table.freeze({ "Vertical", "Shrink" }) :: { string },
}

-- Tamanho do véu de recarga para a `fraction` que falta (0..1). `full` é o tamanho do véu
-- no Studio (cheio); offsets escalam junto, para véus que compensam o UIPadding do botão.
function HudMath.cooldownSize(full: UDim2, fraction: number, fill: CooldownFill): UDim2
	local f = math.clamp(fraction, 0, 1)
	local y = UDim.new(full.Y.Scale * f, full.Y.Offset * f)
	if fill == "Shrink" then
		return UDim2.new(UDim.new(full.X.Scale * f, full.X.Offset * f), y)
	end
	return UDim2.new(full.X, y)
end

return HudMath
