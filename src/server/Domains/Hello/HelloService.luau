--!strict
local HelloService = {
	name = "HelloService",
}

function HelloService:init(_ctx)
	print("[HelloService] init")
end

function HelloService:start()
	print("[HelloService] start")
end

return HelloService
