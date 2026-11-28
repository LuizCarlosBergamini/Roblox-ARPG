--!strict
-- Regras de conversão dos Attributes da câmera numa config válida.
local StarterPlayer = game:GetService("StarterPlayer")
local CameraFolder = (StarterPlayer :: any).StarterPlayerScripts.Client.Domains.Camera
local CameraConfig = require(CameraFolder.CameraConfig)

local function validRaw(): { [string]: any }
	return { Pitch = 55, Yaw = 45, Distance = 70, MinDistance = 45, MaxDistance = 100, ZoomStep = 5, FieldOfView = 30 }
end

return function(t: any)
	local expect = t.expect

	-- Attributes válidos viram a config sem problemas.
	t.test("valid attributes map to the config with no problems", function()
		local cfg, problems = CameraConfig.fromAttributes(validRaw())
		expect.equal(#problems, 0)
		expect.equal(cfg.pitch, 55)
		expect.equal(cfg.yaw, 45)
		expect.equal(cfg.distance, 70)
		expect.equal(cfg.minDistance, 45)
		expect.equal(cfg.maxDistance, 100)
		expect.equal(cfg.zoomStep, 5)
		expect.equal(cfg.fieldOfView, 30)
	end)

	-- Distância inicial fora dos limites é trazida para dentro.
	t.test("the starting distance is clamped into the zoom limits", function()
		local raw = validRaw()
		raw.Distance = 500
		local cfg = CameraConfig.fromAttributes(raw)
		expect.equal(cfg.distance, 100)
	end)

	-- Min maior que max é corrigido trocando os dois.
	t.test("swaps MinDistance and MaxDistance when inverted", function()
		local raw = validRaw()
		raw.MinDistance = 120
		raw.MaxDistance = 40
		local cfg, problems = CameraConfig.fromAttributes(raw)
		expect.equal(cfg.minDistance, 40)
		expect.equal(cfg.maxDistance, 120)
		expect.equal(#problems, 1)
	end)

	-- Pitch nunca chega a 90 (câmera reta para baixo perde a orientação).
	t.test("pitch is limited below 90 degrees", function()
		local raw = validRaw()
		raw.Pitch = 90
		local cfg = CameraConfig.fromAttributes(raw)
		expect.truthy(cfg.pitch < 90)
	end)

	-- Asset vazio ainda gera uma config utilizável (com problemas reportados).
	t.test("an empty asset still yields a usable config", function()
		local cfg, problems = CameraConfig.fromAttributes({})
		expect.truthy(#problems > 0)
		expect.truthy(cfg.distance >= cfg.minDistance and cfg.distance <= cfg.maxDistance)
	end)
end
