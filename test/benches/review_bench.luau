--!strict
--!optimize 2
-- A/B benchmark: the untouched upstream jecs (BASELINE) against the working
-- tree's src/jecs.luau (CURRENT), loaded side by side and run alternately.
--
-- Usage (from the repo root):
--   git show 35e92ec:src/jecs.luau > test/benches/review_baseline.luau
--   luau -O2 test/benches/review_bench.luau
--   luau -O2 --codegen test/benches/review_bench.luau
-- Optional program args: -a <baseline module path relative to this file> [runs] [filter]
--
-- Every workload builds a fresh world outside the timed region, then times only
-- the operation named. Each cell is the minimum of RUNS runs (ms).

local args = { ... }
local BASELINE_PATH = args[1] or "./review_baseline"
local RUNS = tonumber(args[2]) or 9
local FILTER = args[3]

local ok, baseline = pcall(require, BASELINE_PATH)
if not ok then
	error(`could not load the baseline from {BASELINE_PATH}: run\n  git show 35e92ec:src/jecs.luau > test/benches/review_baseline.luau\n{baseline}`)
end
local current = require("../../src/jecs")

type Library = typeof(current)
local N = 2 ^ 15

local function components(world: current.World, n: number): { current.Component }
	local out = {}
	for i = 1, n do
		out[i] = world:component()
	end
	return out
end

local function entities(world: current.World, n: number): { current.Entity }
	local out = table.create(n) :: { current.Entity }
	for i = 1, n do
		out[i] = world:entity()
	end
	return out
end

-- Each workload: function(jecs) -> run, where run() returns the elapsed seconds
-- of the measured part only.
local workloads = {}
local function W(name: string, setup: (Library) -> () -> number)
	table.insert(workloads, { name = name, setup = setup })
end

W("create entity", function(jecs)
	local world = jecs.world()
	return function()
		local t = os.clock()
		for _ = 1, N do
			world:entity()
		end
		return os.clock() - t
	end
end)

W("set new x4", function(jecs)
	local world = jecs.world()
	local c = components(world, 4)
	local es = entities(world, N)
	local A, B, C, D = c[1], c[2], c[3], c[4]
	return function()
		local t = os.clock()
		for i = 1, N do
			local e = es[i]
			world:set(e, A, i)
			world:set(e, B, i)
			world:set(e, C, i)
			world:set(e, D, i)
		end
		return os.clock() - t
	end
end)

W("add new tag x4", function(jecs)
	local world = jecs.world()
	local t1, t2, t3, t4 = world:entity(), world:entity(), world:entity(), world:entity()
	local es = entities(world, N)
	return function()
		local t = os.clock()
		for i = 1, N do
			local e = es[i]
			world:add(e, t1)
			world:add(e, t2)
			world:add(e, t3)
			world:add(e, t4)
		end
		return os.clock() - t
	end
end)

local function populated(jecs: Library, ncomp: number)
	local world = jecs.world()
	local c = components(world, ncomp)
	local es = entities(world, N)
	for i = 1, N do
		local e = es[i]
		for j = 1, ncomp do
			world:set(e, c[j], i)
		end
	end
	return world, c, es
end

-- entities of one archetype moving to two different archetypes, interleaved
W("set new alternating", function(jecs)
	local world, c, es = populated(jecs, 3)
	local X, Y = world:component(), world:component()
	return function()
		local t = os.clock()
		for i = 1, N do
			world:set(es[i], if i % 2 == 0 then X else Y, i)
		end
		return os.clock() - t
	end
end)

W("set existing", function(jecs)
	local world, c, es = populated(jecs, 4)
	local A = c[1]
	return function()
		local t = os.clock()
		for i = 1, N do
			world:set(es[i], A, i + 1)
		end
		return os.clock() - t
	end
end)

W("get x1 + get x3", function(jecs)
	local world, c, es = populated(jecs, 4)
	local A, B, C = c[1], c[2], c[3]
	return function()
		local t = os.clock()
		for i = 1, N do
			local e = es[i]
			world:get(e, A)
			world:get(e, A, B, C)
		end
		return os.clock() - t
	end
end)

W("has x1 + has x3", function(jecs)
	local world, c, es = populated(jecs, 4)
	local A, B, C = c[1], c[2], c[3]
	return function()
		local t = os.clock()
		for i = 1, N do
			local e = es[i]
			world:has(e, A)
			world:has(e, A, B, C)
		end
		return os.clock() - t
	end
end)

