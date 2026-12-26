--!strict
--!optimize 2
-- Contract-level unit tests for the public jecs API.
-- Run from the repo root: `luau test/spec.luau` (expects "0 fails").
-- Complements test/tests.luau (regression repros) with one section per API
-- surface plus a seeded model-based fuzz test that checks the world against a
-- plain-table reference model after every operation.

local jecs = require("@jecs")
local testkit = require("@modules/testkit")

local it = testkit.test()
local TEST, CASE = it.TEST, it.CASE
local CHECK, FINISH = it.CHECK, it.FINISH
local CHECK_EXPECT_ERR = it.CHECK_EXPECT_ERR :: ((() -> ()) -> ())

local pair = jecs.pair
local Wildcard = jecs.Wildcard
local ChildOf = jecs.ChildOf
local ECS_ID, ECS_GENERATION = jecs.ECS_ID, jecs.ECS_GENERATION

type World = jecs.World
type Entity<T = any> = jecs.Entity<T>

-- Public ids are branded, but these tests also check their numeric representation.
local function raw_id(id: jecs.Id): number
	return (id :: any) :: number
end
local function entity_id(id: number): jecs.Entity
	return (id :: any) :: jecs.Entity
end

-- Helpers ---------------------------------------------------------------------

-- world:targets() was removed upstream; walk world:target() indices instead.
local function targets_of_entity(world: any, entity: any, relation: any): () -> any
	local index = 0
	return function(): any
		local target = world:target(entity, relation, index)
		index += 1
		return target
	end
end

local function collect(iter: any): { any }
	local out = {}
	for v in iter do
		table.insert(out, v)
	end
	return out
end

local function set_of(list: { any }): { [any]: boolean }
	local s = {}
	for _, v in list do
		s[v] = true
	end
	return s
end

local function same_set(a: { any }, b: { any }): boolean
	if #a ~= #b then
		return false
	end
	local sa = set_of(a)
	local n = 0
	for _ in sa do
		n += 1
	end
	if n ~= #a then
		return false -- duplicates
	end
	for _, v in b do
		if not sa[v] then
			return false
		end
	end
	return true
end

local function query_entities(q: any): { any }
	local out = {}
	for e in q do
		table.insert(out, e)
	end
	return out
end

-- Every archetype edge must lead to an archetype that is still registered.
local function edges_are_live(world: any): boolean
	for _, edges in world.archetype_edges do
		for _, to in edges do
			if world.archetypes[to.id] ~= to then
				return false
			end
		end
	end
	return true
end

local function has_duplicates(list: { any }): boolean
	local seen = {}
	for _, v in list do
		if seen[v] then
			return true
		end
		seen[v] = true
	end
	return false
end

-- Dense slots 1..alive_count hold the alive entities and the slots after them
-- the free list; every sparse record must point at its own dense slot.
local function entity_index_ok(world: any): (boolean, string)
	local ei = world.entity_index
	local dense, sparse = ei.dense_array, ei.sparse_array
	local n = #dense
	if ei.alive_count > n then
		return false, `alive_count {ei.alive_count} > #dense {n}`
	end
	local seen = {}
	for i = 1, n do
		local index = ECS_ID(dense[i])
		if seen[index] then
			return false, `index {index} twice in the dense array`
		end
		seen[index] = true
		local r = sparse[index]
		if not r or r.dense ~= i then
			return false, `sparse[{index}].dense ~= {i}`
		end
	end
	for index, r in sparse do
		if r.dense ~= 0 and not seen[index] then
			return false, `sparse[{index}] points at dense {r.dense} but is not in it`
		end
	end
	return true, ""
end

-- Deterministic xorshift32 so fuzz failures reproduce from the seed.
local function rng(seed: number)
	local state = seed
	return function(n: number): number
		state = bit32.bxor(state, bit32.lshift(state, 13))
		state = bit32.bxor(state, bit32.rshift(state, 17))
		state = bit32.bxor(state, bit32.lshift(state, 5))
		return state % n + 1
	end
end

--------------------------------------------------------------------------------
TEST("id encoding", function()
	CASE("pair round-trips first and second")
	do
		local world = jecs.world()
		local r = world:entity()
		local t = world:entity()
		local p = pair(r, t)
		CHECK(jecs.IS_PAIR(p))
		CHECK(jecs.pair_first(world, p) == r)
		CHECK(jecs.pair_second(world, p) == t)
		CHECK(raw_id(jecs.ECS_PAIR_FIRST(p)) == ECS_ID(r))
		CHECK(raw_id(jecs.ECS_PAIR_SECOND(p)) == ECS_ID(t))
	end

	CASE("pair is order sensitive")
	do
		local world = jecs.world()
		local a, b = world:entity(), world:entity()
		CHECK(pair(a, b) ~= pair(b, a))
	end

	CASE("plain entities and components are not pairs")
	do
		local world = jecs.world()
		CHECK(not jecs.IS_PAIR(world:entity()))
		CHECK(not jecs.IS_PAIR(world:component()))
		CHECK(not jecs.IS_PAIR(Wildcard))
	end

	CASE("pair strips generations so stale and fresh handles build the same pair id")
	do
		local world = jecs.world()
		local r = world:entity()
		local t = world:entity()
		local t_next_gen = jecs.ECS_GENERATION_INC(t)
		CHECK(pair(r, t) == pair(r, t_next_gen))
	end

	CASE("pair_first/pair_second resolve to the alive generation")
	do
		local world = jecs.world()
		local r = world:entity()
		world:delete(r)
		local r2 = world:entity() -- recycles r's index with a new generation
		CHECK(ECS_ID(r2) == ECS_ID(r))
		local t = world:entity()
		CHECK(jecs.pair_first(world, pair(r2, t)) == r2)
	end

	CASE("ECS_COMBINE / ECS_ID / ECS_GENERATION round trip")
	do
		for _, gen in { 0, 1, 2, 1000, 65535 } do
			for _, id in { 1, 2, 255, 1024, 2 ^ 24 - 1 } do
				local e = jecs.ECS_COMBINE(id, gen)
				CHECK(ECS_ID(e) == id)
				CHECK(ECS_GENERATION(e) == gen)
			end
		end
	end

	CASE("ECS_GENERATION_INC increments and wraps at 2^16")
	do
		CHECK(ECS_GENERATION(jecs.ECS_GENERATION_INC(entity_id(42))) == 1)
		CHECK(ECS_ID(jecs.ECS_GENERATION_INC(entity_id(42))) == 42)
		local e = jecs.ECS_COMBINE(42, 7)
		CHECK(ECS_GENERATION(jecs.ECS_GENERATION_INC(e)) == 8)
		CHECK(raw_id(jecs.ECS_GENERATION_INC(jecs.ECS_COMBINE(42, 65535))) == 42)
	end
end)

