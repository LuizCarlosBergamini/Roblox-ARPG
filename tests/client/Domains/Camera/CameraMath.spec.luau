--!strict
-- Contas da câmera isométrica: zoom limitado e ângulos corretos.
local StarterPlayer = game:GetService("StarterPlayer")
local CameraFolder = StarterPlayer.StarterPlayerScripts.Client.Domains.Camera
local CameraMath = require(CameraFolder.CameraMath)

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
end
