--!strict
-- Cópia do avatar usada como clone do Eco Fantasma: não pode ter física nem scripts.
local PhysicsService = game:GetService("PhysicsService")
local StarterPlayer = game:GetService("StarterPlayer")
local PhantomEcho = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Techniques.VFX.PhantomEcho)

local function fakeCharacter(): Model
	local character = Instance.new("Model")
	character.Name = "Fake"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.CanCollide = true
	root.Parent = character
	local torso = Instance.new("Part")
	torso.Name = "UpperTorso"
	torso.CanCollide = true
	torso.Transparency = 0.9
	torso.Parent = character
	local joint = Instance.new("Motor6D")
	joint.Name = "Waist"
	joint.Part0 = root
	joint.Part1 = torso
	joint.Parent = torso
	local humanoid = Instance.new("Humanoid")
	-- R15 como o avatar de verdade: é o rig em que o Humanoid força colisão no tronco.
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.Parent = character
	local script = Instance.new("LocalScript")
	script.Name = "Animate"
	script.Parent = character
	character.PrimaryPart = root
	character.Archivable = false
	character:SetAttribute("CombatantId", 7)
	return character
end

-- A peça colide com alguma coisa? CanCollide desligado ou grupo que não colide com nenhum.
local function collidesWithAnything(part: BasePart): boolean
	if not part.CanCollide then
		return false
	end
	for _, group in PhysicsService:GetRegisteredCollisionGroups() do
		if PhysicsService:CollisionGroupsAreCollidable(part.CollisionGroup, group.name) then
			return true
		end
	end
	return false
end

return function(t: any)
	local expect = t.expect

	-- Bug: o Humanoid da cópia religava a colisão e o clone empurrava o jogador.
	t.test("ghost copy has no physics, no scripts and a passive humanoid", function()
		local character = fakeCharacter()
		local ghost = PhantomEcho.makeGhost(character, nil, 0.5)
		expect.truthy(ghost)
		local model = ghost :: Model
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") then
				expect.falsy(descendant.CanCollide)
				expect.equal(descendant.CollisionGroup, PhantomEcho.COLLISION_GROUP)
				expect.falsy(descendant.CanQuery)
				expect.falsy(descendant.CanTouch)
			end
			expect.falsy(descendant:IsA("LuaSourceContainer"))
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
		expect.falsy(humanoid.EvaluateStateMachine)
		expect.equal(model:GetAttribute("CombatantId"), nil)
		character:Destroy()
		model:Destroy()
	end)

	-- Transparência: a peça fica pelo menos tão transparente quanto o pedido, nunca menos.
	t.test("ghost copy keeps the higher transparency and restores Archivable", function()
		local character = fakeCharacter()
		local model = PhantomEcho.makeGhost(character, nil, 0.5) :: Model
		expect.equal((model:FindFirstChild("HumanoidRootPart") :: BasePart).Transparency, 0.5)
		expect.near((model:FindFirstChild("UpperTorso") :: BasePart).Transparency, 0.9)
		expect.falsy(character.Archivable)
		character:Destroy()
		model:Destroy()
	end)

	-- O visual do template (Highlight) vai junto.
	t.test("ghost copy carries a clone of the ghost template", function()
		local character = fakeCharacter()
		local highlight = Instance.new("Highlight")
		highlight.Name = "Ghost"
		local model = PhantomEcho.makeGhost(character, highlight, 0.5) :: Model
		expect.truthy(model:FindFirstChild("Ghost"))
		expect.equal(highlight.Parent, nil)
		character:Destroy()
		model:Destroy()
		highlight:Destroy()
	end)

	-- Bug: com todas as peças ancoradas os Motor6D não giravam e o clone deslizava parado atrás
	-- do lançador. Só a raiz fica ancorada; os membros seguem pelas juntas, sem massa.
	t.test("only the root is anchored so the ghost can animate", function()
		local character = fakeCharacter()
		local model = PhantomEcho.makeGhost(character, nil, 0.5) :: Model
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
		local torso = model:FindFirstChild("UpperTorso") :: BasePart
		expect.truthy(root.Anchored)
		expect.falsy(torso.Anchored)
		expect.truthy(torso.Massless)
		character:Destroy()
		model:Destroy()
	end)

	-- Peça sem junta até a raiz cairia para sempre (sem colisão): volta a ser ancorada.
	t.test("loose parts are anchored once the ghost is in the world", function()
		local character = fakeCharacter()
		local loose = Instance.new("Part")
		loose.Name = "Loose"
		loose.Parent = character
		local model = PhantomEcho.makeGhost(character, nil, 0.5) :: Model
		model.Parent = workspace
		PhantomEcho.anchorLoose(model)
		expect.truthy((model:FindFirstChild("Loose") :: BasePart).Anchored)
		expect.falsy((model:FindFirstChild("UpperTorso") :: BasePart).Anchored)
		character:Destroy()
		model:Destroy()
	end)

	-- Espectro: depois de alguns passos da física no mundo, nenhuma peça colide, é achada por
	-- raycast/overlap ou dispara Touched (lançador, inimigos e jogadores).
	-- Bug: o Humanoid R15 religava CanCollide do tronco ao entrar no mundo e o clone empurrava.
	t.test("ghost stays non-colliding after physics steps in the world", function()
		local character = fakeCharacter()
		local model = PhantomEcho.makeGhost(character, nil, 0.5) :: Model
		model:PivotTo(CFrame.new(0, 500, 0))
		model.Parent = workspace
		PhantomEcho.anchorLoose(model)
		for _ = 1, 5 do
			task.wait()
		end
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") then
				expect.falsy(collidesWithAnything(descendant))
				expect.falsy(descendant.CanQuery)
				expect.falsy(descendant.CanTouch)
			end
		end
		character:Destroy()
		model:Destroy()
	end)
end
