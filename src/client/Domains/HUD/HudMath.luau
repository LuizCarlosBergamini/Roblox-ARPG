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

-- Borda de baixo de um elemento, em pixels a partir da linha do `Position.Y.Scale` dele
-- (os elementos do rodapé da HUD têm Scale 1: negativo = acima do fim da tela).
function HudMath.bottomOffset(position: UDim2, size: UDim2, anchorY: number): number
	return position.Y.Offset + size.Y.Offset * (1 - anchorY)
end

-- Quanto descer as barras (vida, energia, XP) quando a barra de técnicas some: a mais baixa passa
-- a terminar onde a barra de técnicas terminava, e as outras mantêm a distância entre si.
-- Nunca sobe (barras já abaixo dela ficam onde estão).
function HudMath.dropWithoutBar(techniqueBarBottom: number, bottoms: { number }): number
	if #bottoms == 0 then
		return 0
	end
	return math.max(0, techniqueBarBottom - math.max(table.unpack(bottoms)))
end

-- Posição de um elemento da HUD: a do toque, a do PC, ou a do PC descida (sem barra de técnicas).
function HudMath.layoutPosition(pc: UDim2, touch: UDim2, isTouch: boolean, barVisible: boolean, drop: number): UDim2
	if isTouch then
		return touch
	end
	return if barVisible then pc else pc + UDim2.fromOffset(0, drop)
end

return HudMath