W("remove", function(jecs)
	local world, c, es = populated(jecs, 4)
	local B = c[2]
	return function()
		local t = os.clock()
		for i = 1, N do
			world:remove(es[i], B)
		end
		return os.clock() - t
	end
end)

W("remove last comp", function(jecs)
	local world, c, es = populated(jecs, 1)
	local A = c[1]
	return function()
		local t = os.clock()
		for i = 1, N do
			world:remove(es[i], A)
		end
		return os.clock() - t
	end
end)

W("delete plain", function(jecs)
	local world, _, es = populated(jecs, 4)
	return function()
		local t = os.clock()
		for i = N, 1, -1 do
			world:delete(es[i])
		end
		return os.clock() - t
	end
end)

W("delete source w/ pair", function(jecs)
	local world, c, es = populated(jecs, 2)
	local Likes = world:entity()
	local targets = entities(world, 64)
	for i = 1, N do
		world:add(es[i], jecs.pair(Likes, targets[i % 64 + 1]))
	end
	return function()
		local t = os.clock()
		for i = N, 1, -1 do
			world:delete(es[i])
		end
		return os.clock() - t
	end
end)

W("delete targets (remove)", function(jecs)
	local world, c, es = populated(jecs, 2)
	local Likes = world:entity()
	local targets = entities(world, 1024)
	for i = 1, N do
		world:add(es[i], jecs.pair(Likes, targets[i % 1024 + 1]))
	end
	return function()
		local t = os.clock()
		for i = 1, 1024 do
			world:delete(targets[i])
		end
		return os.clock() - t
	end
end)

W("clear", function(jecs)
	local world, _, es = populated(jecs, 4)
	return function()
		local t = os.clock()
		for i = 1, N do
			world:clear(es[i])
		end
		return os.clock() - t
	end
end)

-- 10 data components spread over 8 archetypes (by 3 tags)
local function query_world(jecs: Library)
	local world = jecs.world()
	local c = components(world, 10)
	local tags = { world:entity(), world:entity(), world:entity() }
	for i = 1, N do
		local e = world:entity()
		for j = 1, 10 do
			world:set(e, c[j], i)
		end
		for k = 1, 3 do
			if bit32.btest(i, 2 ^ (k - 1)) then
				world:add(e, tags[k])
			end
		end
	end
	return world, c, tags
end

-- Uncached queries are rebuilt for every pass, as systems usually do (this
-- includes archetype matching); cached queries are built once outside the timer.
local function Q(name: string, build: (current.World, { current.Component }, { current.Entity }) -> any)
	W(name, function(jecs)
		local world, c, tags = query_world(jecs)
		local cached = string.find(name, "cached", 1, true) ~= nil
		local q = if cached then build(world, c, tags) else nil
		return function()
			local t = os.clock()
			for _ = 1, 4 do
				for _ in q or build(world, c, tags) do
				end
			end
			return os.clock() - t
		end
	end)
end

Q("query 1 term x4", function(world: current.World, c)
	return world:query(c[1])
end)
Q("query 3 terms x4", function(world: current.World, c)
	return world:query(c[1], c[2], c[3])
end)
Q("query 8 terms x4", function(world: current.World, c)
	return world:query(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8])
end)
Q("query 10 terms x4", function(world: current.World, c)
	return world:query(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10])
end)
Q("query 3 terms without x4", function(world: current.World, c, tags)
	return world:query(c[1], c[2], c[3]):without(tags[1])
end)
Q("query 3 terms with x4", function(world: current.World, c, tags)
	return world:query(c[1], c[2], c[3]):with(tags[2])
end)
Q("cached 1 term x4", function(world: current.World, c)
	return world:query(c[1]):cached()
end)
Q("cached 3 terms x4", function(world: current.World, c)
	return world:query(c[1], c[2], c[3]):cached()
end)
Q("cached 8 terms x4", function(world: current.World, c)
	return world:query(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8]):cached()
end)
Q("cached 10 terms x4", function(world: current.World, c)
	return world:query(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10]):cached()
end)
Q("cached 3 terms without x4", function(world: current.World, c, tags)
	return world:query(c[1], c[2], c[3]):without(tags[1]):cached()
end)

W("query unused comp x N/8", function(jecs)
	local world, c = query_world(jecs)
	local Unused = world:component()
	local A = c[1]
	return function()
		local t = os.clock()
		for _ = 1, N / 8 do
			for _ in world:query(A, Unused) do
			end
		end
		return os.clock() - t
	end
end)

