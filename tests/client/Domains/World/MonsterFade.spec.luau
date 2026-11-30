--!strict
-- Sumiço da morte e volta ao pool (bug: modelo reaproveitado invisível, só a barra de vida).
-- O tween da morte tinha a mesma duração do task.delay que devolvia o corpo ao pool; o último
-- quadro do tween às vezes rodava depois da restauração e deixava as partes com Transparency 1.
local StarterPlayer = game:GetService("StarterPlayer")
local MonsterFade = require(StarterPlayer.StarterPlayerScripts.Client.Domains.World.MonsterFade)

local function fakeBody(): ({ BasePart }, { [BasePart]: number })
	local parts: { BasePart } = {}
	local original: { [BasePart]: number } = {}
	for index, value in { 0, 0.2, 1 } do
		local part = Instance.new("Part")
		part.Name = `Part{index}`
		part.Transparency = value
		table.insert(parts, part)
		original[part] = value
	end
	return parts, original
end

local function destroyAll(parts: { BasePart })
	for _, part in parts do
		part:Destroy()
	end
end

return function(t: any)
	local expect = t.expect

	-- Um tween por parte, tocando.
	t.test("fades every part with a playing tween", function()
		local parts, original = fakeBody()
		local tweens = MonsterFade.out(original, 5)
		expect.equal(#tweens, #parts)
		for _, tween in tweens do
			expect.equal(tween.PlaybackState, Enum.PlaybackState.Playing)
		end
		MonsterFade.restore(tweens, original)
		destroyAll(parts)
	end)

	-- Regressão: voltar ao pool no meio do sumiço cancela os tweens (nenhum quadro atrasado
	-- escreve depois) e devolve a transparência original de cada parte.
	t.test("restoring mid-fade cancels the tweens and restores the original transparency", function()
		local parts, original = fakeBody()
		local tweens = MonsterFade.out(original, 5)
		local kept = table.clone(tweens)
		MonsterFade.restore(tweens, original)
		for _, tween in kept do
			expect.equal(tween.PlaybackState, Enum.PlaybackState.Cancelled)
		end
		for part, value in original do
			expect.near(part.Transparency, value)
		end
		expect.equal(#tweens, 0)
		destroyAll(parts)
	end)

	-- Corpo que volta ao pool sem ter morrido (saiu do raio): sem tweens, só restaura.
	t.test("restoring with no fade just restores the transparency", function()
		local parts, original = fakeBody()
		parts[1].Transparency = 1
		MonsterFade.restore({}, original)
		expect.near(parts[1].Transparency, 0)
		destroyAll(parts)
	end)
end
