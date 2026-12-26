--!strict
--!optimize 2

local jecs = require("@jecs")
local collect = require("@modules/collect")
local deserialize = require("@modules/deserialize")
local add_lints = require("@modules/runtime_lints")

-- A script-side stand-in only needs Connect. The queue must preserve the
-- original connection and every return value, including trailing nils.
local callback: (...any) -> ()
local connection = {}
local signal = {
	Connect = function(_, fn: (...any) -> ())
		callback = fn
		return connection
	end,
}
local pop, handle = collect(signal :: any)
assert(handle == connection :: any)
assert(select("#", pop()) == 0)
for i = 1, 4096 do
	callback(i, nil, i + 1, nil)
end
for i = 1, 4096 do
	local args = table.pack(pop())
	assert(args.n == 4 and args[1] == i and args[2] == nil and args[3] == i + 1 and args[4] == nil)
	if i == 2048 then
		callback(false)
	end
end
assert(pop() == false)
assert(select("#", pop()) == 0)
callback("reused")
assert(pop() == "reused")

local source = jecs.world()
local relation, target = source:entity(), source:entity()
local world = add_lints(jecs.world())
local context = {}
local pair = deserialize.ecs_deser_pairs(world, relation, target, context)
assert(pair == deserialize.ecs_deser_pairs(world, relation, target, context))
local e = world:entity()
local A, B = world:component(), world:component()
world:add(e, pair)
world:set(e, A, 11)
world:set(e, B, 22)
local a, b = world:get(e, A, B)
assert(a == 11 and b == 22 and world:has(e, pair))
local rows = 0
for entity, x, y in world:query(A, B):with(pair) do
	assert(entity == e and x == 11 and y == 22)
	rows += 1
end
assert(rows == 1)
world:delete(context[target])
assert(not world:has(e, pair) and world:get(e, B) == 22)
print("Jecs support checks passed")