W("exclusive re-parent", function(jecs)
	local world, c, es = populated(jecs, 2)
	local p1, p2 = world:entity(), world:entity()
	local ChildOf = jecs.ChildOf
	for i = 1, N do
		world:add(es[i], jecs.pair(ChildOf, p1))
	end
	local P1, P2 = jecs.pair(ChildOf, p1), jecs.pair(ChildOf, p2)
	return function()
		local t = os.clock()
		for i = 1, N do
			local e = es[i]
			world:add(e, P2)
			world:add(e, P1)
		end
		return os.clock() - t
	end
end)

W("add+remove pair", function(jecs)
	local world, c, es = populated(jecs, 2)
	local Likes, target = world:entity(), world:entity()
	local P = jecs.pair(Likes, target)
	return function()
		local t = os.clock()
		for i = 1, N do
			local e = es[i]
			world:add(e, P)
			world:remove(e, P)
		end
		return os.clock() - t
	end
end)

W("bulk_insert new x4", function(jecs)
	local world = jecs.world()
	local c = components(world, 4)
	local es = entities(world, N)
	local ids = { c[1], c[2], c[3], c[4] }
	local values = { 1, 2, 3, 4 }
	return function()
		local t = os.clock()
		for i = 1, N do
			jecs.bulk_insert(world, es[i], ids, values)
		end
		return os.clock() - t
	end
end)

-- a fresh ids/values table per call, as table literals at the call site produce
W("bulk_insert new x4 literal", function(jecs)
	local world = jecs.world()
	local c = components(world, 4)
	local es = entities(world, N)
	local A, B, C, D = c[1], c[2], c[3], c[4]
	return function()
		local t = os.clock()
		for i = 1, N do
			jecs.bulk_insert(world, es[i], { A, B, C, D }, { 1, 2, 3, 4 })
		end
		return os.clock() - t
	end
end)

W("bulk_insert add 2 to 2", function(jecs)
	local world, c0, es = populated(jecs, 2)
	local c = components(world, 2)
	local ids = { c0[1], c[1], c0[2], c[2] }
	local values = { 1, 2, 3, 4 }
	return function()
		local t = os.clock()
		for i = 1, N do
			jecs.bulk_insert(world, es[i], ids, values)
		end
		return os.clock() - t
	end
end)

W("bulk_insert existing x4", function(jecs)
	local world, c, es = populated(jecs, 4)
	local ids = { c[1], c[2], c[3], c[4] }
	local values = { 5, 6, 7, 8 }
	return function()
		local t = os.clock()
		for i = 1, N do
			jecs.bulk_insert(world, es[i], ids, values)
		end
		return os.clock() - t
	end
end)

W("bulk_remove 2 of 4", function(jecs)
	local world, c, es = populated(jecs, 4)
	local ids = { c[2], c[4] }
	return function()
		local t = os.clock()
		for i = 1, N do
			jecs.bulk_remove(world, es[i], ids)
		end
		return os.clock() - t
	end
end)

W("ChildOf cascade delete", function(jecs)
	local world = jecs.world()
	local A = world:component()
	local root = world:entity()
	local mids = {}
	for m = 1, 32 do
		local mid = world:entity()
		world:set(mid, A, m)
		world:add(mid, jecs.pair(jecs.ChildOf, root))
		mids[m] = mid
		for _ = 1, N / 32 - 1 do
			local leaf = world:entity()
			world:set(leaf, A, m)
			world:add(leaf, jecs.pair(jecs.ChildOf, mid))
		end
	end
	return function()
		local t = os.clock()
		world:delete(root)
		return os.clock() - t
	end
end)

--------------------------------------------------------------------------------

local function run_once(jecs, w)
	local run = w.setup(jecs)
	collectgarbage("collect")
	return run()
end

local impls = { baseline, current }

print(`N = {N}, runs = {RUNS} (min), times in ms`)
print("| workload | baseline | current | delta |")
print("|---|---:|---:|---:|")
for _, w in workloads do
	if FILTER and not string.find(w.name, FILTER, 1, true) then
		continue
	end
	local best = { math.huge, math.huge }
	for r = 1, RUNS do
		-- alternate which implementation goes first to cancel warm-up bias
		local first = if r % 2 == 1 then 1 else 2
		for k = 0, 1 do
			local idx = (first + k - 1) % 2 + 1
			local dt = run_once(impls[idx], w)
			if dt < best[idx] then
				best[idx] = dt
			end
		end
	end
	local b, c = best[1] * 1000, best[2] * 1000
	print(string.format("| %s | %.3f | %.3f | %+.1f%% |", w.name, b, c, (c / b - 1) * 100))
end

