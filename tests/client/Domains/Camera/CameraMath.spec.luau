--!strict
-- Contas da câmera isométrica: zoom limitado e ângulos corretos.
local StarterPlayer = game:GetService("StarterPlayer")
local CameraFolder = StarterPlayer.StarterPlayerScripts.Client.Domains.Camera
local CameraMath = require(CameraFolder.CameraMath)
local AimMath = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Techniques.AimMath)

local CFG = {
	pitch = 55,
	yaw = 45,
	distance = 70,
	minDistance = 45,
	maxDistance = 100,
	zoomStep = 5,
	fieldOfView = 30,
}

return function(t: any)
	local expect = t.expect

	-- Distância fica entre o mínimo e o máximo.
	t.test("clampDistance keeps the distance within limits", function()
		expect.equal(CameraMath.clampDistance(10, CFG), 45)
		expect.equal(CameraMath.clampDistance(500, CFG), 100)
		expect.equal(CameraMath.clampDistance(60, CFG), 60)
	end)

	-- Roda para frente aproxima, para trás afasta, sem passar dos limites.
	t.test("applyZoom moves by zoomStep and respects limits", function()
		expect.equal(CameraMath.applyZoom(70, 1, CFG), 65)
		expect.equal(CameraMath.applyZoom(70, -1, CFG), 75)
		expect.equal(CameraMath.applyZoom(46, 1, CFG), 45)
		expect.equal(CameraMath.applyZoom(99, -1, CFG), 100)
	end)

	-- Pinça: proporcional aos dedos, dentro dos limites; dedos parados ou valor inválido não mexem.
	t.test("pinchZoom scales the distance within limits", function()
		expect.near(CameraMath.pinchZoom(70, 1.25, CFG), 56, 1e-6)
		expect.near(CameraMath.pinchZoom(70, 0.875, CFG), 80, 1e-6)
		expect.equal(CameraMath.pinchZoom(70, 1, CFG), 70)
		expect.equal(CameraMath.pinchZoom(70, 10, CFG), 45)
		expect.equal(CameraMath.pinchZoom(70, 0.1, CFG), 100)
		for _, invalid in { 0, -1, math.huge, 0 / 0 } do
			expect.equal(CameraMath.pinchZoom(70, invalid, CFG), 70)
		end
	end)

	-- O deslocamento tem a distância, a inclinação e a rotação configuradas.
	t.test("offset has the configured distance, pitch and yaw", function()
		local offset = CameraMath.offset(CFG.pitch, CFG.yaw, CFG.distance)
		expect.near(offset.Magnitude, CFG.distance, 1e-4)
		expect.near(math.deg(math.asin(offset.Y / offset.Magnitude)), CFG.pitch, 1e-4)
		expect.near(math.deg(math.atan2(offset.X, offset.Z)), CFG.yaw, 1e-4)
	end)

	-- A câmera fica no deslocamento e olha para o alvo.
	t.test("cameraCFrame sits at the offset and looks at the target", function()
		local target = Vector3.new(10, 3, -5)
		local cframe = CameraMath.cameraCFrame(target, CFG, CFG.distance)
		local expectedPosition = target + CameraMath.offset(CFG.pitch, CFG.yaw, CFG.distance)
		expect.near((cframe.Position - expectedPosition).Magnitude, 0, 1e-4)
		local toTarget = (target - cframe.Position).Unit
		expect.near(cframe.LookVector:Dot(toTarget), 1, 1e-4)
	end)

	-- O tremor desliza a câmera no plano da tela: mesma rotação, mesma distância até o plano do alvo.
	t.test("shake slides the camera without turning it", function()
		local target = Vector3.new(10, 3, -5)
		local steady = CameraMath.cameraCFrame(target, CFG, CFG.distance)
		local shaken = CameraMath.cameraCFrame(target, CFG, CFG.distance, Vector3.new(0.3, -0.2, 0))
		local moved = shaken.Position - steady.Position
		expect.near(moved:Dot(steady.RightVector), 0.3, 1e-4)
		expect.near(moved:Dot(steady.UpVector), -0.2, 1e-4)
		expect.near(moved:Dot(steady.LookVector), 0, 1e-4)
		expect.near(shaken.LookVector:Dot(steady.LookVector), 1, 1e-4)
		local zero = CameraMath.cameraCFrame(target, CFG, CFG.distance, Vector3.zero)
		expect.near((zero.Position - steady.Position).Magnitude, 0, 1e-6)
	end)

	-- Bug: mirar durante o tremor acertava um ponto do chão deslocado junto com a câmera.
	t.test("removing the shake shift aims where the steady camera would", function()
		local target = Vector3.new(10, 3, -5)
		local shake = Vector3.new(0.8, -0.6, 0)
		local steady = CameraMath.cameraCFrame(target, CFG, CFG.distance)
		local shaken = CameraMath.cameraCFrame(target, CFG, CFG.distance, shake)
		local direction = (target + Vector3.new(6, 0, 2) - steady.Position).Unit
		local wanted = AimMath.groundPoint(steady.Position, direction, target.Y) :: Vector3
		local pushed = AimMath.groundPoint(shaken.Position, direction, target.Y) :: Vector3
		local origin = shaken.Position - CameraMath.shakeShift(shaken, shake)
		local corrected = AimMath.groundPoint(origin, direction, target.Y) :: Vector3
		expect.truthy((pushed - wanted).Magnitude > 0.5)
		expect.near((corrected - wanted).Magnitude, 0, 1e-3)
	end)
end
