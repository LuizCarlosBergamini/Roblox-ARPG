--!strict
-- Evento simples, sem dependências.
-- Cada handler roda via task.spawn: um handler com erro não impede os outros,
-- e handlers que não fazem yield continuam rodando de forma síncrona.

export type Connection = {
	connected: boolean,
	disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
	connect: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	once: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	fire: (self: Signal<T...>, T...) -> (),
	disconnectAll: (self: Signal<T...>) -> (),
}

local Signal = {}

function Signal.new<T...>(): Signal<T...>
	local records: { { handler: (T...) -> (), connection: Connection } } = {}

	local function removeRecord(connection: Connection)
		for index, record in records do
			if record.connection == connection then
				table.remove(records, index)
				return
			end
		end
	end

	local signal = {} :: Signal<T...>

	function signal.connect(_self: Signal<T...>, handler: (T...) -> ()): Connection
		local connection = { connected = true } :: Connection
		function connection.disconnect(conn: Connection)
			if conn.connected then
				conn.connected = false
				removeRecord(conn)
			end
		end
		table.insert(records, { handler = handler, connection = connection })
		return connection
	end

	function signal.once(self: Signal<T...>, handler: (T...) -> ()): Connection
		local connection: Connection
		connection = self:connect(function(...: T...)
			connection:disconnect()
			handler(...)
		end)
		return connection
	end

	function signal.fire(_self: Signal<T...>, ...: T...)
		-- Cópia: handlers podem desconectar durante o disparo.
		for _, record in table.clone(records) do
			if record.connection.connected then
				task.spawn(record.handler, ...)
			end
		end
	end

	function signal.disconnectAll(_self: Signal<T...>)
		for _, record in table.clone(records) do
			record.connection:disconnect()
		end
	end

	return signal
end

return Signal
