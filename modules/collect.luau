--!strict
--!optimize 2
local function collect(signal)
	-- Removing index one shifts every pending event. Advance a cursor instead
	-- and release consumed arguments even when the queue never drains.
	local enqueued: { { [number]: any, n: number } } = {}
	local head, tail = 1, 0

	local connection = signal:Connect(function(...)
		tail += 1
		enqueued[tail] = table.pack(...)
	end)

	return function(): ...any
		if head > tail then
			return
		end

		local args = enqueued[head]
		enqueued[head] = nil
		head += 1
		if head > tail then
			head, tail = 1, 0
		end
		return unpack(args, 1, args.n)
	end, connection
end

type Signal<T... = ...any> = {
    Connect: (self: Signal<T...>, callback: (T...) -> ()) -> RBXScriptConnection,
    ConnectParallel: (self: Signal<T...>, callback: (T...) -> ()) -> RBXScriptConnection,
    Once: (self: Signal<T...>, callback: (T...) -> ()) -> RBXScriptConnection,
    Wait: (self: Signal<T...>) -> (T...)
}

return collect :: <T...>(Signal<T...>) -> (() -> (T...), RBXScriptConnection)
