--!strict
--!optimize 2
local jecs = require("@jecs")

local function dbg_info(n: number): any
	return debug.info(n, "s")
end
local function throw(msg: string)
	local s = 1
	local root = dbg_info(1)
	repeat
		s += 1
	until dbg_info(s) ~= root
	if warn then
		error(msg, s)
	else
		print(`[jecs] error: {msg}\n`)
	end
end

local function ASSERT<T>(v: T, msg: string)
	if v then
		return
	end
	throw(msg)
end

-- Capture this world's methods before installing the diagnostic wrappers.
-- In particular, name lookup must bypass the get wrapper.
local function runtime_lints_add(world: jecs.World)
	type Methods = {
		set: (jecs.World, jecs.Entity<any>, jecs.Id, any) -> (),
		add: (jecs.World, jecs.Entity<any>, jecs.Id, any?) -> (),
		get: (jecs.World, jecs.Entity<any>, ...jecs.Id) -> ...any,
	}
	local methods = world :: Methods
	local set, add, get = methods.set, methods.add, methods.get

	local function get_name(id: jecs.Id): string
		return get(world, id, jecs.Name) or tostring(id)
	end

	local function bname(id: jecs.Id): string
		if jecs.IS_PAIR(id) then
			local first = get_name(jecs.pair_first(world, id))
			local second = get_name(jecs.pair_second(world, id))
			return `pair({first}, {second})`
		end
		return get_name(id)
	end

	methods.set = function(self, entity, id, value)
		if jecs.is_tag(self, id) then
			if value == nil then
				throw("cannot set component value to nil")
			else
				local name = bname(id)
				throw(`cannot set a component value because {name} is a tag. Use world:add({bname(entity)}, {name}) instead`)
			end
			return
		end
		set(self, entity, id, value)
	end

	methods.add = function(self, entity, id, value)
		if value ~= nil then
			throw(`You provided a value when none was expected. Did you mean to use world:add({bname(entity)}, {bname(id)})?`)
		end
		add(self, entity, id)
	end

	methods.get = function(self, entity, ...)
		local length = select("#", ...)
		ASSERT(length < 5, "world:get does not support more than 4 components")
		for i = 1, length do
			local id = select(i, ...)
			if jecs.is_tag(self, id) then
				local name = bname(id)
				throw(`cannot get (#{i}) component {name} because it is a tag. Use world:has({bname(entity)}, {name}) instead`)
			end
		end
		return get(self, entity, ...)
	end

	return world
end

return runtime_lints_add
