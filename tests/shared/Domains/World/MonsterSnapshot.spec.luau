--!strict
-- Formato binário dos snapshots de monstros e as regras de o que mandar para quem.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MonsterSnapshot = require(ReplicatedStorage.Shared.Domains.World.MonsterSnapshot)

local function entry(id: number, x: number?, hp: number?, anim: MonsterSnapshot.AnimState?): MonsterSnapshot.Entry
	return {
		id = id,
		position = Vector3.new(x or 0, 3, 0),
		yaw = 0,
		anim = anim or "Idle",
		hp = hp or 1,
	}
end

return function(t: any)
	local expect = t.expect

	t.describe("encode/decode", function()
		-- Ida e volta preserva tudo dentro da precisão do formato.
		t.test("round-trips within the format precision", function()
			local original: { MonsterSnapshot.Entry } = {
				{ id = 1, position = Vector3.new(1234.567, -12.3, -987.25), yaw = 1, anim = "Move", hp = 0.5 },
				{ id = 4294967295, position = Vector3.new(0, 0, 0), yaw = -2, anim = "Windup", hp = 1 },
			}
			local packet = MonsterSnapshot.decode(MonsterSnapshot.encode(123.456, original)) :: MonsterSnapshot.Packet
			expect.equal(packet.time, 123.456)
			expect.equal(#packet.entries, 2)
			local a, b = packet.entries[1], packet.entries[2]
			expect.equal(a.id, 1)
			expect.near(a.position.X, 1234.567, 1e-3)
			expect.near(a.position.Y, -12.3, 1 / 16)
			expect.near(a.position.Z, -987.25, 1e-3)
			expect.near(a.yaw, 1, math.pi / 128)
			expect.equal(a.anim, "Move")
			expect.near(a.hp, 0.5, 1 / 255)
			expect.equal(b.id, 4294967295)
			expect.near(b.yaw, -2, math.pi / 128)
			expect.equal(b.anim, "Windup")
			expect.equal(b.hp, 1)
		end)

		-- Tamanho exato: cabeçalho + 19 bytes por entrada (17 + u16 da idade).
		t.test("has the exact byte size", function()
			expect.equal(MonsterSnapshot.ENTRY_BYTES, 19)
			local buf = MonsterSnapshot.encode(0, { entry(1), entry(2), entry(3) })
			expect.equal(buffer.len(buf), MonsterSnapshot.HEADER_BYTES + 3 * MonsterSnapshot.ENTRY_BYTES)
			expect.equal(#(MonsterSnapshot.decode(MonsterSnapshot.encode(0, {})) :: any).entries, 0)
		end)

		-- Cada entrada leva o instante em que a posição foi calculada (precisão de 1 ms); sem
		-- tempo, vale o do pacote.
		t.test("round-trips the per-entry time", function()
			local moved = entry(1)
			moved.time = 49.9374
			local packet =
				MonsterSnapshot.decode(MonsterSnapshot.encode(50, { moved, entry(2) })) :: MonsterSnapshot.Packet
			expect.near(packet.entries[1].time :: number, 49.9374, 0.0005)
			expect.equal(packet.entries[2].time, 50)
		end)

		-- Idade: futuro vira 0; velha demais fica no máximo do u16 (~65 s); NaN vira 0.
		t.test("clamps the entry age", function()
			expect.equal(MonsterSnapshot.quantizeAge(10, 10), 0)
			expect.equal(MonsterSnapshot.quantizeAge(10, 10.5), 0)
			expect.equal(MonsterSnapshot.quantizeAge(10, nil), 0)
			expect.equal(MonsterSnapshot.quantizeAge(10, 0 / 0), 0)
			expect.equal(MonsterSnapshot.quantizeAge(10, 9.9), 100)
			expect.equal(MonsterSnapshot.quantizeAge(100, 0), 65535)
			local old = entry(1)
			old.time = 0
			local packet = MonsterSnapshot.decode(MonsterSnapshot.encode(100, { old })) :: MonsterSnapshot.Packet
			expect.near(packet.entries[1].time :: number, 100 - 65.535, 1e-9)
		end)

		-- Altura fora da faixa é presa no limite (não dá a volta no i16).
		t.test("clamps height to the representable range", function()
			local tall = { { id = 1, position = Vector3.new(0, 99999, 0), yaw = 0, anim = "Idle", hp = 1 } }
			local packet = MonsterSnapshot.decode(MonsterSnapshot.encode(0, tall :: any)) :: MonsterSnapshot.Packet
			expect.near(packet.entries[1].position.Y, MonsterSnapshot.Y_LIMIT, 1 / 8)
		end)

		-- Pacote malformado devolve nil (não quebra o cliente).
		t.test("malformed packets decode to nil", function()
			expect.equal(MonsterSnapshot.decode(buffer.create(3)), nil)
			local truncated = buffer.create(MonsterSnapshot.HEADER_BYTES + 5)
			buffer.writeu8(truncated, 8, 1)
			expect.equal(MonsterSnapshot.decode(truncated), nil)
		end)
	end)

	t.describe("encodeAll", function()
		-- Divide em pacotes sem passar do limite e sem perder nem repetir entradas.
		t.test("splits under the byte limit without losing entries", function()
			local entries = {}
			for id = 1, 150 do
				table.insert(entries, entry(id, id))
			end
			local packets = MonsterSnapshot.encodeAll(5, entries, 900)
			local seen = 0
			for index, buf in packets do
				expect.truthy(buffer.len(buf) <= 900)
				local packet = MonsterSnapshot.decode(buf) :: MonsterSnapshot.Packet
				expect.equal(packet.time, 5)
				for _, item in packet.entries do
					seen += 1
					expect.equal(item.id, seen)
				end
				if index < #packets then
					expect.equal(#packet.entries, MonsterSnapshot.capacity(900))
				end
			end
			expect.equal(seen, 150)
			expect.equal(#packets, math.ceil(150 / MonsterSnapshot.capacity(900)))
		end)

		-- Lista vazia: nenhum pacote; limite pequeno demais: erro claro.
		t.test("empty list gives no packets and a tiny limit errors", function()
			expect.equal(#MonsterSnapshot.encodeAll(0, {}, 900), 0)
			expect.throws(function()
				MonsterSnapshot.encodeAll(0, { entry(1) }, MonsterSnapshot.HEADER_BYTES + 1)
			end, "maxBytes")
		end)

		-- Batida sem entradas: só o cabeçalho, e o cliente lê o tempo.
		t.test("heartbeat carries only the time", function()
			local buf = MonsterSnapshot.heartbeat(42.5)
			expect.equal(buffer.len(buf), MonsterSnapshot.HEADER_BYTES)
			local packet = MonsterSnapshot.decode(buf) :: MonsterSnapshot.Packet
			expect.equal(packet.time, 42.5)
			expect.equal(#packet.entries, 0)
		end)

		-- Capacidade nunca passa de 255 (contador u8).
		t.test("capacity is capped by the u8 counter", function()
			expect.equal(MonsterSnapshot.capacity(100000), 255)
			expect.equal(MonsterSnapshot.capacity(0), 0)
		end)
	end)

	t.describe("quantization", function()
		-- Vida > 0 nunca vira 0; 0 e NaN viram 0; acima de 1 fica 255.
		t.test("hp above zero never quantizes to zero", function()
			expect.equal(MonsterSnapshot.quantizeHp(0.0001), 1)
			expect.equal(MonsterSnapshot.quantizeHp(0), 0)
			expect.equal(MonsterSnapshot.quantizeHp(-1), 0)
			expect.equal(MonsterSnapshot.quantizeHp(0 / 0), 0)
			expect.equal(MonsterSnapshot.quantizeHp(1), 255)
			expect.equal(MonsterSnapshot.quantizeHp(2), 255)
		end)

		-- Yaw dá a volta: 2π = 0 e ângulos negativos funcionam.
		t.test("yaw wraps around", function()
			expect.equal(MonsterSnapshot.quantizeYaw(0), 0)
			expect.equal(MonsterSnapshot.quantizeYaw(2 * math.pi), 0)
			expect.equal(MonsterSnapshot.quantizeYaw(-math.pi / 2), 192)
			expect.near(MonsterSnapshot.dequantizeYaw(192), -math.pi / 2)
		end)
	end)

	t.describe("shouldSend", function()
		local KEY, EPS = 1, 0.05

		-- Nunca enviado: envia.
		t.test("sends when never sent", function()
			expect.truthy(MonsterSnapshot.shouldSend(nil, -math.huge, entry(1), 0, KEY, EPS))
		end)

		-- Nada visível mudou: não envia até o keyframe (borda do keyframe envia).
		t.test("skips unchanged entries until the keyframe, edge included", function()
			local last = entry(1, 10)
			expect.falsy(MonsterSnapshot.shouldSend(last, 0, entry(1, 10.04), 0.99, KEY, EPS))
			expect.truthy(MonsterSnapshot.shouldSend(last, 0, entry(1, 10), 1, KEY, EPS))
		end)

		-- Mudanças que contam: posição além do epsilon, animação, vida e yaw quantizados.
		t.test("sends on movement, animation, hp or yaw change", function()
			local last = entry(1, 10)
			expect.truthy(MonsterSnapshot.shouldSend(last, 0, entry(1, 10.06), 0.1, KEY, EPS))
			expect.truthy(MonsterSnapshot.shouldSend(last, 0, entry(1, 10, 1, "Move"), 0.1, KEY, EPS))
			expect.truthy(MonsterSnapshot.shouldSend(last, 0, entry(1, 10, 0.5), 0.1, KEY, EPS))
			local turned = entry(1, 10)
			turned.yaw = 0.5
			expect.truthy(MonsterSnapshot.shouldSend(last, 0, turned, 0.1, KEY, EPS))
		end)

		-- Diferenças abaixo da quantização não geram envio.
		t.test("sub-quantization hp and yaw changes are skipped", function()
			local last = entry(1, 10, 0.5)
			local tiny = entry(1, 10, 0.5 + 0.0005)
			tiny.yaw = 0.001
			expect.falsy(MonsterSnapshot.shouldSend(last, 0, tiny, 0.1, KEY, EPS))
		end)
	end)

	t.describe("diffInterest", function()
		-- Quem entrou e quem saiu, ordenados; os que continuam não aparecem.
		t.test("lists added and removed ids, sorted", function()
			local added, removed = MonsterSnapshot.diffInterest({ [5] = true, [2] = true, [9] = true }, { 9, 7, 1 })
			expect.deepEqual(added, { 1, 7 })
			expect.deepEqual(removed, { 2, 5 })
		end)

		-- Conjuntos vazios.
		t.test("handles empty sets", function()
			local added, removed = MonsterSnapshot.diffInterest({}, {})
			expect.equal(#added, 0)
			expect.equal(#removed, 0)
			added, removed = MonsterSnapshot.diffInterest({ [3] = true }, {})
			expect.deepEqual(removed, { 3 })
		end)
	end)

	t.describe("animFor", function()
		t.test("windup and recover win; otherwise speed decides, edge included", function()
			expect.equal(MonsterSnapshot.animFor("Windup", 10, 0.5), "Windup")
			expect.equal(MonsterSnapshot.animFor("Recover", 10, 0.5), "Recover")
			expect.equal(MonsterSnapshot.animFor("Chase", 0.5, 0.5), "Move")
			expect.equal(MonsterSnapshot.animFor("Chase", 0.49, 0.5), "Idle")
			expect.equal(MonsterSnapshot.animFor("Return", 3, 0.5), "Move")
		end)
	end)
end