--------------------------------------------------------------------------------
TEST("entity lifecycle", function()
	CASE("new entities are unique, alive and empty")
	do
		local world = jecs.world()
		local seen = {}
		for _ = 1, 500 do
			local e = world:entity()
			CHECK(not seen[e])
			seen[e] = true
			CHECK(world:contains(e))
			CHECK(world:exists(e))
		end
	end

	CASE("deleted entity is no longer contained")
	do
		local world = jecs.world()
		local e = world:entity()
		world:delete(e)
		CHECK(not world:contains(e))
	end

	CASE("recycled id keeps its index and bumps the generation")
	do
		local world = jecs.world()
		local e = world:entity()
		world:delete(e)
		local e2 = world:entity()
		CHECK(e2 ~= e)
		CHECK(ECS_ID(e2) == ECS_ID(e))
		CHECK(ECS_GENERATION(e2) == ECS_GENERATION(e) + 1)
		CHECK(world:contains(e2))
		CHECK(not world:contains(e))
	end

	CASE("stale handle: reads are empty and writes are ignored")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local e = world:entity()
		world:set(e, C, 1)
		world:delete(e)
		local e2 = world:entity()
		world:set(e2, C, 2)

		CHECK(world:get(e, C) == nil)
		CHECK(not world:has(e, C))
		world:set(e, C, 99)
		world:remove(e, C)
		CHECK(world:get(e2, C) == 2)
		CHECK(world:has(e2, C))
	end

	CASE("deleting twice is a no-op and does not free the recycled entity")
	do
		local world = jecs.world()
		local e = world:entity()
		world:delete(e)
		local e2 = world:entity()
		world:delete(e)
		CHECK(world:contains(e2))
	end

	CASE("many create/delete cycles never return a live duplicate")
	do
		local world = jecs.world()
		local alive: { jecs.Entity } = {}
		local next_rand = rng(1234)
		for _ = 1, 2000 do
			if next_rand(3) == 1 and #alive > 0 then
				local i = next_rand(#alive)
				world:delete(alive[i])
				alive[i] = alive[#alive]
				alive[#alive] = nil
			else
				local e = world:entity()
				CHECK(not table.find(alive, e))
				table.insert(alive, e)
			end
		end
		for _, e in alive do
			CHECK(world:contains(e))
		end
	end

	CASE("world:entity(id) creates that exact id")
	do
		local world = jecs.world()
		local wanted = 5000
		local e = world:entity(wanted)
		CHECK(raw_id(e) == wanted)
		CHECK(world:contains(entity_id(wanted)))
		local other = world:entity()
		CHECK(raw_id(other) ~= wanted)
	end

	CASE("world:entity(id) on an alive id returns it unchanged")
	do
		local world = jecs.world()
		local e = world:entity()
		local count_before = world.entity_index.alive_count
		CHECK(world:entity(e) == e)
		CHECK(world.entity_index.alive_count == count_before)
	end

	-- An entity that lost its last component used to stay in
	-- ROOT_ARCHETYPE.entities; a later clear/delete of any empty entity then
	-- rewrote its record.row and its data became unreadable.
	CASE("clear() of an empty entity must not corrupt an unrelated entity")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local D = world:component() :: Entity<number>
		local a = world:entity()
		world:set(a, C, 1)
		world:remove(a, C)
		world:set(a, D, 42)
		world:clear(world:entity())
		CHECK(world:get(a, D) == 42)
	end

	CASE("delete() of an empty entity must not corrupt an unrelated entity")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local D = world:component() :: Entity<number>
		local a = world:entity()
		world:set(a, C, 1)
		world:remove(a, C)
		world:set(a, D, 42)
		world:delete(world:entity())
		CHECK(world:get(a, D) == 42)
	end

	CASE("target cleanup leaves the source out of ROOT_ARCHETYPE.entities")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local Likes = world:entity()
		local a, b = world:entity(), world:entity()
		world:add(a, pair(Likes, b))
		world:delete(b)
		world:set(a, C, 16)
		world:clear(world:entity())
		CHECK(world:get(a, C) == 16)
		CHECK(#world.ROOT_ARCHETYPE.entities == 0)
	end

	CASE("every way of losing the last component leaves no ROOT_ARCHETYPE row")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local D = world:component() :: Entity<number>
		local T = world:entity()
		local R = world:entity()
		local ways: { (jecs.Entity) -> () } = {
			function(e) world:set(e, C, 1); world:remove(e, C) end,
			function(e) world:set(e, C, 1); jecs.bulk_remove(world, e, { C }) end,
			function(e) world:set(e, C, 1); world:clear(e) end,
			function(e) local tag = world:entity(); world:add(e, tag); world:delete(tag) end,
			function(e) local t = world:entity(); world:add(e, pair(R, t)); world:delete(t) end,
			function(e) local rel = world:entity(); world:add(e, pair(rel, T)); world:delete(rel) end,
		}
		local victims = {}
		for i, lose_last in ways do
			local e = world:entity()
			lose_last(e)
			CHECK(world:contains(e))
			CHECK(jecs.record(world, e).archetype == world.ROOT_ARCHETYPE)
			CHECK(jecs.record(world, e).row == 0)
			world:set(e, D, i)
			victims[i] = e
		end
		CHECK(#world.ROOT_ARCHETYPE.entities == 0)
		for _ = 1, 3 do
			world:clear(world:entity())
			world:delete(world:entity())
		end
		for i, e in victims do
			CHECK(world:get(e, D) == i)
		end
	end

	CASE("world:entity(id) revives a dead index at the requested generation")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local e = world:entity()
		world:delete(e)
		local want = jecs.ECS_GENERATION_INC(e)
		local got = world:entity(want)
		CHECK(got == want)
		CHECK(world:contains(got))
		world:set(got, C, 1)
		local other = world:entity()
		CHECK(other ~= got)
		CHECK(not world:has(other, C))
		CHECK(world:get(got, C) == 1)
		CHECK((entity_index_ok(world)))
	end

	CASE("world:entity(id) of a dead index keeps the rest of the free list")
	do
		local world = jecs.world()
		local e1, e2 = world:entity(), world:entity()
		world:delete(e1)
		world:delete(e2)
		local e1_gen2 = jecs.ECS_COMBINE(ECS_ID(e1), 2)
		CHECK(world:entity(e1_gen2) == e1_gen2)
		CHECK(world:contains(e1_gen2))
		CHECK((entity_index_ok(world)))
		local next_e = world:entity()
		CHECK(ECS_ID(next_e) == ECS_ID(e2))
		CHECK(world:contains(next_e) and world:contains(e1_gen2))
		CHECK((entity_index_ok(world)))
	end

	-- POLICY pending owner decision: requesting another generation of an alive
	-- index deletes the alive one (OnRemove with delete = true) first.
	CASE("world:entity(id) while another generation is alive replaces it")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local removed = {}
		world:set(C, jecs.OnRemove, function(e, _, delete)
			table.insert(removed, { e, delete })
		end)
		local old = world:entity()
		world:set(old, C, 1)
		local newer = jecs.ECS_GENERATION_INC(old)
		CHECK(world:entity(newer) == newer)
		CHECK(#removed == 1 and removed[1][1] == old and removed[1][2] == true)
		CHECK(not world:contains(old))
		CHECK(world:contains(newer))
		CHECK(not world:has(newer, C))
		CHECK((entity_index_ok(world)))
	end

	CASE("exists() is false for a freed index and ignores the generation")
	do
		local world = jecs.world()
		local e = world:entity()
		CHECK(world:exists(e))
		world:delete(e)
		CHECK(not world:exists(e))
		local e2 = world:entity() -- same index, next generation
		CHECK(world:exists(e2))
		CHECK(world:exists(e))
		CHECK(not world:exists(entity_id(999999)))
		world:range(5000)
		CHECK(not world:exists(entity_id(4000)))
	end

	CASE("jecs.new_low_id returns an unused id below 257 and shares world:component()'s counter")
	do
		local world = jecs.world()
		local C1 = world:component()
		local new_low_id = jecs.new_low_id :: (World) -> jecs.Entity
		local low = new_low_id(world)
		CHECK(raw_id(low) <= 256 and raw_id(low) > raw_id(C1))
		CHECK(world:contains(low))
		CHECK(not world:has(low, jecs.Component))
		local C2 = world:component()
		CHECK(raw_id(C2) > raw_id(low) and raw_id(C2) <= 256)
		CHECK(world.max_component_id == raw_id(C2))
		local ok = true
		while ok do
			ok = pcall(world.component, world)
		end
		local fallback = new_low_id(world)
		CHECK(raw_id(fallback) > 256 and world:contains(fallback))
	end

	CASE("clear removes every component but keeps the entity alive")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<string>
		local T = world:entity()
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, "b")
		world:add(e, T)
		world:clear(e)
		CHECK(world:contains(e))
		CHECK(not world:has(e, A))
		CHECK(not world:has(e, B))
		CHECK(not world:has(e, T))
		CHECK(world:get(e, A) == nil)
	end
end)

--------------------------------------------------------------------------------
TEST("world:range()", function()
	CASE("ids start after range_begin")
	do
		local world = jecs.world()
		world:range(1000, 2000)
		CHECK(raw_id(world:entity()) == 1001)
	end

	CASE("range_end is exclusive and enforced")
	do
		local world = jecs.world()
		world:range(1000, 1010)
		local made = 0
		for _ = 1, 8 do
			world:entity()
			made += 1
		end
		CHECK(made == 8) -- 1001..1008
		world:entity() -- 1009
		CHECK_EXPECT_ERR(function()
			world:entity() -- 1010 == range_end
		end)
	end

	CASE("range() after entities exist does not make reserved ids alive")
	do
		local world = jecs.world()
		local b = world:entity()
		world:range(1000)
		CHECK((entity_index_ok(world)))
		world:delete(b)
		CHECK(not world:contains(entity_id(1000)))
		CHECK(not world:contains(entity_id(500)))
		CHECK((entity_index_ok(world)))
		CHECK(raw_id(world:entity()) == 1001)
		CHECK(raw_id(world:entity(500)) == 500 and world:contains(entity_id(500)))
		CHECK((entity_index_ok(world)))
	end

	CASE("recycled ids from outside the range are not handed out by entity()")
	do
		local world = jecs.world()
		local early = world:entity()
		world:range(1000, 2000)
		world:delete(early)
		local e = world:entity()
		CHECK(ECS_ID(e) > 1000 and ECS_ID(e) < 2000)
		-- in-range ids are still recycled
		world:delete(e)
		local e2 = world:entity()
		CHECK(ECS_ID(e2) == ECS_ID(e))
		-- and the parked out-of-range id can still be created explicitly
		local early2 = jecs.ECS_GENERATION_INC(early)
		CHECK(world:entity(early2) == early2 and world:contains(early2))
		CHECK((entity_index_ok(world)))
	end

	CASE("explicit ids inside the reserved prefix still work")
	do
		local world = jecs.world()
		world:range(1000)
		local e = world:entity(500)
		CHECK(raw_id(e) == 500)
		CHECK(world:contains(entity_id(500)))
	end
end)

--------------------------------------------------------------------------------
TEST("components and tags", function()
	CASE("world:component() ids live in the low range and are marked Component")
	do
		local world = jecs.world()
		local C = world:component()
		CHECK(raw_id(C) <= 256)
		CHECK(world:has(C, jecs.Component))
		CHECK(not jecs.is_tag(world, C))
	end

	CASE("plain entities used as ids are tags")
	do
		local world = jecs.world()
		local T = world:entity()
		CHECK(jecs.is_tag(world, T))
		local e = world:entity()
		world:add(e, T)
		CHECK(world:has(e, T))
		CHECK(world:get(e, T) == nil)
	end

	CASE("component() errors after the 256 low-id budget")
	do
		local world = jecs.world()
		local ok = true
		while ok do
			ok = pcall(world.component, world)
		end
		CHECK(world.max_component_id == 256)
		CHECK_EXPECT_ERR(function() world:component() end)
	end

	CASE("set then get returns the value, overwrite replaces it")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<{ n: number }>
		local e = world:entity()
		local v1 = { n = 1 }
		world:set(e, C, v1)
		CHECK(world:get(e, C) == v1)
		local v2 = { n = 2 }
		world:set(e, C, v2)
		CHECK(world:get(e, C) == v2)
	end

	CASE("falsy values are stored")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<boolean>
		local N = world:component() :: Entity<number>
		local e = world:entity()
		world:set(e, C, false)
		world:set(e, N, 0)
		CHECK(world:has(e, C))
		CHECK(world:get(e, C) == false)
		CHECK(world:get(e, N) == 0)
	end

	CASE("add without data then set fills the column")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local e = world:entity()
		world:add(e, C)
		CHECK(world:has(e, C))
		CHECK(world:get(e, C) == nil)
		world:set(e, C, 3)
		CHECK(world:get(e, C) == 3)
	end

	CASE("add is idempotent")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local e = world:entity()
		world:set(e, C, 10)
		world:add(e, C)
		CHECK(world:get(e, C) == 10)
	end

	CASE("get and has accept up to four ids")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local C = world:component() :: Entity<number>
		local D = world:component() :: Entity<number>
		local E = world:component() :: Entity<number>
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, 2)
		world:set(e, C, 3)
		world:set(e, D, 4)
		local a, b, c, d = world:get(e, A, B, C, D)
		CHECK(a == 1 and b == 2 and c == 3 and d == 4)
		CHECK(world:has(e, A, B, C, D))
		CHECK_EXPECT_ERR(function()
			(world.get :: any)(world, e, A, B, C, D, E)
		end)
		CHECK_EXPECT_ERR(function()
			(world.has :: any)(world, e, A, B, C, D, E)
		end)
		world:remove(e, C)
		CHECK(not world:has(e, A, B, C, D))
		local _, _, c2 = world:get(e, A, B, C)
		CHECK(c2 == nil)
	end

	CASE("remove of a missing component is a no-op")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local e = world:entity()
		world:set(e, A, 1)
		world:remove(e, B)
		CHECK(world:get(e, A) == 1)
	end

	CASE("removing one component keeps the others' values")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local C = world:component() :: Entity<number>
		local entities = {}
		for i = 1, 20 do
			local e = world:entity()
			world:set(e, A, i)
			world:set(e, B, i * 10)
			world:set(e, C, i * 100)
			entities[i] = e
		end
		-- removing from the middle swaps rows; every survivor must keep its data
		for i = 1, 20, 3 do
			world:remove(entities[i], B)
		end
		for i, e in entities do
			CHECK(world:get(e, A) == i)
			CHECK(world:get(e, C) == i * 100)
			CHECK(world:get(e, B) == (if (i - 1) % 3 == 0 then nil else i * 10))
		end
	end

	-- Moves reuse a cached column plan per (source, destination) archetype.
	CASE("moves keep every value across alternating destinations and recreated archetypes")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local C = world:component() :: Entity<number>
		local T = world:entity()
		local es = {}
		for i = 1, 30 do
			local e = world:entity()
			world:set(e, A, i)
			world:add(e, T)
			world:set(e, B, i * 10)
			es[i] = e
		end
		-- from [A, B, T] to two different archetypes, interleaved, rows swapping
		for i = 1, 30 do
			if i % 2 == 0 then
				world:set(es[i], C, -i)
			else
				world:remove(es[i], B)
			end
		end
		for i, e in es do
			CHECK(world:get(e, A) == i and world:has(e, T))
			if i % 2 == 0 then
				CHECK(world:get(e, B) == i * 10 and world:get(e, C) == -i)
			else
				CHECK(world:get(e, B) == nil and not world:has(e, C))
			end
		end

		-- the source survives while its destination is destroyed and rebuilt
		local keeper = world:entity()
		world:set(keeper, A, 0)
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, 2) -- [A] -> [A, B]
		for _, x in es do
			world:delete(x)
		end
		world:delete(e)
		world:cleanup() -- destroys [A, B] (and the others)
		local e2 = world:entity()
		world:set(e2, A, 5)
		world:set(e2, B, 6) -- [A] -> the rebuilt [A, B]
		CHECK(world:get(e2, A) == 5 and world:get(e2, B) == 6)
		CHECK(same_set(query_entities(world:query(A, B)), { e2 }))
		CHECK(world:get(keeper, A) == 0)
		world:remove(e2, B)
		CHECK(world:get(e2, A) == 5 and not world:has(e2, B))
		CHECK(same_set(query_entities(world:query(A)), { keeper, e2 }))
	end

	CASE("singleton: component on itself")
	do
		local world = jecs.world()
		local Time = world:component() :: Entity<number>
		world:set(Time, Time, 5)
		CHECK(world:get(Time, Time) == 5)
	end

	CASE("Name component")
	do
		local world = jecs.world()
		local C = world:component()
		world:set(C, jecs.Name, "Position")
		CHECK(world:get(C, jecs.Name) == "Position")
	end
end)

--------------------------------------------------------------------------------
TEST("relationships", function()
	CASE("pair data is stored per target")
	do
		local world = jecs.world()
		local Owes = world:component() :: Entity<number>
		local alice, bob, e = world:entity(), world:entity(), world:entity()
		world:set(e, pair(Owes, alice), 10)
		world:set(e, pair(Owes, bob), 20)
		CHECK(world:get(e, pair(Owes, alice)) == 10)
		CHECK(world:get(e, pair(Owes, bob)) == 20)
		CHECK(world:has(e, pair(Owes, Wildcard)))
		CHECK(world:has(e, pair(Wildcard, alice)))
	end

	CASE("target() is 0-indexed and returns nil past the end")
	do
		local world = jecs.world()
		local Eats = world:entity()
		local a, b, e = world:entity(), world:entity(), world:entity()
		world:add(e, pair(Eats, a))
		world:add(e, pair(Eats, b))
		local t0, t1 = world:target(e, Eats, 0), world:target(e, Eats, 1)
		CHECK(same_set({ t0, t1 }, { a, b }))
		CHECK(world:target(e, Eats) == t0)
		CHECK(world:target(e, Eats, 2) == nil)
	end

	CASE("target() for missing relation or entity is nil")
	do
		local world = jecs.world()
		local Eats = world:entity()
		local e = world:entity()
		CHECK(world:target(e, Eats) == nil)
		world:delete(e)
		CHECK(world:target(e, Eats) == nil)
	end

	CASE("targets() yields every target exactly once")
	do
		local world = jecs.world()
		local Likes = world:entity()
		local e = world:entity()
		local expected = {}
		for _ = 1, 10 do
			local t = world:entity()
			world:add(e, pair(Likes, t))
			table.insert(expected, t)
		end
		CHECK(same_set(collect(targets_of_entity(world, e, Likes)), expected))
		CHECK(#collect(targets_of_entity(world, world:entity(), Likes)) == 0)
	end

	CASE("targets() returns the alive generation of a recycled target")
	do
		local world = jecs.world()
		local Likes = world:entity()
		local e = world:entity()
		local t = world:entity()
		world:add(e, pair(Likes, t))
		local got = collect(targets_of_entity(world, e, Likes))
		CHECK(#got == 1 and got[1] == t)
	end

	CASE("parent() and children()")
	do
		local world = jecs.world()
		local parent = world:entity()
		local kids = {}
		for _ = 1, 5 do
			local k = world:entity()
			world:add(k, pair(ChildOf, parent))
			table.insert(kids, k)
		end
		for _, k in kids do
			CHECK(world:parent(k) == parent)
		end
		CHECK(world:parent(parent) == nil)
		CHECK(same_set(collect(world:children(parent)), kids))
		CHECK(#collect(world:children(world:entity())) == 0)
	end

	CASE("each() yields every entity with the id")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local with_a = {}
		for i = 1, 30 do
			local e = world:entity()
			world:set(e, A, i)
			if i % 2 == 0 then
				world:set(e, B, i) -- spread over two archetypes
			end
			table.insert(with_a, e)
		end
		CHECK(same_set(collect(world:each(A)), with_a))
		CHECK(#collect(world:each(world:component())) == 0)
	end

	CASE("Exclusive relation keeps only the latest target")
	do
		local world = jecs.world()
		local Wields = world:component() :: Entity<string>
		world:add(Wields, jecs.Exclusive)
		local sword, axe, e = world:entity(), world:entity(), world:entity()
		world:set(e, pair(Wields, sword), "sword")
		world:set(e, pair(Wields, axe), "axe")
		CHECK(not world:has(e, pair(Wields, sword)))
		CHECK(world:get(e, pair(Wields, axe)) == "axe")
		CHECK(#collect(targets_of_entity(world, e, Wields)) == 1)
	end

	-- An exclusive swap edge had no reverse edge, so destroying its destination
	-- left it cached; pair ids drop the generation, so a recycled target reused
	-- the destroyed archetype.
	CASE("re-parenting to a recycled target after its archetype was destroyed")
	do
		local world = jecs.world()
		local P1, P2, keep, mover = world:entity(), world:entity(), world:entity(), world:entity()
		world:add(keep, pair(ChildOf, P1))
		world:add(mover, pair(ChildOf, P1))
		world:add(mover, pair(ChildOf, P2))
		world:delete(P2)
		local P2b = world:entity()
		CHECK(ECS_ID(P2b) == ECS_ID(P2))
		world:add(keep, pair(ChildOf, P2b))
		CHECK(world:parent(keep) == P2b)
		CHECK(same_set(query_entities(world:query(pair(ChildOf, P2b))), { keep }))
		CHECK(edges_are_live(world))
	end

	CASE("custom Exclusive relation after world:cleanup() destroyed the swap target")
	do
		local world = jecs.world()
		local R = world:entity()
		world:add(R, jecs.Exclusive)
		local a, b = world:entity(), world:entity()
		local keep, mover = world:entity(), world:entity()
		world:add(keep, pair(R, a))
		world:add(mover, pair(R, a))
		world:add(mover, pair(R, b)) -- exclusive swap edge [(R,a)] -> [(R,b)]
		world:remove(mover, pair(R, b))
		world:cleanup() -- destroys the now-empty [(R,b)]
		CHECK(edges_are_live(world))
		world:add(keep, pair(R, b))
		CHECK(world:target(keep, R) == b)
		CHECK(not world:has(keep, pair(R, a)))
		CHECK(same_set(query_entities(world:query(pair(R, b))), { keep }))
	end

	CASE("ChildOf is exclusive: re-parenting replaces the parent")
	do
		local world = jecs.world()
		local p1, p2, c = world:entity(), world:entity(), world:entity()
		world:add(c, pair(ChildOf, p1))
		world:add(c, pair(ChildOf, p2))
		CHECK(world:parent(c) == p2)
		CHECK(not world:has(c, pair(ChildOf, p1)))
	end
end)

--------------------------------------------------------------------------------
TEST("queries", function()
	CASE("yields entity then values in declared order")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<string>
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, "x")
		local n = 0
		for id, b, a in world:query(B, A) do
			n += 1
			CHECK(id == e and b == "x" and a == 1)
		end
		CHECK(n == 1)
	end

	CASE("matches across archetypes and nothing else")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local C = world:component() :: Entity<number>
		local expected = {}
		for i = 1, 40 do
			local e = world:entity()
			world:set(e, A, i)
			if i % 2 == 0 then world:set(e, B, i) end
			if i % 3 == 0 then world:set(e, C, i) end
			if i % 2 == 0 then table.insert(expected, e) end
		end
		local got = {}
		for e, a, b in world:query(A, B) do
			CHECK(a == b)
			table.insert(got, e)
		end
		CHECK(same_set(got, expected))
	end

	CASE("query over an id that no entity has yields nothing")
	do
		local world = jecs.world()
		local A = world:component()
		CHECK(#query_entities(world:query(A)) == 0)
	end

	CASE("an unused id among the terms or with() filters matches nothing")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local Unused = world:component() :: Entity<number>
		world:set(world:entity(), A, 1)
		CHECK(#query_entities(world:query(A, Unused)) == 0)
		CHECK(#query_entities(world:query(A):with(Unused)) == 0)
		CHECK(#world:query(A, Unused):archetypes() == 0)
		CHECK(#query_entities(world:query(A):without(Unused)) == 1)
		-- a cached query still picks the id up once it is used
		local cached = world:query(A, Unused):cached()
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, Unused, 2)
		CHECK(same_set(query_entities(cached), { e }))
	end

	CASE("with() filters without yielding values")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local T = world:entity()
		local e1, e2 = world:entity(), world:entity()
		world:set(e1, A, 1)
		world:set(e2, A, 2)
		world:add(e2, T)
		local got = {}
		for e, a, extra in world:query(A):with(T) :: jecs.Query<any, nil> do
			CHECK(extra == nil)
			CHECK(a == 2)
			table.insert(got, e)
		end
		CHECK(same_set(got, { e2 }))
	end

	CASE("without() excludes")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local Dead = world:entity()
		local e1, e2 = world:entity(), world:entity()
		world:set(e1, A, 1)
		world:set(e2, A, 2)
		world:add(e2, Dead)
		CHECK(same_set(query_entities(world:query(A):without(Dead)), { e1 }))
	end

	CASE("without() with several ids excludes any of them")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local X, Y = world:entity(), world:entity()
		local e1, e2, e3 = world:entity(), world:entity(), world:entity()
		world:set(e1, A, 1)
		world:set(e2, A, 2)
		world:add(e2, X)
		world:set(e3, A, 3)
		world:add(e3, Y)
		CHECK(same_set(query_entities(world:query(A):without(X, Y)), { e1 }))
	end

	CASE("query:has() agrees with iteration")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local e1, e2 = world:entity(), world:entity()
		world:set(e1, A, 1)
		world:set(e2, A, 2)
		world:set(e2, B, 2)
		local q = world:query(A):without(B)
		CHECK(q:has(e1))
		CHECK(not q:has(e2))
		world:delete(e1)
		CHECK(not q:has(e1))
	end

	CASE("wildcard pair queries")
	do
		local world = jecs.world()
		local Eats = world:entity()
		local Likes = world:entity()
		local apple = world:entity()
		local a, b, c = world:entity(), world:entity(), world:entity()
		world:add(a, pair(Eats, apple))
		world:add(b, pair(Likes, apple))
		world:add(c, pair(Eats, world:entity()))
		CHECK(same_set(query_entities(world:query(pair(Eats, Wildcard))), { a, c }))
		CHECK(same_set(query_entities(world:query(pair(Wildcard, apple))), { a, b }))
	end

	CASE("pair query yields the pair's data")
	do
		local world = jecs.world()
		local Owes = world:component() :: Entity<number>
		local bob = world:entity()
		local e = world:entity()
		world:set(e, pair(Owes, bob), 7)
		local n = 0
		for id, amount in world:query(pair(Owes, bob)) do
			n += 1
			CHECK(id == e and amount == 7)
		end
		CHECK(n == 1)
	end

	CASE("writes through the world during iteration are visible")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		for i = 1, 10 do
			world:set(world:entity(), A, i)
		end
		for e, a in world:query(A) do
			world:set(e, A, a * 2)
		end
		local sum = 0
		for _, a in world:query(A) do
			sum += a
		end
		CHECK(sum == 110)
	end

	CASE("deleting the yielded entity during iteration visits every entity once")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		for i = 1, 50 do
			world:set(world:entity(), A, i)
		end
		local seen = {}
		local visits = 0
		for e in world:query(A) do
			visits += 1
			CHECK(not seen[e])
			seen[e] = true
			world:delete(e)
		end
		CHECK(visits == 50)
		CHECK(#query_entities(world:query(A)) == 0)
	end

	-- Documented in how_to/020_queries.luau and pinned by test/tests.luau
	-- ("Should drain the iterator"): `for ... in q` drains, q:iter() restarts.
	CASE("a reused query object drains; iter() restarts it")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		for i = 1, 3 do
			world:set(world:entity(), A, i)
		end
		local q = world:query(A)
		CHECK(#query_entities(q) == 3)
		CHECK(#query_entities(q) == 0)
		CHECK(#query_entities(q:iter()) == 3)
		CHECK(#query_entities(q:iter()) == 3)
	end

	CASE("queries with more than 8 terms return every value, trailing nils included")
	do
		local world = jecs.world()
		local c = {}
		for i = 1, 9 do
			c[i] = world:component()
		end
		local Tag = world:entity()
		local X = world:component()
		local expected = {}
		for i = 1, 6 do
			local e = world:entity()
			for j = 1, 9 do
				world:set(e, c[j], i * 100 + j)
			end
			world:add(e, Tag)
			if i % 2 == 0 then
				world:set(e, X, i) -- second archetype
			end
			expected[e] = i
		end
		local function count(...)
			return select("#", ...)
		end
		local q = world:query(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], Tag)
		local seen = 0
		for e, v1, v2, v3, v4, v5, v6, v7, v8, v9, tag in q :: jecs.Query<...any> do
			seen += 1
			local i = expected[e]
			CHECK(v1 == i * 100 + 1 and v8 == i * 100 + 8 and v9 == i * 100 + 9 and tag == nil)
		end
		CHECK(seen == 6)
		local it = world:query(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], Tag):iter()
		CHECK(count(it()) == 11)
		local cached = world:query(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], Tag):cached()
		seen = 0
		for e, v1, v2, v3, v4, v5, v6, v7, v8, v9, tag in cached :: jecs.Cached_Query<...any> do
			seen += 1
			local i = expected[e]
			CHECK(v1 == i * 100 + 1 and v9 == i * 100 + 9 and tag == nil)
		end
		CHECK(seen == 6)
		CHECK(count(cached:iter()()) == 11)
	end

	CASE("archetypes() lists only matching archetypes")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local e1, e2 = world:entity(), world:entity()
		world:set(e1, A, 1)
		world:set(e2, A, 1)
		world:set(e2, B, 1)
		local archetypes = world:query(A):archetypes()
		CHECK(#archetypes == 2)
		for _, archetype in archetypes do
			CHECK(archetype.columns_map[A] ~= nil)
		end
	end
end)

--------------------------------------------------------------------------------
TEST("cached queries", function()
	CASE("cached query matches the uncached result")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		for i = 1, 20 do
			local e = world:entity()
			world:set(e, A, i)
			if i % 2 == 0 then world:set(e, B, i) end
		end
		local q = world:query(A):without(B)
		CHECK(same_set(query_entities(q:cached()), query_entities(world:query(A):without(B))))
	end

	CASE("picks up archetypes created after caching")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local cached = world:query(A):cached()
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, 2) -- brand-new archetype [A, B]
		CHECK(same_set(query_entities(cached), { e }))
	end

	CASE("survives archetype destruction via cleanup()")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local cached = world:query(A):cached()
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, 1)
		world:remove(e, B)
		world:cleanup() -- destroys the now-empty [A, B]
		CHECK(same_set(query_entities(cached), { e }))
	end

	CASE("can be iterated repeatedly")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		world:set(world:entity(), A, 1)
		local cached = world:query(A):cached()
		CHECK(#query_entities(cached) == 1)
		CHECK(#query_entities(cached) == 1)
	end

	CASE("has() on a cached query")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local e1, e2 = world:entity(), world:entity()
		world:set(e1, A, 1)
		local cached = world:query(A):cached()
		CHECK(cached:has(e1))
		CHECK(not cached:has(e2))
	end

	CASE("archetypes_map shrinks back when matching archetypes are destroyed")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local q = world:query(A):cached()
		for _ = 1, 200 do
			local T = world:entity()
			local e = world:entity()
			world:set(e, A, 1)
			world:add(e, T)
			world:delete(e)
			world:delete(T)
			world:cleanup()
		end
		local archetypes = q:archetypes()
		local entries = 0
		for id, i in q.archetypes_map do
			entries += 1
			CHECK(archetypes[i] ~= nil and archetypes[i].id == id)
		end
		CHECK(entries == #archetypes)
		CHECK(entries <= 1)
	end

	CASE("destroying an archetype during a pass does not skip the others")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local C = world:component() :: Entity<number>
		local P1, P2, P3 = world:entity(), world:entity(), world:entity()
		local e1, e2, e3 = world:entity(), world:entity(), world:entity()
		-- A goes last so exactly three archetypes match the query
		world:add(e1, pair(ChildOf, P1))
		world:set(e1, A, 1)
		world:add(e2, pair(ChildOf, P2))
		world:set(e2, B, 2)
		world:set(e2, A, 2)
		world:add(e3, pair(ChildOf, P3))
		world:set(e3, C, 3)
		world:set(e3, A, 3)
		local q = world:query(A):cached()
		CHECK(#q:archetypes() == 3)
		local seen: { [jecs.Entity]: number } = {}
		local first = true
		for e in q do
			seen[e] = (seen[e] or 0) + 1
			if first then
				first = false
				-- destroys the archetype being visited
				world:delete(world:parent(e) :: any)
			end
		end
		local visited = 0
		for _, e in { e1, e2, e3 } do
			if world:contains(e) then
				CHECK(seen[e] == 1)
			end
			if seen[e] then
				visited += 1
			end
		end
		CHECK(visited == 3)
		CHECK(#query_entities(q) == 2)
	end

	CASE("cached query with only with() terms yields entities only")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local e = world:entity()
		world:set(e, A, 5)
		local q = world:query():with(A):cached()
		local n = 0
		for id, value in q do
			n += 1
			CHECK(id == e and value == nil)
		end
		CHECK(n == 1)
		-- and it still tracks new archetypes
		local B = world:component() :: Entity<number>
		local e2 = world:entity()
		world:set(e2, A, 1)
		world:set(e2, B, 1)
		CHECK(same_set(query_entities(q), { e, e2 }))
	end

	CASE("cached query without any term matches nothing and does not error")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		world:set(world:entity(), A, 1)
		local q = world:query():cached()
		CHECK(#query_entities(q) == 0)
		CHECK(#query_entities(world:query()) == 0)
		q:fini()
	end

	CASE("fini() stops tracking new archetypes without erroring")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local cached = world:query(A):cached()
		cached:fini()
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, 1)
		CHECK(true)
	end
end)

--------------------------------------------------------------------------------
TEST("component hooks", function()
	CASE("OnAdd fires once on first set, with the value")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local calls = {}
		world:set(C, jecs.OnAdd, function(e, id, v)
			table.insert(calls, { e, id, v })
		end)
		local e = world:entity()
		world:set(e, C, 5)
		world:set(e, C, 6)
		CHECK(#calls == 1)
		CHECK(calls[1][1] == e and calls[1][2] == C and calls[1][3] == 5)
	end

	CASE("OnChange fires only when the entity already had the component")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local values = {}
		world:set(C, jecs.OnChange, function(_, _, v)
			table.insert(values, v)
		end)
		local e = world:entity()
		world:set(e, C, 1)
		world:set(e, C, 2)
		world:set(e, C, 3)
		CHECK(#values == 2 and values[1] == 2 and values[2] == 3)
	end

	CASE("OnRemove: delete flag distinguishes remove from delete")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local flags = {}
		world:set(C, jecs.OnRemove, function(_, _, delete)
			table.insert(flags, delete == true)
		end)
		local e1, e2 = world:entity(), world:entity()
		world:set(e1, C, 1)
		world:set(e2, C, 1)
		world:remove(e1, C)
		world:delete(e2)
		CHECK(#flags == 2)
		CHECK(flags[1] == false)
		CHECK(flags[2] == true)
	end

	CASE("OnRemove sees the value before it is removed")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local seen
		world:set(C, jecs.OnRemove, function(e)
			seen = world:get(e, C)
		end)
		local e = world:entity()
		world:set(e, C, 42)
		world:remove(e, C)
		CHECK(seen == 42)
	end

	CASE("OnRemove fires on clear()")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local n = 0
		world:set(C, jecs.OnRemove, function()
			n += 1
		end)
		local e = world:entity()
		world:set(e, C, 1)
		world:clear(e)
		CHECK(n == 1)
	end

	CASE("hooks fire for tags added via add()")
	do
		local world = jecs.world()
		local T = world:entity()
		local added, removed = 0, 0
		world:set(T, jecs.OnAdd, function() added += 1 end)
		world:set(T, jecs.OnRemove, function() removed += 1 end)
		local e = world:entity()
		world:add(e, T)
		world:add(e, T)
		world:remove(e, T)
		CHECK(added == 1 and removed == 1)
	end
end)

--------------------------------------------------------------------------------
TEST("signals: added / changed / removed", function()
	CASE("multiple listeners all fire")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local a, b = 0, 0
		world:added(C, function() a += 1 end)
		world:added(C, function() b += 1 end)
		world:set(world:entity(), C, 1)
		CHECK(a == 1 and b == 1)
	end

	CASE("listener registered after the component is in use still fires")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		world:set(world:entity(), C, 1)
		local got
		world:added(C, function(_, _, v) got = v end)
		world:set(world:entity(), C, 2)
		CHECK(got == 2)
	end

	CASE("disconnect stops delivery and a second disconnect errors")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local n = 0
		local disconnect = world:changed(C, function() n += 1 end)
		local e = world:entity()
		world:set(e, C, 1)
		world:set(e, C, 2)
		disconnect()
		world:set(e, C, 3)
		CHECK(n == 1)
		CHECK_EXPECT_ERR(disconnect)
	end

	CASE("existing OnAdd hook keeps firing alongside signals")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local hook, signal = 0, 0
		world:set(C, jecs.OnAdd, function() hook += 1 end)
		world:added(C, function() signal += 1 end)
		world:set(world:entity(), C, 1)
		CHECK(hook == 1 and signal == 1)
	end

	CASE("removed signal gets the delete flag")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local flags = {}
		world:removed(C, function(_, _, delete) table.insert(flags, delete == true) end)
		local e1, e2 = world:entity(), world:entity()
		world:set(e1, C, 1)
		world:set(e2, C, 1)
		world:remove(e1, C)
		world:delete(e2)
		CHECK(flags[1] == false and flags[2] == true)
	end

	-- Disconnect used to swap-remove from the array being iterated, so the
	-- listener moved into the freed slot was skipped for that dispatch.
	CASE("disconnecting one listener during dispatch still runs the others")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local calls = { a = 0, b = 0, c = 0 }
		local disconnect_a: () -> ()
		disconnect_a = world:added(C, function()
			calls.a += 1
			disconnect_a()
		end)
		world:added(C, function() calls.b += 1 end)
		world:added(C, function() calls.c += 1 end)
		world:set(world:entity(), C, 1)
		CHECK(calls.a == 1 and calls.b == 1 and calls.c == 1)
		world:set(world:entity(), C, 1)
		CHECK(calls.a == 1 and calls.b == 2 and calls.c == 2)
	end

	CASE("connecting during dispatch takes effect from the next dispatch")
	do
		local world = jecs.world()
		local C = world:component() :: Entity<number>
		local order = {}
		local connected = false
		world:changed(C, function()
			table.insert(order, "a")
			if not connected then
				connected = true
				world:changed(C, function() table.insert(order, "late") end)
			end
		end)
		world:changed(C, function() table.insert(order, "b") end)
		local e = world:entity()
		world:set(e, C, 1)
		world:set(e, C, 2)
		CHECK(#order == 2 and order[1] == "a" and order[2] == "b")
		world:set(e, C, 3)
		CHECK(#order == 5 and order[3] == "a" and order[4] == "b" and order[5] == "late")
	end

	CASE("signals connected while pair records exist still fire for the plain id")
	do
		local world = jecs.world()
		local R = world:component() :: Entity<number>
		local t = world:entity()
		local holder = world:entity()
		world:set(holder, pair(R, t), 1) -- creates the (R, *) records
		world:set(world:entity(), R, 1) -- creates the plain record of R
		local added, changed, removed = {}, {}, {}
		world:added(R, function(_, id) table.insert(added, id) end)
		world:changed(R, function(_, id) table.insert(changed, id) end)
		world:removed(R, function(_, id) table.insert(removed, id) end)
		local e = world:entity()
		world:set(e, R, 1)
		world:set(e, R, 2)
		world:remove(e, R)
		world:set(holder, pair(R, t), 2)
		CHECK(#added == 1 and added[1] == R)
		CHECK(same_set(changed, { R, pair(R, t) }))
		CHECK(#removed == 1 and removed[1] == R)
	end

	CASE("relationship signals fire for every target")
	do
		local world = jecs.world()
		local Likes = world:component() :: Entity<number>
		local targets = {}
		world:added(Likes, function(_, id) table.insert(targets, jecs.pair_second(world, id)) end)
		local a, b, e = world:entity(), world:entity(), world:entity()
		world:set(e, pair(Likes, a), 1)
		world:set(e, pair(Likes, b), 1)
		CHECK(same_set(targets, { a, b }))
	end

end)

--------------------------------------------------------------------------------
TEST("cleanup traits", function()
	CASE("default: deleting a component removes it from entities")
	do
		local world = jecs.world()
		local T = world:entity()
		local e = world:entity()
		world:add(e, T)
		world:delete(T)
		CHECK(world:contains(e))
		CHECK(not world:has(e, T))
	end

	CASE("(OnDelete, Delete) deletes holders")
	do
		local world = jecs.world()
		local T = world:entity()
		world:add(T, pair(jecs.OnDelete, jecs.Delete))
		local e, other = world:entity(), world:entity()
		world:add(e, T)
		world:delete(T)
		CHECK(not world:contains(e))
		CHECK(world:contains(other))
	end

	CASE("default: deleting a target removes the pair only")
	do
		local world = jecs.world()
		local Likes = world:entity()
		local t, e = world:entity(), world:entity()
		world:add(e, pair(Likes, t))
		world:delete(t)
		CHECK(world:contains(e))
		CHECK(not world:has(e, pair(Likes, Wildcard)))
		CHECK(world:target(e, Likes) == nil)
	end

	CASE("(OnDeleteTarget, Delete) deletes sources")
	do
		local world = jecs.world()
		local OwnedBy = world:entity()
		world:add(OwnedBy, pair(jecs.OnDeleteTarget, jecs.Delete))
		local owner = world:entity()
		local items: { jecs.Entity } = {}
		for _ = 1, 5 do
			local item = world:entity()
			world:add(item, pair(OwnedBy, owner))
			table.insert(items, item)
		end
		world:delete(owner)
		for _, item in items do
			CHECK(not world:contains(item))
		end
	end

	CASE("(OnDelete, Delete) on a relation does not delete sources when a target is deleted")
	do
		local world = jecs.world()
		local R = world:entity()
		world:add(R, pair(jecs.OnDelete, jecs.Delete))
		local target, source = world:entity(), world:entity()
		world:add(source, pair(R, target))
		world:delete(target)
		CHECK(world:contains(source))
		CHECK(not world:has(source, pair(R, Wildcard)))

		local source2 = world:entity()
		world:add(source2, pair(R, world:entity()))
		world:delete(R) -- OnDelete applies to the relation itself
		CHECK(not world:contains(source2))
	end

	CASE("(OnDeleteTarget, Delete) on a relation does not delete sources when the relation is deleted")
	do
		local world = jecs.world()
		local R = world:entity()
		world:add(R, pair(jecs.OnDeleteTarget, jecs.Delete))
		local R2 = world:entity()
		world:add(R2, pair(jecs.OnDeleteTarget, jecs.Delete))
		local target, source, source2 = world:entity(), world:entity(), world:entity()
		world:add(source, pair(R, target))
		world:add(source2, pair(R2, target))
		world:delete(R)
		CHECK(world:contains(source))
		CHECK(not world:has(source, pair(R, Wildcard)))
		world:delete(target) -- OnDeleteTarget applies when the target goes away
		CHECK(not world:contains(source2))
		CHECK(world:contains(source))
	end

	CASE("ChildOf cascades through a deep hierarchy")
	do
		local world = jecs.world()
		local root = world:entity()
		local chain = { root }
		for i = 2, 100 do
			local e = world:entity()
			world:add(e, pair(ChildOf, chain[i - 1]))
			chain[i] = e
		end
		local unrelated = world:entity()
		world:delete(root)
		for _, e in chain do
			CHECK(not world:contains(e))
		end
		CHECK(world:contains(unrelated))
	end

	-- how_to/110_hooks.luau: children's OnRemove runs before the parent's for
	-- (OnDeleteTarget, Delete) relations such as ChildOf.
	CASE("ChildOf delete: children's OnRemove runs before the parent's")
	do
		local world = jecs.world()
		local Tag = world:entity()
		local order = {}
		world:set(Tag, jecs.OnRemove, function(e)
			table.insert(order, e)
		end)
		local parent = world:entity()
		world:add(parent, Tag)
		local child = world:entity()
		world:add(child, Tag)
		world:add(child, pair(ChildOf, parent))
		world:delete(parent)
		CHECK(#order == 2)
		CHECK(order[1] == child and order[2] == parent)
	end

	CASE("children first through several levels, and children can still read the parent")
	do
		local world = jecs.world()
		local Name = world:component() :: Entity<string>
		local order = {}
		local parent_name_seen
		world:set(Name, jecs.OnRemove, function(e)
			table.insert(order, (world:get(e, Name)))
			if world:get(e, Name) == "child" then
				parent_name_seen = world:get(world:parent(e) :: any, Name)
			end
		end)
		local root = world:entity()
		world:set(root, Name, "root")
		local child = world:entity()
		world:set(child, Name, "child")
		world:add(child, pair(ChildOf, root))
		local grandchild = world:entity()
		world:set(grandchild, Name, "grandchild")
		world:add(grandchild, pair(ChildOf, child))
		world:delete(root)
		CHECK(#order == 3)
		CHECK(order[1] == "grandchild" and order[2] == "child" and order[3] == "root")
		CHECK(parent_name_seen == "root")
		CHECK((entity_index_ok(world)))
	end

	CASE("deleting an entity that refers to itself")
	do
		local world = jecs.world()
		local Time = world:component() :: Entity<number>
		world:set(Time, Time, 5) -- singleton: the component is on itself
		world:delete(Time)
		CHECK(not world:contains(Time))

		local Likes = world:entity()
		world:add(Likes, pair(jecs.OnDeleteTarget, jecs.Delete))
		local narcissus = world:entity()
		world:add(narcissus, pair(Likes, narcissus))
		local fan = world:entity()
		world:add(fan, pair(Likes, narcissus))
		world:delete(narcissus)
		CHECK(not world:contains(narcissus))
		CHECK(not world:contains(fan))
		CHECK((entity_index_ok(world)))
		CHECK(edges_are_live(world))
	end

	CASE("relationship cycles terminate and delete every member")
	do
		local world = jecs.world()
		local Likes = world:entity()
		world:add(Likes, pair(jecs.OnDeleteTarget, jecs.Delete))
		local a, b, c = world:entity(), world:entity(), world:entity()
		world:add(a, pair(Likes, b))
		world:add(b, pair(Likes, c))
		world:add(c, pair(Likes, a))
		local survivor = world:entity()
		world:delete(a)
		CHECK(not world:contains(a) and not world:contains(b) and not world:contains(c))
		CHECK(world:contains(survivor))
		CHECK((entity_index_ok(world)))
		CHECK(#world.ROOT_ARCHETYPE.entities == 0)
	end

	CASE("ChildOf cascade over a wide tree")
	do
		local world = jecs.world()
		local root = world:entity()
		local all: { jecs.Entity } = {}
		for _ = 1, 20 do
			local mid = world:entity()
			world:add(mid, pair(ChildOf, root))
			table.insert(all, mid)
			for _ = 1, 20 do
				local leaf = world:entity()
				world:add(leaf, pair(ChildOf, mid))
				table.insert(all, leaf)
			end
		end
		world:delete(root)
		local alive = 0
		for _, e in all do
			if world:contains(e) then alive += 1 end
		end
		CHECK(alive == 0)
	end

	CASE("deleting a relation removes all its pairs")
	do
		local world = jecs.world()
		local Likes = world:entity()
		local e, t1, t2 = world:entity(), world:entity(), world:entity()
		world:add(e, pair(Likes, t1))
		world:add(e, pair(Likes, t2))
		world:delete(Likes)
		CHECK(world:contains(e))
		CHECK(not world:has(e, pair(Likes, t1)))
		CHECK(not world:has(e, pair(Likes, t2)))
	end

	CASE("a recycled target id does not inherit the old pairs")
	do
		local world = jecs.world()
		local Likes = world:entity()
		local t, e = world:entity(), world:entity()
		world:add(e, pair(Likes, t))
		world:delete(t)
		local t2 = world:entity()
		CHECK(ECS_ID(t2) == ECS_ID(t))
		CHECK(not world:has(e, pair(Likes, t2)))
	end
end)

--------------------------------------------------------------------------------
TEST("bulk_insert / bulk_remove", function()
	CASE("bulk_insert on an empty entity sets every value")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<string>
		local e = world:entity()
		jecs.bulk_insert(world, e, { B, A }, { "b", 1 })
		CHECK(world:get(e, A) == 1 and world:get(e, B) == "b")
	end

	CASE("bulk_insert onto existing components adds new and overwrites old")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local C = world:component() :: Entity<number>
		local e = world:entity()
		world:set(e, A, 1)
		jecs.bulk_insert(world, e, { A, B, C }, { 10, 20, 30 })
		CHECK(world:get(e, A) == 10 and world:get(e, B) == 20 and world:get(e, C) == 30)
	end

	CASE("bulk_insert fires OnAdd for new ids and OnChange for existing ones")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local added, changed = {}, {}
		for _, c in { A, B } do
			world:set(c, jecs.OnAdd, function(_, id) table.insert(added, id) end)
			world:set(c, jecs.OnChange, function(_, id) table.insert(changed, id) end)
		end
		local e = world:entity()
		world:set(e, A, 1)
		table.clear(added)
		jecs.bulk_insert(world, e, { A, B }, { 2, 3 })
		CHECK(same_set(added, { B }))
		CHECK(same_set(changed, { A }))
	end

	CASE("bulk_insert on a stale entity is a no-op")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local e = world:entity()
		world:delete(e)
		jecs.bulk_insert(world, e, { A }, { 1 })
		CHECK(not world:has(e, A))
	end

	CASE("bulk_insert with repeated ids stores each id once (last value wins)")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local C = world:component() :: Entity<number>
		local e1, e2 = world:entity(), world:entity()
		world:set(e2, C, 0)
		for _, e in { e1, e2 } do
			jecs.bulk_insert(world, e, { A, A, B }, { 1, 2, 3 })
			CHECK(world:get(e, A) == 2 and world:get(e, B) == 3)
			CHECK(not has_duplicates(jecs.record(world, e).archetype.types))
			world:remove(e, A)
			CHECK(not world:has(e, A))
			CHECK(world:get(e, B) == 3)
		end
	end

	CASE("bulk_insert stores false and other falsy values")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<boolean>
		local B = world:component() :: Entity<number>
		local e1, e2 = world:entity(), world:entity()
		world:set(e2, B, 1)
		jecs.bulk_insert(world, e1, { A, B }, { false, 0 })
		jecs.bulk_insert(world, e2, { A }, { false })
		CHECK(world:get(e1, A) == false and world:get(e1, B) == 0)
		CHECK(world:get(e2, A) == false)
	end

	CASE("bulk_insert onto present ids stores every value before OnChange runs")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local seen = {}
		local function hook(e, id, v)
			table.insert(seen, { id, v, world:get(e, A), world:get(e, B) })
		end
		world:set(A, jecs.OnChange, hook)
		world:set(B, jecs.OnChange, hook)
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, 1)
		table.clear(seen)
		jecs.bulk_insert(world, e, { B, A }, { 20, 10 })
		-- hooks fire in ids order, after every value is stored
		CHECK(#seen == 2)
		CHECK(seen[1][1] == B and seen[1][2] == 20 and seen[1][3] == 10 and seen[1][4] == 20)
		CHECK(seen[2][1] == A and seen[2][2] == 10 and seen[2][3] == 10 and seen[2][4] == 20)
	end

	CASE("bulk_insert onto present ids keeps the archetype, skips nil values and fires no OnAdd")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local added = 0
		world:set(A, jecs.OnAdd, function() added += 1 end)
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, 2)
		local archetype = jecs.record(world, e).archetype
		added = 0
		jecs.bulk_insert(world, e, { A, B }, { nil :: any, 5 })
		CHECK(jecs.record(world, e).archetype == archetype)
		CHECK(world:get(e, A) == 1 and world:get(e, B) == 5)
		CHECK(added == 0)
		jecs.bulk_insert(world, e, {}, {})
		CHECK(jecs.record(world, e).archetype == archetype)
		local empty = world:entity()
		jecs.bulk_insert(world, empty, {}, {})
		CHECK(jecs.record(world, empty).archetype == world.ROOT_ARCHETYPE)
		CHECK(#world.ROOT_ARCHETYPE.entities == 0)
	end

	CASE("bulk_insert from a non-empty entity: values, OnAdd/OnChange order and old archetype")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local C = world:component() :: Entity<number>
		local log = {}
		for _, c in { A, B, C } do
			world:set(c, jecs.OnAdd, function(e, id, v, old)
				table.insert(log, { "add", id, v, old, world:get(e, id) })
			end)
			world:set(c, jecs.OnChange, function(e, id, v, old)
				table.insert(log, { "change", id, v, old, world:get(e, id) })
			end)
		end
		local e = world:entity()
		world:set(e, B, 1)
		local old = jecs.record(world, e).archetype
		table.clear(log)
		jecs.bulk_insert(world, e, { C, B, A }, { 30, 20, 10 })
		CHECK(#log == 3)
		CHECK(log[1][1] == "add" and log[1][2] == C and log[1][3] == 30 and log[1][4] == old and log[1][5] == 30)
		CHECK(log[2][1] == "change" and log[2][2] == B and log[2][3] == 20 and log[2][4] == old and log[2][5] == 20)
		CHECK(log[3][1] == "add" and log[3][2] == A and log[3][3] == 10 and log[3][4] == old and log[3][5] == 10)
		CHECK(world:get(e, A, B, C) == 10)
	end

	CASE("bulk_insert replaces the target of an exclusive relation")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local R = world:entity()
		world:add(R, jecs.Exclusive)
		local removed = {}
		world:set(R, jecs.OnRemove, function(_, id) table.insert(removed, id) end)
		local a, b, c = world:entity(), world:entity(), world:entity()

		local e = world:entity()
		world:add(e, pair(ChildOf, a))
		jecs.bulk_insert(world, e, { pair(ChildOf, b) }, {})
		CHECK(world:parent(e) == b)
		CHECK(not world:has(e, pair(ChildOf, a)))
		CHECK(#collect(targets_of_entity(world, e, ChildOf)) == 1)

		local e2 = world:entity()
		world:add(e2, pair(R, a))
		jecs.bulk_insert(world, e2, { pair(R, b), A }, { nil :: any, 7 })
		CHECK(#removed == 1 and removed[1] == pair(R, a))
		CHECK(world:has(e2, pair(R, b)) and not world:has(e2, pair(R, a)))
		CHECK(world:get(e2, A) == 7)

		-- two targets of one exclusive relation in one call: the later one wins
		local e3 = world:entity()
		jecs.bulk_insert(world, e3, { pair(R, a), A, pair(R, c) }, { nil :: any, 1, nil :: any })
		CHECK(world:target(e3, R) == c)
		CHECK(#collect(targets_of_entity(world, e3, R)) == 1)
		CHECK(world:get(e3, A) == 1)

		-- also for a relation no archetype uses yet (found by the fuzz test)
		local Fresh = world:entity()
		world:add(Fresh, jecs.Exclusive)
		local e4 = world:entity()
		jecs.bulk_insert(world, e4, { pair(Fresh, a), pair(Fresh, b) }, {})
		CHECK(world:target(e4, Fresh) == b)
		CHECK(#collect(targets_of_entity(world, e4, Fresh)) == 1)
	end

	CASE("bulk_remove with a repeated id removes it once and keeps the rest")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local C = world:component() :: Entity<number>
		local removed = 0
		world:set(A, jecs.OnRemove, function() removed += 1 end)
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, 2)
		world:set(e, C, 3)
		jecs.bulk_remove(world, e, { A, A })
		CHECK(not world:has(e, A))
		CHECK(world:get(e, B) == 2 and world:get(e, C) == 3)
		CHECK(removed == 1)
	end

	CASE("bulk_remove ignores wildcard pair ids")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local R, t = world:entity(), world:entity()
		local e = world:entity()
		world:set(e, A, 1)
		world:add(e, pair(R, t))
		jecs.bulk_remove(world, e, { pair(R, Wildcard), pair(Wildcard, t) })
		CHECK(world:get(e, A) == 1)
		CHECK(world:has(e, pair(R, t)))
	end

	CASE("bulk_remove fires OnRemove in ids order and can empty the entity")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local order = {}
		world:set(A, jecs.OnRemove, function(_, id) table.insert(order, id) end)
		world:set(B, jecs.OnRemove, function(_, id) table.insert(order, id) end)
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, 2)
		jecs.bulk_remove(world, e, { B, A })
		CHECK(#order == 2 and order[1] == B and order[2] == A)
		CHECK(jecs.record(world, e).archetype == world.ROOT_ARCHETYPE)
		CHECK(#world.ROOT_ARCHETYPE.entities == 0)
	end

	-- bulk_insert/bulk_remove remember their last destination per source
	-- archetype; these pin that a remembered plan is only reused when valid.
	CASE("repeated bulk calls with one ids table: hooks, values and a mutated table")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local C = world:component() :: Entity<number>
		local added = {}
		for _, c in { A, B, C } do
			world:set(c, jecs.OnAdd, function(e, id) table.insert(added, { e, id }) end)
		end
		local ids = { B, A }
		local spawned = {}
		for i = 1, 3 do
			local e = world:entity()
			jecs.bulk_insert(world, e, ids, { i * 10, i })
			spawned[i] = e
		end
		CHECK(#added == 6)
		for i, e in spawned do
			CHECK(world:get(e, A) == i and world:get(e, B) == i * 10)
			CHECK(added[i * 2 - 1][1] == e and added[i * 2 - 1][2] == B)
			CHECK(added[i * 2][1] == e and added[i * 2][2] == A)
		end
		ids[2] = C -- same table, new content
		local e = world:entity()
		jecs.bulk_insert(world, e, ids, { 1, 2 })
		CHECK(world:has(e, B, C) and not world:has(e, A))
		-- a table literal with equal content behaves the same
		local e2 = world:entity()
		jecs.bulk_insert(world, e2, { B, C }, { 3, 4 })
		CHECK(world:get(e2, B) == 3 and world:get(e2, C) == 4 and not world:has(e2, A))

		local removes = { A }
		local r1, r2 = world:entity(), world:entity()
		for _, x in { r1, r2 } do
			world:set(x, A, 1)
			world:set(x, B, 2)
		end
		jecs.bulk_remove(world, r1, removes)
		removes[1] = B
		jecs.bulk_remove(world, r2, removes)
		CHECK(not world:has(r1, A) and world:has(r1, B))
		CHECK(world:has(r2, A) and not world:has(r2, B))
	end

	CASE("a remembered bulk destination destroyed by cleanup() is rebuilt")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local ids = { A, B }
		local first = world:entity()
		jecs.bulk_insert(world, first, ids, { 1, 2 })
		world:delete(first)
		world:cleanup() -- destroys [A, B]
		local e = world:entity()
		jecs.bulk_insert(world, e, ids, { 3, 4 })
		local archetype = jecs.record(world, e).archetype
		CHECK(world.archetypes[archetype.id] == archetype)
		CHECK(world:get(e, A) == 3 and world:get(e, B) == 4)
		CHECK(same_set(query_entities(world:query(A, B)), { e }))

		jecs.bulk_remove(world, e, { B })
		local holder = world:entity()
		world:set(holder, A, 9)
		world:delete(e)
		world:delete(holder)
		world:cleanup() -- destroys [A] and [A, B]
		local e2 = world:entity()
		world:set(e2, A, 1)
		world:set(e2, B, 2)
		jecs.bulk_remove(world, e2, { B })
		archetype = jecs.record(world, e2).archetype
		CHECK(world.archetypes[archetype.id] == archetype)
		CHECK(same_set(query_entities(world:query(A)), { e2 }))
	end

	CASE("repeated exclusive bulk_insert from one archetype replaces the target every time")
	do
		local world = jecs.world()
		local R = world:entity()
		world:add(R, jecs.Exclusive)
		local removed = 0
		world:set(R, jecs.OnRemove, function() removed += 1 end)
		local a, b = world:entity(), world:entity()
		local ids = { pair(R, b) }
		for _ = 1, 3 do
			local e = world:entity()
			world:add(e, pair(R, a))
			jecs.bulk_insert(world, e, ids, {})
			CHECK(world:target(e, R) == b and #collect(targets_of_entity(world, e, R)) == 1)
		end
		CHECK(removed == 3)
	end

	CASE("bulk_remove removes only listed, present ids")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local C = world:component() :: Entity<number>
		local Missing = world:component() :: Entity<number>
		local removed = {}
		world:set(A, jecs.OnRemove, function(_, id) table.insert(removed, id) end)
		local e = world:entity()
		world:set(e, A, 1)
		world:set(e, B, 2)
		world:set(e, C, 3)
		jecs.bulk_remove(world, e, { A, C, Missing })
		CHECK(not world:has(e, A) and not world:has(e, C))
		CHECK(world:get(e, B) == 2)
		CHECK(#removed == 1 and removed[1] == A)
	end
end)

--------------------------------------------------------------------------------
TEST("world:cleanup()", function()
	CASE("drops empty archetypes and keeps live data")
	do
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local keep = world:entity()
		world:set(keep, A, 1)
		local tmp = world:entity()
		world:set(tmp, A, 1)
		world:set(tmp, B, 1)
		world:delete(tmp)
		local before = 0
		for _ in world.archetypes do before += 1 end
		world:cleanup()
		local after = 0
		for _, archetype in world.archetypes do
			after += 1
			CHECK(#archetype.entities > 0 or archetype == world.ROOT_ARCHETYPE)
		end
		CHECK(after < before)
		CHECK(world:get(keep, A) == 1)
		-- the world must still be able to rebuild what was dropped
		local again = world:entity()
		world:set(again, A, 2)
		world:set(again, B, 3)
		CHECK(world:get(again, B) == 3)
		CHECK(same_set(query_entities(world:query(A, B)), { again }))
	end
end)

--------------------------------------------------------------------------------
TEST("debug mode", function()
	-- world.delete was bound before the DEBUG block swapped in the checked
	-- version, so a top-level world:delete never ran the checks.
	CASE("forbids structural changes on the entity inside OnRemove during delete")
	do
		local world = jecs.world(true)
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local errored = false
		world:set(A, jecs.OnRemove, function(e, _, delete)
			if delete then
				errored = not pcall(world.add, world, e, B)
			end
		end)
		local e = world:entity()
		world:set(e, A, 1)
		world:delete(e)
		CHECK(errored)
	end

	CASE("the check still applies to a parent after its children were deleted")
	do
		local world = jecs.world(true)
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local errored = false
		local parent = world:entity()
		world:set(A, jecs.OnRemove, function(e, _, delete)
			if delete and e == parent then
				errored = not pcall(world.add, world, e, B)
			end
		end)
		world:set(parent, A, 1)
		local child = world:entity()
		world:set(child, A, 2)
		world:add(child, pair(ChildOf, parent))
		world:delete(parent)
		CHECK(errored)
		CHECK(not world:contains(child) and not world:contains(parent))
	end

	CASE("world:delete rejects a stale entity handle")
	do
		local world = jecs.world(true)
		local e = world:entity()
		world:delete(e)
		world:entity()
		CHECK_EXPECT_ERR(function() world:delete(e) end)
	end

	CASE("rejects traits added to an id that is already in use")
	do
		local world = jecs.world(true)
		local C = world:component() :: Entity<number>
		local R = world:entity()
		local fresh = world:component() :: Entity<number>
		world:set(world:entity(), C, 1)
		world:add(world:entity(), pair(R, world:entity()))
		CHECK_EXPECT_ERR(function() world:set(C, jecs.OnAdd, function() end) end)
		CHECK_EXPECT_ERR(function() world:set(C, jecs.OnRemove, function() end) end)
		CHECK_EXPECT_ERR(function() world:add(R, jecs.Exclusive) end)
		CHECK_EXPECT_ERR(function() world:add(R, pair(jecs.OnDelete, jecs.Delete)) end)
		CHECK_EXPECT_ERR(function() world:add(R, pair(jecs.OnDeleteTarget, jecs.Delete)) end)
		-- before first use is fine, and so are other components on the id
		world:set(fresh, jecs.OnAdd, function() end)
		world:add(fresh, pair(jecs.OnDelete, jecs.Delete))
		world:set(C, jecs.Name, "C")
		-- signals keep working on ids in use
		local n = 0
		world:added(C, function() n += 1 end)
		world:set(world:entity(), C, 1)
		CHECK(n == 1)
	end

	CASE("rejects a stale entity handle")
	do
		local world = jecs.world(true)
		local C = world:component() :: Entity<number>
		local e = world:entity()
		world:delete(e)
		world:entity() -- recycle the index so the stale generation is detectable
		CHECK_EXPECT_ERR(function() world:set(e, C, 1) end)
		CHECK_EXPECT_ERR(function() world:add(e, C) end)
		CHECK_EXPECT_ERR(function() world:remove(e, C) end)
	end

	CASE("rejects wildcard pairs in add/remove")
	do
		local world = jecs.world(true)
		local R = world:entity()
		local e = world:entity()
		CHECK_EXPECT_ERR(function() world:add(e, pair(R, Wildcard)) end)
		CHECK_EXPECT_ERR(function() world:remove(e, pair(R, Wildcard)) end)
	end

	-- ECS_ID_IS_WILDCARD read the pair offset into the relation half, so
	-- (Wildcard, X) was never detected.
	CASE("debug mode rejects (Wildcard, X) pairs")
	do
		local world = jecs.world(true)
		local R = world:entity()
		local e = world:entity()
		CHECK_EXPECT_ERR(function() world:remove(e, pair(Wildcard, R)) end)
		CHECK_EXPECT_ERR(function() world:add(e, pair(Wildcard, R)) end)
		CHECK(jecs.ECS_ID_IS_WILDCARD(raw_id(pair(Wildcard, R))))
		CHECK(jecs.ECS_ID_IS_WILDCARD(raw_id(pair(R, Wildcard))))
		CHECK(not jecs.ECS_ID_IS_WILDCARD(raw_id(pair(R, e))))
		CHECK(not jecs.ECS_ID_IS_WILDCARD(raw_id(R)))
		CHECK(jecs.ECS_ID_IS_WILDCARD(raw_id(Wildcard)))
	end

	CASE("rejects dead components and pair members")
	do
		local world = jecs.world(true)
		local R = world:entity()
		local e = world:entity()
		local dead = world:entity()
		world:delete(dead)
		CHECK_EXPECT_ERR(function() world:add(e, dead) end)
		CHECK_EXPECT_ERR(function() world:add(e, pair(R, dead)) end)
	end

end)

--------------------------------------------------------------------------------
TEST("preregistered ids (jecs.component / jecs.tag / jecs.meta)", function()
	CASE("ids declared before world creation are registered with their metadata")
	do
		jecs.ECS_META_RESET()
		local Position = jecs.component()
		local Marker = jecs.tag()
		jecs.meta(Position, jecs.Name, "Position")
		local world = jecs.world()
		CHECK(world:has(Position, jecs.Component))
		CHECK(world:get(Position, jecs.Name) == "Position")
		CHECK(world:contains(Marker))
		CHECK(jecs.is_tag(world, Marker))
		-- user components come after the preregistered ones
		CHECK(raw_id(world:component()) > raw_id(Position))
		local e = world:entity()
		world:set(e, Position, 3)
		CHECK(world:get(e, Position) == 3)
		jecs.ECS_META_RESET()
	end
end)

--------------------------------------------------------------------------------
-- Model-based fuzz: random ops on the world mirrored on a plain-table model.
TEST("model-based fuzz", function()
	for _, seed in { 1, 7, 42, 1337, 99991, 2024, 31337, 777, 123456, 8675309, 15851 } do
		CASE(`seed {seed}`)
		local next_rand = rng(seed)
		local world = jecs.world()
		local comps: { jecs.Component } = {}
		for i = 1, 5 do
			comps[i] = world:component() :: Entity<number>
		end
		local Tag = world:entity()
		local Likes = world:entity()
		local Owns = world:entity() -- exclusive relation
		world:add(Owns, jecs.Exclusive)
		comps[6] = Tag
		local A, B = comps[1], comps[2]
		local cached = world:query(A, B):without(Tag):cached()

		-- model[e] = { [id] = value | true }
		type Row = { [jecs.Id]: any }
		local model: { [jecs.Entity]: Row } = {}
		local alive: { jecs.Entity } = {}
		local dead: { jecs.Entity } = {}

		local function targets_of(m: Row, relation: jecs.Entity)
			local out = {}
			for id in m do
				if jecs.IS_PAIR(id) and jecs.pair_first(world, id) == relation then
					table.insert(out, jecs.pair_second(world, id))
				end
			end
			return out
		end

		local function model_add(e: jecs.Entity, id: jecs.Id, value: any)
			local m = model[e]
			if jecs.IS_PAIR(id) and jecs.pair_first(world, id) == Owns then
				for other in m do
					if jecs.IS_PAIR(other) and jecs.pair_first(world, other) == Owns then
						m[other] = nil
					end
				end
			end
			if value == nil then
				if m[id] == nil then
					m[id] = true
				end
			else
				m[id] = value
			end
		end

		local function check_query(q: jecs.Query<any, any> | jecs.Cached_Query<any, any>, label: string, step: number)
			local want = {}
			for _, e in alive do
				local m = model[e]
				if m[A] ~= nil and m[B] ~= nil and m[Tag] == nil then
					table.insert(want, e)
				end
			end
			local got = {}
			for e, a, b in q do
				if a ~= model[e][A] or b ~= model[e][B] then
					return false, `step {step}: {label} values wrong on {e}`
				end
				table.insert(got, e)
			end
			if not same_set(got, want) then
				return false, `step {step}: {label} mismatch ({#got} vs {#want})`
			end
			return true, ""
		end

		local function check_model(step: number)
			for _, e in alive do
				if not world:contains(e) then
					return false, `step {step}: {e} should be alive`
				end
				local m = model[e]
				for i = 1, 5 do
					local c = comps[i]
					if world:has(e, c) ~= (m[c] ~= nil) then
						return false, `step {step}: has({e}, {c}) mismatch`
					end
					if m[c] ~= nil and m[c] ~= true and world:get(e, c) ~= m[c] then
						return false, `step {step}: get({e}, {c}) = {world:get(e, c)}, want {m[c]}`
					end
				end
				if world:has(e, Tag) ~= (m[Tag] ~= nil) then
					return false, `step {step}: tag mismatch on {e}`
				end
				if not same_set(collect(targets_of_entity(world, e, Likes)), targets_of(m, Likes)) then
					return false, `step {step}: Likes targets mismatch on {e}`
				end
				local owns = targets_of(m, Owns)
				if #owns > 1 or world:target(e, Owns) ~= owns[1] then
					return false, `step {step}: Owns target mismatch on {e}`
				end
			end
			for _, e in dead do
				if world:contains(e) then
					return false, `step {step}: stale {e} still contained`
				end
			end
			local ok, msg = check_query(world:query(A, B):without(Tag), "query", step)
			if not ok then
				return ok, msg
			end
			ok, msg = check_query(cached, "cached query", step)
			if not ok then
				return ok, msg
			end
			ok, msg = entity_index_ok(world)
			if not ok then
				return false, `step {step}: entity index: {msg}`
			end
			if not edges_are_live(world) then
				return false, `step {step}: an archetype edge leads to a destroyed archetype`
			end
			if #world.ROOT_ARCHETYPE.entities ~= 0 then
				return false, `step {step}: ROOT_ARCHETYPE has rows`
			end
			return true, ""
		end

		local function random_ids(count)
			local ids: { jecs.Id }, values: { any } = {}, {}
			for k = 1, count do
				local r = next_rand(8)
				if r <= 5 then
					ids[k] = comps[r]
					values[k] = next_rand(1000)
				elseif r == 6 then
					ids[k] = Tag
				elseif r == 7 then
					ids[k] = pair(Likes, alive[next_rand(#alive)])
				else
					ids[k] = pair(Owns, alive[next_rand(#alive)])
				end
			end
			return ids, values
		end

		local ok, msg = true, ""
		for step = 1, 600 do
			local op = next_rand(13)
			if op == 1 or #alive == 0 then
				local e = world:entity()
				table.insert(alive, e)
				model[e] = {}
			elseif op == 2 then
				local i = next_rand(#alive)
				local e = alive[i]
				world:delete(e)
				alive[i] = alive[#alive]
				alive[#alive] = nil
				model[e] = nil
				table.insert(dead, e)
				-- default cleanup: (Likes, e) and (Owns, e) disappear from everyone
				for _, other in alive do
					model[other][pair(Likes, e)] = nil
					model[other][pair(Owns, e)] = nil
				end
			elseif op <= 5 then
				local e = alive[next_rand(#alive)]
				local c = comps[next_rand(5)]
				local v = next_rand(1000)
				world:set(e, c, v)
				model[e][c] = v
			elseif op == 6 then
				local e = alive[next_rand(#alive)]
				local c = comps[next_rand(6)]
				world:remove(e, c)
				model[e][c] = nil
			elseif op == 7 then
				local e = alive[next_rand(#alive)]
				world:add(e, Tag)
				model[e][Tag] = true
			elseif op == 8 then
				local e = alive[next_rand(#alive)]
				local t = alive[next_rand(#alive)]
				world:add(e, pair(Likes, t))
				model[e][pair(Likes, t)] = true
			elseif op == 9 then
				local e = alive[next_rand(#alive)]
				world:clear(e)
				model[e] = {}
			elseif op == 10 then
				local e = alive[next_rand(#alive)]
				local t = alive[next_rand(#alive)]
				world:add(e, pair(Owns, t))
				model_add(e, pair(Owns, t), nil)
			elseif op == 11 then
				local e = alive[next_rand(#alive)]
				local ids, values = random_ids(next_rand(4))
				jecs.bulk_insert(world, e, ids, values)
				for k, id in ids do
					model_add(e, id, values[k])
				end
			elseif op == 12 then
				local e = alive[next_rand(#alive)]
				local ids = random_ids(next_rand(4))
				jecs.bulk_remove(world, e, ids)
				for _, id in ids do
					model[e][id] = nil
				end
			else
				world:cleanup()
			end
			ok, msg = check_model(step)
			if not ok then
				break
			end
		end
		if not ok then
			print(`seed {seed}: {msg}`)
		end
		CHECK(ok)
	end
end)

--------------------------------------------------------------------------------
-- world:delete keeps an entity's id reserved until its relationship cleanup is
-- done, even when a hook or a cycle deletes it again.
TEST("delete: re-entrancy and self-reference", function()
	CASE("a hook deleting the parent mid-cascade does not free its id early")
	do
		local world = jecs.world()
		local parent, x, y = world:entity(), world:entity(), world:entity()
		local C = world:component()
		local reborn: jecs.Entity, grand: jecs.Entity
		world:removed(C, function()
			if not reborn then
				world:delete(parent)
				reborn = world:entity()
				grand = world:entity()
				world:add(grand, pair(ChildOf, reborn))
			end
		end)
		for _, child in { x, y } do
			world:add(child, C)
			world:add(child, pair(ChildOf, parent))
		end
		world:delete(parent)
		CHECK(not world:contains(parent) and not world:contains(x) and not world:contains(y))
		CHECK(ECS_ID(reborn) ~= ECS_ID(parent))
		CHECK(world:contains(reborn) and world:contains(grand))
		CHECK(world:has(grand, pair(ChildOf, reborn)))
		CHECK((entity_index_ok(world)))
	end

	CASE("hooks still see the target of a parent that was deleted again")
	do
		local world = jecs.world()
		local parent, x, y = world:entity(), world:entity(), world:entity()
		local C = world:component()
		local seen = {}
		world:removed(C, function()
			world:delete(parent)
		end)
		world:removed(ChildOf, function(_, id)
			table.insert(seen, jecs.pair_second(world, id))
		end)
		for _, child in { x, y } do
			world:add(child, C)
			world:add(child, pair(ChildOf, parent))
		end
		world:delete(parent)
		CHECK(#seen == 2 and seen[1] == parent and seen[2] == parent)
	end

	CASE("self pairs and self tags are removed with delete = true")
	do
		for _, make_id in {
			function(world: World, e: jecs.Entity): jecs.Id
				return pair(world:entity(), e)
			end,
			function(_: World, e: jecs.Entity): jecs.Id
				return e
			end,
		} do
			local world = jecs.world()
			local e = world:entity()
			local id = make_id(world, e)
			local calls = {}
			world:removed(if jecs.IS_PAIR(id) then jecs.pair_first(world, id) else id, function(_, removed, deleted)
				table.insert(calls, { removed, deleted })
			end)
			world:add(e, id)
			world:delete(e)
			CHECK(#calls == 1 and calls[1][1] == id and calls[1][2] == true)
			CHECK(not world:contains(e))
			CHECK((entity_index_ok(world)))
		end
	end

	CASE("relationship cycles delete each entity once")
	do
		local world = jecs.world()
		local a, b = world:entity(), world:entity()
		local C = world:component()
		local removed = 0
		world:removed(C, function()
			removed += 1
		end)
		world:add(a, C)
		world:add(b, C)
		world:add(a, pair(ChildOf, b))
		world:add(b, pair(ChildOf, a))
		world:delete(a)
		CHECK(not world:contains(a) and not world:contains(b))
		CHECK(removed == 2)
		CHECK((entity_index_ok(world)))
	end
end)

--------------------------------------------------------------------------------
-- DontFragment and IsA switch on extra work the first time a world uses them.
-- Everything that existed before must keep working afterwards.
TEST("features first used after the world is populated", function()
	local function populate()
		local world = jecs.world()
		local A = world:component() :: Entity<number>
		local B = world:component() :: Entity<number>
		local es = {}
		for i = 1, 8 do
			local e = world:entity()
			world:set(e, A, i)
			if i % 2 == 0 then
				world:set(e, B, -i)
			end
			es[i] = e
		end
		return world, A, B, es
	end

	CASE("DontFragment component: get, has, queries and delete")
	do
		local world, A, B, es = populate()
		local plain_query = world:query(A)
		local cached_query = world:query(B):cached()
		local get, has, set, add = world.get, world.has, world.set, world.add
		CHECK(#query_entities(world:query(A)) == 8)

		local S = world:component() :: Entity<number>
		local Tag = world:component()
		world:add(S, jecs.DontFragment)
		world:add(Tag, jecs.DontFragment)
		-- nothing has used them yet
		CHECK(get(world, es[1], S) == nil and not has(world, es[1], S))

		-- functions taken before the feature was used see it too
		set(world, es[1], S, 100)
		add(world, es[1], Tag)
		set(world, es[2], S, 200)
		CHECK(get(world, es[1], S) == 100 and has(world, es[1], S) and has(world, es[1], Tag))
		CHECK(not has(world, es[3], S) and get(world, es[3], S) == nil)
		local a, s, b = get(world, es[2], A, S, B)
		CHECK(a == 2 and s == 200 and b == -2)
		local s1, a1 = get(world, es[1], S, A)
		CHECK(s1 == 100 and a1 == 1)
		CHECK(has(world, es[2], A, S, B) and not has(world, es[1], A, S, B))
		CHECK(has(world, es[3], A) and get(world, es[3], A) == 3)

		CHECK(#query_entities(world:query(S)) == 2)
		CHECK(#query_entities(world:query(A, S)) == 2)
		CHECK(#query_entities(world:query(A):without(S)) == 6)
		CHECK(#query_entities(world:query(A, S):cached()) == 2)
		CHECK(#query_entities(plain_query:iter()) == 8)
		CHECK(#query_entities(cached_query) == 4)

		world:set(es[2], S, 201)
		CHECK(world:get(es[2], S) == 201)
		world:remove(es[2], S)
		CHECK(not world:has(es[2], S) and world:get(es[2], S) == nil)
		world:delete(es[1])
		CHECK(not world:contains(es[1]))
		CHECK(#query_entities(world:query(S)) == 0)
		world:add(es[3], Tag)
		world:clear(es[3])
		CHECK(not world:has(es[3], Tag) and not world:has(es[3], A))
		CHECK((entity_index_ok(world)))
	end

	CASE("DontFragment relation: pairs, wildcards and target deletion")
	do
		local world, A, _, es = populate()
		local Likes = world:component() :: Entity<number>
		world:add(Likes, jecs.DontFragment)
		local bob = world:entity()
		world:set(es[1], pair(Likes, bob), 5)
		world:set(es[2], pair(Likes, bob), 6)
		CHECK(world:get(es[1], pair(Likes, bob)) == 5)
		CHECK(world:has(es[1], pair(Likes, Wildcard)) and not world:has(es[3], pair(Likes, Wildcard)))
		CHECK(world:target(es[1], Likes) == bob)
		CHECK(#query_entities(world:query(A, pair(Likes, bob))) == 2)
		world:delete(bob)
		CHECK(not world:has(es[1], pair(Likes, Wildcard)))
		CHECK(#query_entities(world:query(A, pair(Likes, Wildcard))) == 0)
		CHECK(world:get(es[1], A) == 1)
		CHECK((entity_index_ok(world)))
	end

	CASE("IsA: inherited columns are read, and set still creates an own column")
	do
		local world, A, _, es = populate()
		local Base = world:component() :: Entity<number>
		local Derived = world:component() :: Entity<number>
		world:add(Derived, pair(jecs.IsA, Base))
		local get, has, set, add = world.get, world.has, world.set, world.add

		set(world, es[1], Derived, 10)
		CHECK(has(world, es[1], Base) and get(world, es[1], Base) == 10)
		CHECK(#query_entities(world:query(Base)) == 1)
		CHECK(#query_entities(world:query(A, Base)) == 1)

		-- the entity only inherits Base: set gives it a Base of its own
		set(world, es[1], Base, 20)
		CHECK(get(world, es[1], Base) == 20 and get(world, es[1], Derived) == 10)
		world:remove(es[1], Base)
		CHECK(get(world, es[1], Base) == 10)

		set(world, es[2], Derived, 30)
		add(world, es[2], Base)
		CHECK(get(world, es[2], Derived) == 30 and get(world, es[2], Base) == nil)
		CHECK(get(world, es[2], A) == 2 and get(world, es[3], Base) == nil)

		world:delete(es[1])
		CHECK(#query_entities(world:query(Base)) == 1)
		CHECK((entity_index_ok(world)))
	end

	CASE("cached queries made before either feature keep matching new archetypes")
	do
		local world, A, B, es = populate()
		local q = world:query(A, B):cached()
		local S = world:component()
		world:add(S, jecs.DontFragment)
		world:add(es[1], S)
		local C = world:component()
		world:set(es[1], B, 1)
		world:set(es[1], C, 1)
		CHECK(#query_entities(q) == 5)
		world:delete(C)
		world:cleanup()
		CHECK(#query_entities(q) == 5)
		q:fini()
	end
end)

return FINISH()
