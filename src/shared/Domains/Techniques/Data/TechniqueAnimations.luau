--!strict
-- Quais clipes cada técnica toca no personagem de quem lança. Cada nome é uma Animation em
-- ReplicatedStorage.Assets.Animations.<TechniqueId> (Studio, §16); a parceira `<Clipe>_Legs` leva só o
-- quadril e as pernas (AnimationRules.legsLayerPlays).
export type Clips = {
	cast: { string }, -- ao lançar; mais de um = alternam (AnimationRules.pickVariant)
	chargeStart: string?, -- castType "Charge": ao apertar...
	chargeLoop: string?, -- ...e repetindo até soltar
	strike: string?, -- FlickerStrike: quando o servidor confirma onde golpeou
}

local TechniqueAnimations: { [string]: Clips } = {
	GaleSlash = { cast = { "SlashA", "SlashB" } },
	SpiralCore = { cast = { "Thrust" } },
	CelestialCannon = { cast = { "Release" }, chargeStart = "ChargeStart", chargeLoop = "ChargeLoop" },
	PhantomEcho = { cast = { "SummonCast" } },
	-- O Dash segura a última pose até o golpe chegar do servidor.
	FlashStep = { cast = { "Dash" }, strike = "Slash" },
}

for _, clips in TechniqueAnimations do
	table.freeze(clips.cast)
	table.freeze(clips)
end

return table.freeze(TechniqueAnimations)
