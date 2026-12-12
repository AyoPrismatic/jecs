--!optimize 2
--!native
--!strict
--draft 4

type i53 = number
type i24 = number

type Ty = { Entity }
type ArchetypeId = number

type Column = { any }

type Map<K, V> = { [K]: V }

export type Archetype = {
	id: number,
	types: Ty,
	type: string,
	entities: { Entity },
	columns: { Column },
	columns_map: { [Component]: Column }
}

export type QueryInner = {
	compatible_archetypes: { Archetype },
	archetypes_map: { [number]: number },
	ids: { Component },
	filter_with: { Component },
	filter_without: { Component },
	next: () -> (Entity, ...any),
	-- world: World,
}

type function ecs_entity_t(ty: type)
	if ty:is("union") then
		for _, component in ty:components() do
			assert(not component:readproperty(types.singleton("__IS_PAIR")), "Expected Entity got Pair")
		end
	end
	assert(ty:readproperty(types.singleton("__T")), "Expected Entity")
	assert(not ty:readproperty(types.singleton("__IS_PAIR")), "Expected Entity got Pair")
	return ty
end

type function ecs_pair_t(first: type, second: type)
	local __T = types.singleton("__T")
	local __IS_PAIR = types.singleton("__IS_PAIR")

	local first_t = first:readproperty(__T)
	local second_t = second:readproperty(__T)

	assert(first_t and second_t, "Expected at least one Entity in pair")

	local id = types.newtable()
	local ty = if first_t:is("nil") then second_t else first_t

	id:setproperty(__T, ty)
	id:setproperty(__IS_PAIR, types.singleton(true))

	return id
end

type function ecs_id_t(first: type, second: type)
	local __T = types.singleton("__T")

	local p = ecs_pair_t(Entity(first), Entity(second))
	if second:is("nil") then
		return first
	end

	return p
end

export type Entity<T = nil> = { __T: T }
export type Id<T = any> = { __T: T }
export type Pair<First=any, Second=any> = ecs_pair_t<Entity<First>, Entity<Second>>
export type Component<T=any> = { __T: T }
export type Id2<First, Second=nil> = ecs_id_t<First, Second>

export type Item<T...> = (self: Query<T...>) -> (Entity, T...)
export type Iter<T...> = (query: Query<T...>) -> () -> (Entity, T...)
export type Cached_Query_Iter<T...> = (query: Cached_Query<T...>) -> () -> (Entity, T...)

type TypePack<T...> = (T...) -> never

export type Cached_Query<T...> = typeof(setmetatable(
	{} :: {
		iter: Cached_Query_Iter<T...>,
		archetypes: (Cached_Query<T...>, override: boolean?) -> { Archetype },
		has: (Cached_Query<T...>, Entity) -> boolean,
		fini: (Cached_Query<T...>) -> (),

		ids: { Id<any> },
		filter_with: { Id<any> }?,
		filter_without: { Id<any> }?,
		archetypes_map: { [number]: number },
		-- world: World
	},
	{} :: {
		__iter: Cached_Query_Iter<T...>,
	})
)

export type Query<T...> = typeof(setmetatable(
	{} :: {
		iter: Iter<T...>,
		with: ((Query<T...>, ...Component) -> Query<T...>),
		without: ((Query<T...>, ...Component) -> Query<T...>),
		archetypes: (Query<T...>) -> { Archetype },
		cached: (Query<T...>) -> Cached_Query<T...>,
		has: (Query<T...>, Entity) -> boolean,
		ids: { Id<any> },
		filter_with: { Id<any> }?,
		filter_without: { Id<any> }?,
		-- world: World
	},
	{} :: {
		__iter: Iter<T...>,
	}
))

type QueryArm<T...> = () -> ()

export type Observer = {
	callback: (archetype: Archetype) -> (),
	query: QueryInner,
}

type query = {
	compatible_archetypes: { archetype },
	ids: { i53 },
	filter_with: { i53 },
	filter_without: { i53 },
	next: () -> (i53, ...any),
	world: world,
}

export type observer = {
	callback: (archetype: archetype) -> (),
	query: query,
}

type archetype = {
	id: number,
	types: { i53 },
	type: string,
	entities: { i53 },
	columns: { Column },
	columns_map: { [i53]: Column }
}

type componentrecord = {
	component: i53,
	records: { [number]: number },
	counts: { [i53]: number },
	flags: number,
	size: number,
	cache: { number },

	on_add: ((entity: i53, id: i53, value: any, oldarchetype: archetype) -> ())?,
	on_change: ((entity: i53, id: i53, value: any, oldarchetype: archetype) -> ())?,
	on_remove: ((entity: i53, id: i53, delete: boolean?) -> ())?,

	wildcard_pairs: { [number]: componentrecord },
}
type record = {
	archetype: archetype,
	row: number,
	dense: i24,
	-- set once this index got a component record (as an id or pair half);
	-- world_delete skips the relationship cleanup lookups while it is unset
	used_as_id: true?,
}
type entityindex = {
	dense_array: Map<number, i53>,
	sparse_array: Map<i24, record>,
	alive_count: number,
	max_id: number,
	range_begin: number?,
	range_end: number?,
	-- an id with no sparse record yet got a component record, so world_delete
	-- cannot trust a missing used_as_id flag
	used_as_id_unindexed: true?,
}
type world = {
	archetype_edges: Map<i53, Map<i53, archetype>>,
	-- destination archetype id -> { source archetype -> id } for exclusive edges
	archetype_edges_exclusive_in: Map<i53, Map<archetype, i53>>,
	archetype_index: { [string]: archetype },
	archetypes: { [i53]: archetype },
	component_index: Map<i53, componentrecord>,
	entity_index: entityindex,
	ROOT_ARCHETYPE: archetype,

	max_component_id: number,
	max_archetype_id: number,

	observable: Map<i53, Map<i53, { Observer }>>,

	range: (self: world, range_begin: number, range_end: number?) -> (),
	entity: (self: world, id: i53?) -> i53,
	component: (self: world) -> i53,
	target: (self: world, id: i53, relation: i53, index: number?) -> i53?,
	targets: (self: world, id: i53, relation: i53) -> () -> i53?,
	delete: (self: world, id: i53) -> (),
	add: (self: world, id: i53, component: i53) -> (),
	set: (self: world, id: i53, component: i53, data: any) -> (),
	cleanup: (self: world) -> (),
	clear: (self: world, entity: i53) -> (),
	remove: (self: world, id: i53, component: i53) -> (),
	get: (world, ...i53) -> (),
	has: (world, ...i53) -> boolean,
	parent: (self: world, entity: i53) -> i53?,
	contains: (self: world, entity: i53) -> boolean,
	exists: (self: world, entity: i53) -> boolean,
	each: (self: world, id: i53) -> () -> i53,
	children: (self: world, id: i53) -> () -> i53,
	query: (world, ...i53) -> Query<...any>,

	added: (world, i53, (e: i53, id: i53, value: any?) -> ()) -> () -> (),
	changed: (world, i53, (e: i53, id: i53, value: any?) -> ()) -> () -> (),
	removed: (world, i53, (e: i53, id: i53, delete: boolean?) -> ()) -> () -> (),
}

export type World = {
	archetype_edges: Map<number, Map<Entity, Archetype>>,
	archetype_index: { [string]: Archetype },
	archetypes: Archetypes,
	component_index: ComponentIndex,
	entity_index: EntityIndex,
	ROOT_ARCHETYPE: Archetype,

	max_component_id: number,
	max_archetype_id: number,

	observable: Map<Component, Map<Component, { Observer }>>,

	added: <T>(World, Component<T>, (e: Entity, id: Id<T>, value: T, oldarchetype: Archetype) -> ()) -> () -> (),
	removed: <T>(World, Component<T>, (e: Entity, id: Id<T>, delete: boolean?) -> ()) -> () -> (),
	changed: <T>(World, Component<T>, (e: Entity, id: Id<T>, value: T, oldarchetype: Archetype) -> ()) -> () -> (),

	--- Enforce a check on entities to be created within desired range
	range: (self: World, range_begin: number, range_end: number?) -> (),

	--- Creates a new entity
	entity:
			& ((self: World) -> Entity<nil>)
			& ((self: World, id: Entity) -> Entity)
			& ((self: World, id: number) -> Entity)
			& (<T>(self: World, id: Component<T>) -> Component<T>),
	--- Creates a new entity located in the first 256 ids.
	--- These should be used for static components for fast access.
	component: <T>(self: World) -> Entity<T>,

	--- Gets the target of an relationship. For example, when a user calls
	--- `world:target(id, ChildOf(parent), 0)`, you will obtain the parent entity.
	target: <T, a>(
		self: World,
		id: Entity<T> | number,
		relation: ecs_entity_t<Component>,
		index: number?
	) -> Entity<unknown>?,

	-- Gets an iterator for all targets of a relationship.
	-- Returns an empty iterator if no matches are found.
	targets: <T>(
		self: World,
		id: Entity<T> | number,
		relation: ecs_entity_t<Component>
	) -> () -> Id,

	--- Deletes an entity and all it's related components and relationships.
	delete: <T>(self: World, id: Entity<T>) -> (),

	--- Adds a component to the entity with no value
	add: <a>(
		self: World,
		id: ecs_entity_t<Entity<any>>,
		component: Component<a>
	) -> (),

	--- Assigns a value to a component on the given entity
	set: <T, a>(self: World, id: Entity<T>, component: Component<a>, data: a) -> (),

	cleanup: (self: World) -> (),

	-- Removes all components from the entity
	clear: (self: World, entity: Entity) -> (),
	--- Removes a component from the given entity
	remove: <T, a>(self: World, id: Entity<T>, component: Component<a>) -> (),
	--- Retrieves the value of up to 4 components. These values may be nil.
	get: & (<T, a>(World, Entity<T> | number, Component<a>) -> a?)
		& (<T, a, b>(World, Entity<T> | number, Component<a>, Component<b>) -> (a?, b?))
		& (<T, a, b, c>(World, Entity<T> | number, Component<a>, Component<b>, Component<c>) -> (a?, b?, c?))
		& (<T, a, b, c, d>(World, Entity<T> | number, Component<a>, Component<b>, Component<c>, Component<d>) -> (a?, b?, c?, d?)),

	--- Returns whether the entity has the ID.
	has: (<T, a>(World, Entity<T>, Component<a>) -> boolean)
		& (<T, a, b>(World, Entity<T>, Component<a>, Component<b>) -> boolean)
		& (<T, a, b, c>(World, Entity<T>, Component<a>, Component<b>, Component<c>) -> boolean)
		& <T, a, b, c, d>(World, Entity<T>, Component<a>, Component<b>, Component<c>, Component<d>) -> boolean,

	--- Get parent (target of ChildOf relationship) for entity. If there is no ChildOf relationship pair, it will return nil.
	parent: <T>(self: World, entity: Entity<T>) -> Entity?,

	--- Checks if the world contains the given entity
	contains: <T>(self: World, entity: Entity<T>) -> boolean,

	--- Checks if the entity exists
	exists: <T>(self: World, entity: Entity<T>) -> boolean,

	each: <T>(self: World, id: Id<T>) -> () -> Entity,

	children: <T>(self: World, id: Id<T>) -> () -> Entity,

	--- Searches the world for entities that match a given query
	query: ((World) -> Query<nil>)
		& (<A>(World, Component<A>) -> Query<A>)
		& (<A, B>(World, Component<A>, Component<B>) -> Query<A, B>)
		& (<A, B, C>(World, Component<A>, Component<B>, Component<C>) -> Query<A, B, C>)
		& (<A, B, C, D>(World, Component<A>, Component<B>, Component<C>, Component<D>) -> Query<A, B, C, D>)
		& (<A, B, C, D, E>(World, Component<A>, Component<B>, Component<C>, Component<D>, Component<E>) -> Query<A, B, C, D, E>)
		& (<A, B, C, D, E, F>(World, Component<A>, Component<B>, Component<C>, Component<D>, Component<E>, Component<F>) -> Query<A, B, C, D, E, F>)
		& (<A, B, C, D, E, F, G>(
			World,
			Component<A>,
			Component<B>,
			Component<C>,
			Component<D>,
			Component<E>,
			Component<F>,
			Component<G>
		) -> Query<A, B, C, D, E, F, G>)
		& (<A, B, C, D, E, F, G, H>(
			World,
			Component<A>,
			Component<B>,
			Component<C>,
			Component<D>,
			Component<E>,
			Component<F>,
			Component<G>,
			Component<H>,
			...Component<any>
		) -> Query<A, B, C, D, E, F, G, H>),
}

export type Record = {
	archetype: Archetype,
	row: number,
	dense: i24,
}
export type ComponentRecord = {
	records: { [i24]: number },
	counts: { [i24]: number },
	flags: number,
	size: number,

	on_add: (<T>(entity: Entity, id: Entity<T>, value: T, oldarchetype: Archetype) -> ())?,
	on_change: (<T>(entity: Entity, id: Entity<T>, value: T, oldArchetype: Archetype) -> ())?,
	on_remove: ((entity: Entity, id: Entity) -> ())?,
}
export type ComponentIndex = Map<Component, ComponentRecord>
export type Archetypes = { [i24]: Archetype }

export type EntityIndex = {
	dense_array: Map<number, Entity>,
	sparse_array: Map<i24, Record>,
	alive_count: number,
	max_id: number,
	range_begin: number?,
	range_end: number?,
}

-- stylua: ignore start

local ECS_ENTITY_MASK =       bit32.lshift(1, 24)
local ECS_GENERATION_MASK =   bit32.lshift(1, 16)
local ECS_PAIR_OFFSET = 	                 2^48

local ECS_ID_DELETE =                 	   0b0001
local ECS_ID_IS_TAG =                 	   0b0010
local ECS_ID_IS_EXCLUSIVE =                0b0100
-- (OnDeleteTarget, Delete) on a pair's relation; ECS_ID_DELETE is (OnDelete, Delete).
local ECS_ID_DELETE_TARGET =               0b1000
local ECS_ID_MASK =                   	   0b0000

local HI_COMPONENT_ID =                       256
local EcsOnAdd =             HI_COMPONENT_ID +  1
local EcsOnRemove =          HI_COMPONENT_ID +  2
local EcsOnChange =          HI_COMPONENT_ID +  3
local EcsWildcard =          HI_COMPONENT_ID +  4
local EcsChildOf =           HI_COMPONENT_ID +  5
local EcsComponent =         HI_COMPONENT_ID +  6
local EcsOnDelete =          HI_COMPONENT_ID +  7
local EcsOnDeleteTarget =    HI_COMPONENT_ID +  8
local EcsDelete =            HI_COMPONENT_ID +  9
local EcsRemove =            HI_COMPONENT_ID + 10
local EcsName =              HI_COMPONENT_ID + 11
local EcsOnArchetypeCreate = HI_COMPONENT_ID + 12
local EcsOnArchetypeDelete = HI_COMPONENT_ID + 13
local EcsExclusive =         HI_COMPONENT_ID + 14
local EcsRest =              HI_COMPONENT_ID + 15

local NULL_ARRAY = table.freeze({}) :: Column
local NULL = newproxy(false)

local ECS_INTERNAL_ERROR_INVALID_ENTITIES = [[
	You tried passing a pair that has invalid entities that are either unalive
	or non-existing entities. You can enable DEBUG mode by passing in true to
	jecs.world(true) and try doing it again in order to get better assertions so
	that you can understand what went wrong.
]]

local function ecs_assert(condition, msg: string?)
	if not condition then
		error(msg)
	end
end

local ecs_metadata: Map<i53, Map<i53, any>> = {}
local ecs_max_component_id = 0
local ecs_max_tag_id = EcsRest

local function ECS_COMPONENT()
	ecs_max_component_id += 1
	if ecs_max_component_id > HI_COMPONENT_ID then
		error("Too many components")
	end
	return ecs_max_component_id
end

local function ECS_TAG()
	ecs_max_tag_id += 1
	return ecs_max_tag_id
end

local function ECS_META(id: i53, ty: i53, value: any?)
	local bundle = ecs_metadata[id]
	if bundle == nil then
		bundle = {} :: Map<i53, any>
		ecs_metadata[id] = bundle
	end
	bundle[ty] = if value == nil then NULL else value
end

local function ECS_META_RESET()
	ecs_metadata = {}
	ecs_max_component_id = 0
	ecs_max_tag_id = EcsRest
end

local function ECS_COMBINE(id: number, generation: number): i53
	return id + (generation * ECS_ENTITY_MASK)
end

local function ECS_IS_PAIR(e: number): boolean
	return e > ECS_PAIR_OFFSET
end

local function ECS_GENERATION_INC(e: i53): i53
	if e > ECS_ENTITY_MASK then
		local id = e % ECS_ENTITY_MASK
		local generation = e // ECS_ENTITY_MASK

		local next_gen = generation + 1
		if next_gen >= ECS_GENERATION_MASK then
			return id
		end

		return ECS_COMBINE(id, next_gen)
	end
	return ECS_COMBINE(e, 1)
end

local function ECS_ENTITY_T_LO(e: i53): i24
	return e % ECS_ENTITY_MASK
end

local function ECS_ID(e: i53)
	return e % ECS_ENTITY_MASK
end

local function ECS_GENERATION(e: i53)
	return e // ECS_ENTITY_MASK
end

local function ECS_PAIR(pred: i53, obj: i53): i53
	pred %= ECS_ENTITY_MASK
	obj %= ECS_ENTITY_MASK

	return obj + (pred * ECS_ENTITY_MASK) + ECS_PAIR_OFFSET
end

local function ECS_PAIR_FIRST(e: i53): i24
	return (e - ECS_PAIR_OFFSET) // ECS_ENTITY_MASK
end

local function ECS_PAIR_SECOND(e: i53): i24
	return (e - ECS_PAIR_OFFSET) % ECS_ENTITY_MASK
end

local function entity_index_try_get_any(
	entity_index: entityindex,
	entity: i53
): record?
	local r = entity_index.sparse_array[ECS_ID(entity)]

	if not r or r.dense == 0 then
		return nil
	end

	return r
end

local function entity_index_try_get(entity_index: entityindex, entity: i53): record?
	local r = entity_index_try_get_any(entity_index, entity)
	if r then
		local r_dense = r.dense
		if r_dense > entity_index.alive_count then
			return nil
		end
		if entity_index.dense_array[r_dense] ~= entity then
			return nil
		end
	end
	return r
end

local function entity_index_try_get_fast(entity_index: entityindex, entity: i53): record?
	local r = entity_index_try_get_any(entity_index, entity)
	if r then
		local r_dense = r.dense
		-- if r_dense > entity_index.alive_count then
		-- 	return nil
		-- end
		if entity_index.dense_array[r_dense] ~= entity then
			return nil
		end
	end
	return r
end

local function entity_index_is_alive(entity_index: entityindex, entity: i53): boolean
	return entity_index_try_get(entity_index, entity) ~= nil
end

local function entity_index_get_alive(entity_index: entityindex, entity: i53): i53?
	local r = entity_index_try_get_any(entity_index, entity :: number)
	if r then
		local dense = r.dense
		if dense > entity_index.alive_count then
			return nil
		end
		return entity_index.dense_array[dense]
	end
	return nil
end

local function ecs_get_alive(world: world, entity: i53): i53
	if entity == 0 then
		return 0
	end

	local eindex = world.entity_index

	if entity_index_is_alive(eindex, entity) then
		return entity
	end

	if (entity :: number) > ECS_ENTITY_MASK then
		return 0
	end

	local current = entity_index_get_alive(eindex, entity)
	if not current or not entity_index_is_alive(eindex, current) then
		return 0
	end

	return current
end

local ECS_INTERNAL_ERROR_INCOMPATIBLE_ENTITY = "Entity is outside range"

-- world:range() limits the ids world:entity() hands out, recycled ones too.
local function entity_index_in_range(entity_index: entityindex, entity: i53): boolean
	local index = ECS_ID(entity)
	local range_begin = entity_index.range_begin
	local range_end = entity_index.range_end
	return (range_begin == nil or index >= range_begin) and (range_end == nil or index < range_end)
end

-- Moves the free-list entry at `slot` to the end of the free list. The caller
-- overwrites `slot` next.
local function entity_index_park_free(entity_index: entityindex, slot: number)
	local dense_array = entity_index.dense_array
	local entity = dense_array[slot]
	local tail = #dense_array + 1
	dense_array[tail] = entity
	entity_index.sparse_array[ECS_ID(entity)].dense = tail
end

local function ENTITY_INDEX_NEW_ID(world: world): i53
	local entity_index = world.entity_index
	local ROOT_ARCHETYPE = world.ROOT_ARCHETYPE
	local dense_array = entity_index.dense_array
	local alive_count = entity_index.alive_count
	local sparse_array = entity_index.sparse_array
	local max_id = entity_index.max_id
	local next_count = alive_count + 1

	if alive_count < max_id then
		local id = dense_array[next_count]
		if id then
			if entity_index.range_begin == nil or entity_index_in_range(entity_index, id) then
				entity_index.alive_count = next_count
				return id
			end
			entity_index_park_free(entity_index, next_count)
		end
	end

	local id = max_id + 1
	local range_end = entity_index.range_end
	ecs_assert(range_end == nil or id < range_end, ECS_INTERNAL_ERROR_INCOMPATIBLE_ENTITY)

	entity_index.max_id = id
	entity_index.alive_count = next_count
	dense_array[next_count] = id
	sparse_array[id] = { dense = next_count, row = 0, archetype = ROOT_ARCHETYPE }

	return id
end

-- Makes exactly `e` (index and generation) alive and returns it. Dense slots
-- 1..alive_count hold the alive entities and the slots after them the free
-- list; this keeps both intact. Errors if another generation of the index is
-- alive: callers decide what that means.
local function entity_index_ensure_inner(entity_index: entityindex, e: i53, root: archetype?): i53
	local sparse_array = entity_index.sparse_array
	local dense_array = entity_index.dense_array
	local index = ECS_ID(e)
	local alive_count = entity_index.alive_count
	local r = sparse_array[index]
	if r == nil then
		local max_id = entity_index.max_id
		if index > max_id then
			for i = max_id + 1, index - 1 do
				sparse_array[i] = { dense = 0, row = 0, archetype = root } :: any
			end
			entity_index.max_id = index
		end
		r = { dense = 0, row = 0, archetype = root } :: any
		sparse_array[index] = r
	end
	local dense = r.dense
	if dense ~= 0 and dense <= alive_count then
		if dense_array[dense] == e then
			return e
		end
		error(`entity index {index} is already alive with a different generation`)
	end

	local slot = alive_count + 1
	local displaced = dense_array[slot]
	if dense == 0 then
		-- never in the dense array: keep the free-list entry at `slot`
		if displaced ~= nil then
			entity_index_park_free(entity_index, slot)
		end
	elseif dense ~= slot then
		-- dead: swap its free-list entry to the front
		dense_array[dense] = displaced
		sparse_array[ECS_ID(displaced)].dense = dense
	end
	dense_array[slot] = e
	r.dense = slot
	if r.archetype == nil and root then
		r.archetype = root
		r.row = 0
	end
	entity_index.alive_count = slot
	return e
end

local function ecs_pair_first(world: world, e: i53)
	local pred = ECS_PAIR_FIRST(e)
	return ecs_get_alive(world, pred)
end

local function ecs_pair_second(world: world, e: i53)
	local obj = ECS_PAIR_SECOND(e)
	return ecs_get_alive(world, obj)
end

local function query_match(query: query, archetype: archetype)
	local columns_map = archetype.columns_map
	local with = query.filter_with

	for _, id in with do
		if not columns_map[id] then
			return false
		end
	end

	local without = query.filter_without
	if without then
		for _, id in without do
			if columns_map[id] then
				return false
			end
		end
	end

	return true
end

local function find_observers(world: world, event: i53, component: i53): { observer }?
	local cache = world.observable[event]
	if not cache then
		return nil
	end
	return cache[component] :: any
end

-- Column transfer plans: for each destination a source archetype moved
-- entities to, the flat list { src column, dst column or false, ... } of
-- its data columns (tag columns hold no data and are left out). Cached so
-- that moves skip the sorted merge of the two type lists.
local function archetype_move_plan(src: archetype, dst: archetype): { any }
	local src_types = src.types
	local dst_types = dst.types
	local dst_columns = dst.columns
	local plan = {}
	local n = 0
	local dst_index = 1
	for src_index, src_column in src.columns do
		if src_column == NULL_ARRAY then
			continue
		end
		local src_id = src_types[src_index]
		local dst_id = dst_types[dst_index]
		while dst_id and dst_id < src_id do
			dst_index += 1
			dst_id = dst_types[dst_index]
		end
		plan[n + 1] = src_column
		plan[n + 2] = if dst_id == src_id then dst_columns[dst_index] else false
		n += 2
	end
	local s = src :: any
	local plans = s.move_plans
	if not plans then
		-- weak keys: a destroyed destination archetype can still be collected
		plans = setmetatable({}, { __mode = "k" })
		s.move_plans = plans
	end
	plans[dst] = plan
	return plan
end

local function archetype_move(
	entity_index: entityindex,
	entity: i53,
	dst: archetype,
	dst_row: i24,
	src: archetype,
	src_row: i24
)
	-- Same as inner_archetype_move in world_new; keep the two in sync.
	local src_entities = src.entities
	local dst_entities = dst.entities
	local s = src :: any
	local plan
	if s.move_dst == dst then
		plan = s.move_plan
	else
		local plans = s.move_plans
		plan = plans and plans[dst] or archetype_move_plan(src, dst)
		s.move_dst = dst
		s.move_plan = plan
	end

	local src_last = #src_entities
	-- If the entity is the last row in the archetype then swapping it would be meaningless.
	if src_row ~= src_last then
		for k = 1, #plan, 2 do
			local src_column = plan[k]
			local dst_column = plan[k + 1]
			if dst_column then
				dst_column[dst_row] = src_column[src_row]
			end
			src_column[src_row] = src_column[src_last]
			src_column[src_last] = nil
		end

		-- Move the entity from the source to the destination archetype.
		-- Because we have swapped columns we now have to update the records
		-- corresponding to the entities' rows that were swapped.

		local e2 = src_entities[src_last]
		src_entities[src_row] = e2

		local sparse_array = entity_index.sparse_array
		local record2 = sparse_array[ECS_ID(e2)]
		record2.row = src_row
	else
		for k = 1, #plan, 2 do
			local src_column = plan[k]
			local dst_column = plan[k + 1]
			if dst_column then
				dst_column[dst_row] = src_column[src_row]
			end
			src_column[src_last] = nil
		end
	end

	src_entities[src_last] = nil
	dst_entities[dst_row] = entity
end

local function archetype_append(
	entity: i53,
	archetype: archetype
): number
	local entities = archetype.entities
	local length = #entities + 1
	entities[length] = entity
	return length
end

local function new_entity(
	entity: i53,
	record: record,
	archetype: archetype
): record
	local row = archetype_append(entity, archetype)
	record.archetype = archetype
	record.row = row
	return record
end

local function archetype_fast_delete_last(columns: { Column }, column_count: number)
	for i, column in columns do
		if column ~= NULL_ARRAY then
			column[column_count] = nil
		end
	end
end

local function archetype_fast_delete(columns: { Column }, column_count: number, row: number)
	for i, column in columns do
		if column ~= NULL_ARRAY then
			column[row] = column[column_count]
			column[column_count] = nil
		end
	end
end

local function archetype_delete(entity_index: entityindex, archetype: archetype, row: number)
	local columns = archetype.columns
	local entities = archetype.entities
	local column_count = #entities
	local last = #entities
	local move = entities[last]
	-- We assume first that the entity is the last in the archetype

	if row ~= last then
		local record_to_move = entity_index_try_get_any(entity_index, move)
		if record_to_move then
			record_to_move.row = row
		end

		entities[row] = move
	end

	entities[last] = nil :: any

	if row == last then
		archetype_fast_delete_last(columns, column_count)
	else
		archetype_fast_delete(columns, column_count, row)
	end
end

local function entity_move(
	entity_index: entityindex,
	entity: i53,
	record: record,
	to: archetype
)
	local sourceRow = record.row
	local from = record.archetype
	if to.types[1] == nil then
		-- ROOT_ARCHETYPE stores no rows: a component-less entity keeps row 0.
		archetype_delete(entity_index, from, sourceRow)
		record.archetype = to
		record.row = 0
		return
	end
	local dst_row = archetype_append(entity, to)
	archetype_move(entity_index, entity, to, dst_row, from, sourceRow)
	record.archetype = to
	record.row = dst_row
end

local function hash(arr: { i53 }): string
	return table.concat(arr, "_")
end

local function fetch(id: i53, columns_map: { [i53]: Column }, row: number): any
	local column = columns_map[id]

	if not column then
		return nil
	end

	return column[row]
end

local function WORLD_GET(world: world, entity: i53,
	a: i53, b: i53?, c: i53?, d: i53?, e: i53?): ...any
	local record = entity_index_try_get(world.entity_index, entity)
	if not record then
		return nil
	end

	local archetype = record.archetype
	if not archetype then
		return nil
	end

	local columns_map = archetype.columns_map
	local row = record.row

	local va = fetch(a, columns_map, row)

	if not b then
		return va
	elseif not c then
		return va, fetch(b, columns_map, row)
	elseif not d then
		return va, fetch(b, columns_map, row), fetch(c, columns_map, row)
	elseif not e then
		return va, fetch(b, columns_map, row), fetch(c, columns_map, row), fetch(d, columns_map, row)
	else
		error("args exceeded")
	end
end

local function WORLD_HAS(world: world, entity: i53, id: i53): boolean
	local record = entity_index_try_get(world.entity_index, entity)
	if not record then
		return false
	end

	local archetype = record.archetype
	if not archetype then
		return false
	end

	return archetype.columns_map[id] ~= nil
end

local function WORLD_TARGET(world: world, entity: i53, relation: i53, index: number?): i53?
	local entity_index = world.entity_index
	local record = entity_index_try_get(entity_index, entity)
	if not record then
		return nil
	end

	local archetype = record.archetype
	if not archetype then
		return nil
	end

	local r = ECS_PAIR(relation, EcsWildcard)
	local idr = world.component_index[r]

	if not idr then
		return nil
	end

	local archetype_id = archetype.id
	local count = idr.counts[archetype_id]
	if not count then
		return nil
	end

	local nth = index or 0

	if nth >= count then
		return nil
	end

	nth = archetype.types[nth + idr.records[archetype_id]]

	if not nth then
		return nil
	end

	return entity_index_get_alive(entity_index,
	    ECS_PAIR_SECOND(nth :: number))
end

local function ECS_ID_IS_WILDCARD(e: i53): boolean
	if ECS_IS_PAIR(e) then
		return ECS_PAIR_FIRST(e) == EcsWildcard or ECS_PAIR_SECOND(e) == EcsWildcard
	end
	return e == EcsWildcard
end

local function id_record_get(world: World, id: Entity): ComponentRecord?
	local component_index = world.component_index
	local idr: ComponentRecord = component_index[id]

	if idr then
		return idr
	end

	return nil
end

local function id_record_create(
	world: world,
	component_index: Map<i53, componentrecord>,
	id: i53
): componentrecord
	local entity_index = world.entity_index
	local flags = ECS_ID_MASK
	local relation = id
	local target = 0
	local is_pair = ECS_IS_PAIR(id :: number)

	local has_delete = false
	local has_delete_target = false
	local is_exclusive = false

	if is_pair then
		relation = entity_index_get_alive(entity_index, ECS_PAIR_FIRST(id)) :: i53
		ecs_assert(relation and entity_index_is_alive(
			entity_index, relation), ECS_INTERNAL_ERROR_INVALID_ENTITIES)
		target = entity_index_get_alive(entity_index, ECS_PAIR_SECOND(id)) :: i53
		ecs_assert(target and entity_index_is_alive(
			entity_index, target), ECS_INTERNAL_ERROR_INVALID_ENTITIES)

		local cleanup_policy_target = WORLD_TARGET(world, relation, EcsOnDeleteTarget, 0)

		if cleanup_policy_target == EcsDelete then
			has_delete_target = true
		end

		if WORLD_HAS(world, relation, EcsExclusive) then
			is_exclusive = true
		end
	end

	local cleanup_policy = WORLD_TARGET(world, relation, EcsOnDelete, 0)

	if cleanup_policy == EcsDelete then
		has_delete = true
	end

	local on_add, on_change, on_remove = WORLD_GET(world,
		relation, EcsOnAdd, EcsOnChange, EcsOnRemove)

	local is_tag = not WORLD_HAS(world,
		relation, EcsComponent)

	if is_tag and is_pair then
		is_tag = not WORLD_HAS(world, target, EcsComponent)
	end

	flags = bit32.bor(
		flags,
		if has_delete then ECS_ID_DELETE else 0,
		if has_delete_target then ECS_ID_DELETE_TARGET else 0,
		if is_tag then ECS_ID_IS_TAG else 0,
		if is_exclusive then ECS_ID_IS_EXCLUSIVE else 0
	)

	local idr = {
		size = 0,
		records = {},
		counts = {},
		flags = flags,
		cache = {},

		on_add = on_add,
		on_change = on_change,
		on_remove = on_remove,
	} :: componentrecord

	component_index[id] = idr

	-- Tell world_delete that this index now owns component records.
	local sparse_array = entity_index.sparse_array
	if is_pair then
		local r_first = sparse_array[ECS_PAIR_FIRST(id)]
		local r_second = sparse_array[ECS_PAIR_SECOND(id)]
		if r_first and r_second then
			r_first.used_as_id = true
			r_second.used_as_id = true
		else
			entity_index.used_as_id_unindexed = true
		end
	else
		local r = sparse_array[ECS_ID(id)]
		if r then
			r.used_as_id = true
		else
			entity_index.used_as_id_unindexed = true
		end
	end

	return idr
end

local function id_record_ensure(world: world, id: i53): componentrecord
	local component_index = world.component_index
	local idr: componentrecord? = component_index[id]

	if idr then
		return idr
	end

	return id_record_create(world, component_index, id)
end

local function archetype_append_to_records(
	idr: componentrecord,
	archetype_id: number,
	columns_map: { [i53]: Column },
	id: i53,
	index: number,
	column: Column
)
	local idr_records = idr.records
	local idr_counts = idr.counts
	local tr = idr_records[archetype_id]
	if not tr then
		idr_records[archetype_id] = index
		idr_counts[archetype_id] = 1
		columns_map[id] = column
		table.insert(idr.cache, archetype_id)
	else
		local max_count = idr_counts[archetype_id] + 1
		idr_counts[archetype_id] = max_count
	end
end

local function archetype_create(world: world, id_types: { i53 }, ty, prev: i53?): archetype
	local archetype_id = (world.max_archetype_id :: number) + 1
	world.max_archetype_id = archetype_id

	local length = #id_types
	local columns = (table.create(length) :: any) :: { Column }

	local columns_map: { [i53]: Column } = {}

	local archetype: archetype = {
		columns = columns,
		columns_map = columns_map,
		entities = {},
		id = archetype_id,
		type = ty,
		types = id_types
	}

	for i, component_id in archetype.types do
		local idr = id_record_ensure(world, component_id)
		idr.size += 1
		local is_tag = bit32.btest(idr.flags, ECS_ID_IS_TAG)
		local column = if is_tag then NULL_ARRAY else {}
		columns[i] = column

		archetype_append_to_records(idr, archetype_id, columns_map, component_id :: number, i, column)

		if ECS_IS_PAIR(component_id) then
			local relation = ECS_PAIR_FIRST(component_id)
			local object = ECS_PAIR_SECOND(component_id)

			local r = ECS_PAIR(relation, EcsWildcard)
			local idr_r = id_record_ensure(world, r)

			idr_r.size += 1
			archetype_append_to_records(idr_r, archetype_id, columns_map, r, i, column)
			local idr_r_wc_pairs = idr_r.wildcard_pairs
			if not idr_r_wc_pairs then
				idr_r_wc_pairs = {} :: {[i53]: componentrecord }
				idr_r.wildcard_pairs = idr_r_wc_pairs
			end
			idr_r_wc_pairs[component_id] = idr

			local t = ECS_PAIR(EcsWildcard, object)
			local idr_t = id_record_ensure(world, t)

			idr_t.size += 1
			archetype_append_to_records(idr_t, archetype_id, columns_map, t, i, column)
		end
	end

	world.archetype_index[ty] = archetype
	world.archetypes[archetype_id] = archetype
	world.archetype_edges[archetype_id] = {} :: Map<i53, archetype>

	for id in columns_map do
		local observer_list = find_observers(world, EcsOnArchetypeCreate, id)
		if not observer_list then
			continue
		end
		for _, observer in observer_list do
			if query_match(observer.query, archetype) then
				observer.callback(archetype::any)
			end
		end
	end

	return archetype
end

local function world_range(world: world, range_begin: number, range_end: number?)
	local entity_index = world.entity_index

	entity_index.range_begin = range_begin
	entity_index.range_end = range_end

	local max_id = entity_index.max_id

	if range_begin > max_id then
		-- Reserve the ids below the range as not-yet-used slots (dense = 0); they
		-- stay creatable with world:entity(id) but are never alive by accident.
		local sparse_array = entity_index.sparse_array
		local ROOT_ARCHETYPE = world.ROOT_ARCHETYPE
		for i = max_id + 1, range_begin do
			sparse_array[i] = {
				dense = 0,
				row = 0,
				archetype = ROOT_ARCHETYPE
			}
		end
		entity_index.max_id = range_begin
	end
end

local function archetype_ensure(world: world, id_types: { i53 }): archetype
	if #id_types < 1 then
		return world.ROOT_ARCHETYPE
	end

	local ty = hash(id_types)
	local archetype = world.archetype_index[ty]
	if archetype then
		return archetype
	end

	return archetype_create(world, id_types, ty)
end

local function find_insert(id_types: { i53 }, toAdd: i53): number
	for i, id in id_types do
		if id == toAdd then
			return -1
		end
		if id > toAdd then
			return i
		end
	end
	return #id_types + 1
end

local function find_archetype_without(
	world: world,
	node: archetype,
	id: i53
): archetype
	local id_types = node.types
	local at = table.find(id_types, id)
	if at == nil then
		return node
	end
	local dst = table.clone(id_types)
	table.remove(dst, at)
	return archetype_ensure(world, dst)
end


local function create_edge_for_remove(
	world: world,
	node: archetype,
	edge: Map<i53, archetype>,
	id: i53
): archetype
	local to = find_archetype_without(world, node, id)
	local edges = world.archetype_edges
	local archetype_id = node.id
	edges[archetype_id][id] = to
	edges[to.id][id] = node
	return to
end

local function archetype_traverse_remove(
	world: world,
	id: i53,
	from: archetype
): archetype
	local edges = world.archetype_edges
	local edge = edges[from.id]

	local to: archetype = edge[id]
	if to == nil then
		to = find_archetype_without(world, from, id)
		edge[id] = to
		edges[to.id][id] = from
	end

	return to
end

local function find_archetype_with(
	world: world,
	id: i53,
	from: archetype
): archetype
	local id_types = from.types
	local dst = table.clone(id_types)

	local at = find_insert(id_types :: { number } , id :: number)

	table.insert(dst, at, id)

	return archetype_ensure(world, dst)
end

local function archetype_traverse_add(
	world: world,
	id: i53,
	from: archetype
): archetype
	from = from or world.ROOT_ARCHETYPE
	if from.columns_map[id] then
		return from
	end
	local edges = world.archetype_edges
	local edge = edges[from.id]

	local to = edge[id]
	if not to then
		to = find_archetype_with(world, id, from)
		edge[id] = to
		edges[to.id][id] = from
	end

	return to
end

local function archetype_destroy(world: world, archetype: archetype)
	if archetype == world.ROOT_ARCHETYPE then
		return
	end
	-- RAII / idempotent: already destroyed or still has entities → no-op
	if world.archetypes[archetype.id] ~= archetype then
		return
	end
	if #archetype.entities > 0 then
		return
	end

	local component_index = world.component_index
	local archetype_edges = world.archetype_edges
	local exclusive_in = world.archetype_edges_exclusive_in
	local archetype_id = archetype.id
	for id, node in archetype_edges[archetype_id] do
		-- Only unlink the reverse edge if it points back here: an exclusive edge
		-- (see exclusive_traverse_add) has no reverse, and node's edge for id may
		-- lead elsewhere.
		local node_edges = archetype_edges[node.id]
		if node_edges and node_edges[id] == archetype then
			node_edges[id] = nil
		end
		local node_in = exclusive_in[node.id]
		if node_in then
			node_in[archetype] = nil
		end
	end
	local incoming = exclusive_in[archetype_id]
	if incoming then
		for src, id in incoming do
			local src_edges = archetype_edges[src.id]
			if src_edges and src_edges[id] == archetype then
				src_edges[id] = nil
			end
		end
		exclusive_in[archetype_id] = nil
	end

	world.archetypes[archetype_id] = nil :: any
	world.archetype_index[archetype.type] = nil :: any
	archetype_edges[archetype_id] = nil :: any
	local columns_map = archetype.columns_map

	for id in columns_map do
		local idr = component_index[id]
		idr.records[archetype_id] = nil :: any
		-- archetype_create bumps size once per matching column, so the (R, *) and
		-- (*, T) records of an archetype with several such pairs were bumped more
		-- than once; counts[archetype_id] holds exactly that number.
		idr.size -= idr.counts[archetype_id]
		idr.counts[archetype_id] = nil
		local cache = idr.cache
		local cache_index = table.find(cache, archetype_id)
		if cache_index then
			local last = #cache
			cache[cache_index] = cache[last]
			cache[last] = nil
		end
		if idr.size == 0 then
			component_index[id] = nil :: any
			if ECS_IS_PAIR(id) then
				local idr_r = component_index[ECS_PAIR(ECS_PAIR_FIRST(id), EcsWildcard)]
				local wildcard_pairs = if idr_r then idr_r.wildcard_pairs else nil
				if wildcard_pairs then
					wildcard_pairs[id] = nil
				end
			end
		end
		local observer_list = find_observers(world, EcsOnArchetypeDelete, id)
		if not observer_list then
			continue
		end
		for _, observer in observer_list do
			if query_match(observer.query, archetype) then
				observer.callback(archetype::any)
			end
		end
	end
end

local function NOOP() end

local function query_archetypes(query: query, override: boolean?)
	local compatible_archetypes = query.compatible_archetypes
	if not compatible_archetypes or override then
		compatible_archetypes = {}
		query.compatible_archetypes = compatible_archetypes

		local world = query.world
		local archetypes = world.archetypes

		local component_index = world.component_index

		local idr: componentrecord?
		local with = query.filter_with
		for _, id in with do
			local map = component_index[id]
			if not map then
				-- no archetype has this id, so nothing can match
				return compatible_archetypes
			end

			if idr == nil or (map.size :: number) < (idr.size :: number) then
				idr = map
			end
		end

		if idr == nil then
			return compatible_archetypes
		end

		local without = query.filter_without
		local count = 0

		for archetype_id in idr.records do
			local archetype = archetypes[archetype_id]
			local columns_map = archetype.columns_map
			local skip = false
			for _, component in with do
				if not columns_map[component] then
					skip = true
					break
				end
			end
			if skip then
				continue
			end
			if without then
				for _, component in without do
					if columns_map[component] then
						skip = true
						break
					end
				end
			end

			if skip then
				continue
			end

			count += 1
			compatible_archetypes[count] = archetype
		end
	end
	return compatible_archetypes
end

local function query_with(query: query, ...: i53)
	local ids = query.ids
	local with = { ... }
	table.move(ids, 1, #ids, #with + 1, with)
	query.filter_with = with
	return query
end

local function query_without(query: query, ...: i53)
	local without = { ... }
	query.filter_without = without
	return query
end

local function query_iter_init(query: QueryInner): () -> (number, ...any)
	local world_query_iter_next

	local compatible_archetypes_u = query_archetypes(query::any) :: { Archetype }
	local last_archetype_u = 1
	local archetype_u = compatible_archetypes_u[1]
	if not archetype_u then
		return NOOP :: () -> (number, ...any)
	end
	local entities_u = archetype_u.entities
	local i_u = #entities_u
	local columns_map_u = archetype_u.columns_map

	local ids_u = query.ids
	local id0, id1, id2, id3, id4, id5, id6, id7, id8 = unpack(ids_u :: { Component })
	local col0_u: Column, col1_u: Column, col2_u: Column, col3_u: Column
	local col4_u: Column, col5_u: Column, col6_u: Column, col7_u: Column

	if not id0 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end

				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
			end
			i_u -= 1
			return e
		end
		query.next = world_query_iter_next
		return world_query_iter_next
	elseif not id1 then
		col0_u = columns_map_u[id0]
	elseif not id2 then
		col0_u = columns_map_u[id0]
		col1_u = columns_map_u[id1]
	elseif not id3 then
		col0_u = columns_map_u[id0]
		col1_u = columns_map_u[id1]
		col2_u = columns_map_u[id2]
	elseif not id4 then
		col0_u = columns_map_u[id0]
		col1_u = columns_map_u[id1]
		col2_u = columns_map_u[id2]
		col3_u = columns_map_u[id3]
	elseif not id5 then
		col0_u = columns_map_u[id0]
		col1_u = columns_map_u[id1]
		col2_u = columns_map_u[id2]
		col3_u = columns_map_u[id3]
		col4_u = columns_map_u[id4]
	elseif not id6 then
		col0_u = columns_map_u[id0]
		col1_u = columns_map_u[id1]
		col2_u = columns_map_u[id2]
		col3_u = columns_map_u[id3]
		col4_u = columns_map_u[id4]
		col5_u = columns_map_u[id5]
	elseif not id7 then
		col0_u = columns_map_u[id0]
		col1_u = columns_map_u[id1]
		col2_u = columns_map_u[id2]
		col3_u = columns_map_u[id3]
		col4_u = columns_map_u[id4]
		col5_u = columns_map_u[id5]
		col6_u = columns_map_u[id6]
	else
		col0_u = columns_map_u[id0]
		col1_u = columns_map_u[id1]
		col2_u = columns_map_u[id2]
		col3_u = columns_map_u[id3]
		col4_u = columns_map_u[id4]
		col5_u = columns_map_u[id5]
		col6_u = columns_map_u[id6]
		col7_u = columns_map_u[id7]
	end

	if not id1 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col0_u = col0
			end

			local row = i_u
			i_u -= 1

			return e, col0[row]
		end
	elseif not id2 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u

			while e == nil do
				last_archetype_u += 1
			local compatible_archetypes = compatible_archetypes_u
			local archetype = compatible_archetypes[last_archetype_u]
			archetype_u = archetype

			if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col0_u = col0
				col1_u = col1
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row]
		end
	elseif not id3 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col0_u = col0
				col1_u = col1
				col2_u = col2
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row]
		end
	elseif not id4 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row], col3[row]
		end
	elseif not id5 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u
			local col4 = col4_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col4 = columns_map[id4]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
				col4_u = col4
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row], col3[row], col4[row]
		end
	elseif not id6 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u
			local col4 = col4_u
			local col5 = col5_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col4 = columns_map[id4]
				col5 = columns_map[id5]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
				col4_u = col4
				col5_u = col5
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row], col3[row], col4[row], col5[row]
		end
	elseif not id7 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u
			local col4 = col4_u
			local col5 = col5_u
			local col6 = col6_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col4 = columns_map[id4]
				col5 = columns_map[id5]
				col6 = columns_map[id6]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
				col4_u = col4
				col5_u = col5
				col6_u = col6
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row], col3[row], col4[row], col5[row], col6[row]
		end
	elseif not id8 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u
			local col4 = col4_u
			local col5 = col5_u
			local col6 = col6_u
			local col7 = col7_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col4 = columns_map[id4]
				col5 = columns_map[id5]
				col6 = columns_map[id6]
				col7 = columns_map[id7]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
				col4_u = col4
				col5_u = col5
				col6_u = col6
				col7_u = col7
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row], col3[row], col4[row], col5[row], col6[row], col7[row]
		end
	else
		local output = {}
		local ids_len = #ids_u
		-- columns of ids 9..n in the current archetype, resolved once per archetype
		local tail_len = ids_len - 8
		local tail_u: { Column } = table.create(tail_len)
		for i = 1, tail_len do
			tail_u[i] = columns_map_u[ids_u[i + 8]]
		end
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u
			local col4 = col4_u
			local col5 = col5_u
			local col6 = col6_u
			local col7 = col7_u
			local ids = ids_u
			local columns_map = columns_map_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col4 = columns_map[id4]
				col5 = columns_map[id5]
				col6 = columns_map[id6]
				col7 = columns_map[id7]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
				col4_u = col4
				col5_u = col5
				col6_u = col6
				col7_u = col7
				for i = 1, tail_len do
					tail_u[i] = columns_map[ids[i + 8]]
				end
			end

			local row = i_u
			i_u -= 1

			for i = 1, tail_len do
				output[i] = tail_u[i][row]
			end

			return e, col0[row], col1[row], col2[row], col3[row], col4[row], col5[row], col6[row], col7[row], unpack(output, 1, ids_len - 8)
		end
	end

	query.next = world_query_iter_next
	return world_query_iter_next
end

-- `for ... in query` drains: a second loop over the same object resumes the
-- exhausted iterator. Use query:iter() to restart (how_to/020_queries.luau).
local function query_iter(query): () -> (number, ...any)
	local query_next = query.next
	if not query_next then
		query_next = query_iter_init(query)
	end
	return query_next
end

local function query_cached(query: QueryInner)
	local ids_u = query.ids

	local id0, id1, id2, id3, id4, id5, id6, id7, id8 = unpack(ids_u :: { Component })
	local col0_u: Column, col1_u: Column, col2_u: Column, col3_u: Column
	local col4_u: Column, col5_u: Column, col6_u: Column, col7_u: Column
	local tail_len = #ids_u - 8
	local tail_u: { Column } = if tail_len > 0 then table.create(tail_len) else NULL_ARRAY

	local world_query_iter_next
	local archetypes = query_archetypes(query :: any) :: { Archetype }
	local archetypes_map = {}
	query.archetypes_map = archetypes_map

	for j, arche in archetypes do
		archetypes_map[arche.id] = j
	end

	local compatible_archetypes_u = archetypes :: { Archetype }
	local last_archetype_u = 1
	local archetype_u = compatible_archetypes_u[1]
	local entities_u: { Entity }
	local i_u: number
	local columns_map_u: { [Component]: Column }
	if not archetype_u then
		entities_u = {}
		i_u = 0
		columns_map_u = {}
	else
		entities_u = archetype_u.entities
		i_u = #entities_u
		columns_map_u = archetype_u.columns_map
	end

	local world = (query :: { world: World }).world

	local function on_create_callback(archetype: Archetype)
		local n = #archetypes + 1
		archetypes[n] = archetype
		archetypes_map[archetype.id] = n
	end

	local function on_delete_callback(archetype)
		local archetypeid = archetype.id
		local i = archetypes_map[archetypeid]
		if i == nil then
			return
		end
		archetypes_map[archetypeid] = nil
		local n = #archetypes
		local cursor = last_archetype_u
		if i <= cursor and cursor <= n then
			-- A pass is at `cursor` and slot i is already visited: move the
			-- current archetype into i and the last (unvisited) one into the
			-- cursor slot, then step the cursor back so the pass still visits it.
			if i ~= cursor then
				local current = archetypes[cursor]
				archetypes[i] = current
				archetypes_map[current.id] = i
			end
			if cursor ~= n then
				local last = archetypes[n]
				archetypes[cursor] = last
				archetypes_map[last.id] = cursor
			end
			last_archetype_u = cursor - 1
		elseif i ~= n then
			local last = archetypes[n]
			archetypes[i] = last
			archetypes_map[last.id] = i
		end
		archetypes[n] = nil
	end

	local observer_for_create = { query = query, callback = on_create_callback } :: Observer
	local observer_for_delete = { query = query, callback = on_delete_callback } :: Observer

	-- Archetype create/delete events fire once per id in the archetype, so one
	-- observer on a single term (a with() term when there are no ids) is enough.
	-- A query without any term matches nothing and needs no observer.
	local anchor = id0 or query.filter_with[1]
	local query_cache_on_create: { Observer }? = nil
	local query_cache_on_delete: { Observer }? = nil
	if anchor ~= nil then
		local observable = world.observable
		local on_create_action = observable[EcsOnArchetypeCreate::any]
		if not on_create_action then
			on_create_action = {} :: Map<Component, { Observer }>
			observable[EcsOnArchetypeCreate::any] = on_create_action
		end
		local on_create = on_create_action[anchor]
		if not on_create then
			on_create = {}
			on_create_action[anchor] = on_create
		end

		local on_delete_action = observable[EcsOnArchetypeDelete::any]
		if not on_delete_action then
			on_delete_action = {} :: Map<Component, { Observer }>
			observable[EcsOnArchetypeDelete::any] = on_delete_action
		end
		local on_delete = on_delete_action[anchor]
		if not on_delete then
			on_delete = {}
			on_delete_action[anchor] = on_delete
		end

		table.insert(on_create, observer_for_create)
		table.insert(on_delete, observer_for_delete)
		query_cache_on_create = on_create
		query_cache_on_delete = on_delete
	end

	local function cached_query_iter()
		last_archetype_u = 1
		local compatible_archetypes = compatible_archetypes_u
		archetype_u = compatible_archetypes[last_archetype_u]
		if not archetype_u then
			return NOOP
		end
		entities_u = archetype_u.entities
		i_u = #entities_u
		columns_map_u = archetype_u.columns_map
		if not id0 then
		elseif not id1 then
			col0_u = columns_map_u[id0]
		elseif not id2 then
			col0_u = columns_map_u[id0]
			col1_u = columns_map_u[id1]
		elseif not id3 then
			col0_u = columns_map_u[id0]
			col1_u = columns_map_u[id1]
			col2_u = columns_map_u[id2]
		elseif not id4 then
			col0_u = columns_map_u[id0]
			col1_u = columns_map_u[id1]
			col2_u = columns_map_u[id2]
			col3_u = columns_map_u[id3]
		elseif not id5 then
			col0_u = columns_map_u[id0]
			col1_u = columns_map_u[id1]
			col2_u = columns_map_u[id2]
			col3_u = columns_map_u[id3]
			col4_u = columns_map_u[id4]
		elseif not id6 then
			col0_u = columns_map_u[id0]
			col1_u = columns_map_u[id1]
			col2_u = columns_map_u[id2]
			col3_u = columns_map_u[id3]
			col4_u = columns_map_u[id4]
			col5_u = columns_map_u[id5]
		elseif not id7 then
			col0_u = columns_map_u[id0]
			col1_u = columns_map_u[id1]
			col2_u = columns_map_u[id2]
			col3_u = columns_map_u[id3]
			col4_u = columns_map_u[id4]
			col5_u = columns_map_u[id5]
			col6_u = columns_map_u[id6]
		else
			col0_u = columns_map_u[id0]
			col1_u = columns_map_u[id1]
			col2_u = columns_map_u[id2]
			col3_u = columns_map_u[id3]
			col4_u = columns_map_u[id4]
			col5_u = columns_map_u[id5]
			col6_u = columns_map_u[id6]
			col7_u = columns_map_u[id7]
			for i = 1, tail_len do
				tail_u[i] = columns_map_u[ids_u[i + 8]]
			end
		end

		return world_query_iter_next
	end

	if not id0 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end

				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
			end
			i_u -= 1
			return e
		end
	elseif not id1 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col0_u = col0
			end

			local row = i_u
			i_u -= 1

			return e, col0[row]
		end
	elseif not id2 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col0_u = col0
				col1_u = col1
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row]
		end
	elseif not id3 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col0_u = col0
				col1_u = col1
				col2_u = col2
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row]
		end
	elseif not id4 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row], col3[row]
		end
	elseif not id5 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u
			local col4 = col4_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col4 = columns_map[id4]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
				col4_u = col4
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row], col3[row], col4[row]
		end
	elseif not id6 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u
			local col4 = col4_u
			local col5 = col5_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col4 = columns_map[id4]
				col5 = columns_map[id5]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
				col4_u = col4
				col5_u = col5
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row], col3[row], col4[row], col5[row]
		end
	elseif not id7 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u
			local col4 = col4_u
			local col5 = col5_u
			local col6 = col6_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col4 = columns_map[id4]
				col5 = columns_map[id5]
				col6 = columns_map[id6]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
				col4_u = col4
				col5_u = col5
				col6_u = col6
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row], col3[row], col4[row], col5[row], col6[row]
		end
	elseif not id8 then
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u
			local col4 = col4_u
			local col5 = col5_u
			local col6 = col6_u
			local col7 = col7_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				local columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col4 = columns_map[id4]
				col5 = columns_map[id5]
				col6 = columns_map[id6]
				col7 = columns_map[id7]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
				col4_u = col4
				col5_u = col5
				col6_u = col6
				col7_u = col7
			end

			local row = i_u
			i_u -= 1

			return e, col0[row], col1[row], col2[row], col3[row], col4[row], col5[row], col6[row], col7[row]
		end
	else
		local output = {}
		local ids_len = #ids_u
		-- tail_u: columns of ids 9..n in the current archetype (set per archetype)
		function world_query_iter_next(): any
			local entities = entities_u
			local e = entities[i_u]
			local col0 = col0_u
			local col1 = col1_u
			local col2 = col2_u
			local col3 = col3_u
			local col4 = col4_u
			local col5 = col5_u
			local col6 = col6_u
			local col7 = col7_u
			local ids = ids_u
			local columns_map = columns_map_u

			while e == nil do
				last_archetype_u += 1
				local compatible_archetypes = compatible_archetypes_u
				local archetype = compatible_archetypes[last_archetype_u]
				archetype_u = archetype

				if not archetype then
					return nil
				end
				entities = archetype.entities
				i_u = #entities
				if i_u == 0 then
					continue
				end
				e = entities[i_u]
				entities_u = entities
				columns_map = archetype.columns_map
				columns_map_u = columns_map
				col0 = columns_map[id0]
				col1 = columns_map[id1]
				col2 = columns_map[id2]
				col3 = columns_map[id3]
				col4 = columns_map[id4]
				col5 = columns_map[id5]
				col6 = columns_map[id6]
				col7 = columns_map[id7]
				col0_u = col0
				col1_u = col1
				col2_u = col2
				col3_u = col3
				col4_u = col4
				col5_u = col5
				col6_u = col6
				col7_u = col7
				for i = 1, tail_len do
					tail_u[i] = columns_map[ids[i + 8]]
				end
			end

			local row = i_u
			i_u -= 1

			for i = 1, tail_len do
				output[i] = tail_u[i][row]
			end

			return e, col0[row], col1[row], col2[row], col3[row], col4[row], col5[row], col6[row], col7[row], unpack(output, 1, ids_len - 8)
		end
	end

	local eindex = world.entity_index :: entityindex

	local function cached_query_has(_, entity): boolean
		local r = entity_index_try_get_fast(eindex, entity)
		if not r then
			return false
		end

		local entityarchetype = r.archetype
		if not entityarchetype then
			return false
		end

		return archetypes_map[entityarchetype.id] ~= nil
	end

	local function cached_query_fini()
		if query_cache_on_create then
			local create_pos = table.find(query_cache_on_create, observer_for_create)
			if create_pos then
				table.remove(query_cache_on_create, create_pos)
			end
		end

		if query_cache_on_delete then
			local delete_pos = table.find(query_cache_on_delete, observer_for_delete)
			if delete_pos then
				table.remove(query_cache_on_delete, delete_pos)
			end
		end

		compatible_archetypes_u = nil
		-- NOTE(marcus): Maybe we have to be even more aggressive with cleaning
		-- things up to ensure it the memory is free`d. But since most of it are
		-- references we cannot be sure that someone is holding onto them making
		-- it implausible to free the memory anyways
	end

	local cached_query = query :: any
	cached_query.archetypes = query_archetypes
	cached_query.__iter = cached_query_iter
	cached_query.iter = cached_query_iter
	cached_query.has = cached_query_has
	cached_query.fini = cached_query_fini
	setmetatable(cached_query, cached_query)
	return cached_query
end

local function query_has(query: QueryInner, entity: i53)
	local world = (query::any).world :: world
	local r = entity_index_try_get(world.entity_index, entity)
	if not r then
		return false
	end
	local archetype = r.archetype
	if not archetype then
		return false
	end

	local columns_map = archetype.columns_map
	for _, component in query.filter_with :: {number} do
		if not columns_map[component] then
			return false
		end
	end

	local filter_without = query.filter_without
	if filter_without then
		for _, component in filter_without :: {number} do
			if columns_map[component] then
				return false
			end
		end
	end

	return true
end

local Query = {}
Query.__index = Query
Query.__iter = query_iter
Query.iter = query_iter_init
Query.without = query_without
Query.with = query_with
Query.archetypes = query_archetypes
Query.cached = query_cached
Query.has = query_has

local function world_query(world: World, ...)
	local ids = { ... }

	local q = setmetatable({
		ids = ids,
		filter_with = ids,
		world = world,
	}, Query)

	return q
end
local function world_each(world: world, id: i53): () -> i53
	local idr = world.component_index[id]
	if not idr then
		return NOOP :: () -> i53
	end

	local records = idr.records
	local archetypes = world.archetypes
	local archetype_id = next(records, nil) :: number
	local archetype = archetypes[archetype_id]
	if not archetype then
		return NOOP :: () -> i53
	end

	local entities = archetype.entities
	local row = #entities

	return function()
		local entity = entities[row]
		while not entity do
			archetype_id = next(records, archetype_id) :: number
			if not archetype_id then
				return nil :: any
			end
			archetype = archetypes[archetype_id]
			entities = archetype.entities
			row = #entities
			entity = entities[row]
		end
		row -= 1
		return entity
	end
end

local function world_children(world: world, parent: i53)
	return world_each(world, ECS_PAIR(EcsChildOf, parent))
end

local ON_REMOVE_STRUCTURAL_WARN = "jecs: on_remove must not perform structural changes (world:add/world:remove); this will be removed as a lint in future versions and can cause silent failures"

-- Each source archetype remembers the plan of the last bulk_insert and the
-- last bulk_remove it served, matched by ids content (not table identity, so
-- table literals at the call site hit too). A hit skips building, sorting and
-- hashing the destination type.
type bulk_plan = {
	n: number,
	ids: { i53 },
	to: archetype,
	-- bulk_insert: per ids[i], true = already present (or repeats an earlier
	-- id), false = added, nil = dropped because a later id of the same exclusive
	-- relation replaced it. A nil table means every id is added.
	exists: { boolean? }?,
	-- bulk_insert: exclusive targets on the entity that get replaced.
	-- bulk_remove: the ids to remove, in ids order.
	ids_out: { i53 }?,
}

local function bulk_plan_lookup(world: world, plan: bulk_plan?, ids: { i53 }, n: number): bulk_plan?
	if plan == nil or plan.n ~= n then
		return nil
	end
	local to = plan.to
	if world.archetypes[to.id] ~= to then
		return nil
	end
	local copy = plan.ids
	for i = 1, n do
		if copy[i] ~= ids[i] then
			return nil
		end
	end
	return plan
end

local function bulk_insert_plan(world: world, from: archetype, ids: { i53 }, n: number): bulk_plan
	local dst_types: { i53 }? = nil
	if from == world.ROOT_ARCHETYPE then
		-- Spawning: unless an id repeats or two pairs share a relation, the
		-- sorted ids are the destination type.
		local sorted = table.clone(ids)
		table.sort(sorted)
		dst_types = sorted
		local prev = 0
		for _, id in sorted do
			if id == prev or (prev > ECS_PAIR_OFFSET and ECS_PAIR_FIRST(id) == ECS_PAIR_FIRST(prev)) then
				dst_types = nil
				break
			end
			prev = id
		end
	end

	local exists: { boolean? }? = nil
	local replaced: { i53 }? = nil
	if dst_types == nil then
		local from_columns_map = from.columns_map
		local flags = table.create(n) :: { boolean? }
		local types = table.clone(from.types)
		for i = 1, n do
			local id = ids[i]
			local at = find_insert(types :: { number }, id :: number)
			if at == -1 then
				flags[i] = true
				continue
			end
			if ECS_IS_PAIR(id) then
				local first = ECS_PAIR_FIRST(id)
				-- ensure: the (R, *) record holds the Exclusive flag and may not
				-- exist yet; the destination archetype needs it anyway.
				local idr_wc = id_record_ensure(world, ECS_PAIR(first, EcsWildcard))
				if bit32.btest(idr_wc.flags, ECS_ID_IS_EXCLUSIVE) then
					for j, other in types do
						if ECS_IS_PAIR(other) and ECS_PAIR_FIRST(other) == first then
							table.remove(types, j)
							if j < at then
								at -= 1
							end
							for k = 1, i - 1 do
								if ids[k] == other then
									flags[k] = nil
								end
							end
							if from_columns_map[other] then
								if not replaced then
									replaced = {}
								end
								table.insert(replaced :: { i53 }, other)
							end
							break
						end
					end
				end
			end
			table.insert(types, at, id)
			flags[i] = false
		end
		exists = flags
		dst_types = types
	end

	local plan: bulk_plan = {
		n = n,
		ids = table.clone(ids),
		to = archetype_ensure(world, dst_types :: { i53 }),
		exists = exists,
		ids_out = replaced,
	}
	(from :: any).bulk_insert_plan = plan
	return plan
end

local function ecs_bulk_insert(world: world, entity: i53, ids: { i53 }, values: { any })
	local entity_index = world.entity_index
	local r = entity_index_try_get(entity_index, entity)
	if not r then
		return
	end
	local from = r.archetype
	local component_index = world.component_index
	local from_columns_map = from.columns_map
	local n = #ids

	-- Fast path: every id is already on the entity, so nothing moves.
	local all_present = true
	for i = 1, n do
		if from_columns_map[ids[i]] == nil then
			all_present = false
			break
		end
	end
	if all_present then
		local row = r.row
		for i = 1, n do
			local value = values[i]
			if value ~= nil then
				from_columns_map[ids[i]][row] = value
			end
		end
		for i = 1, n do
			local id = ids[i]
			local on_change = component_index[id].on_change
			if on_change then
				on_change(entity, id, values[i], from)
			end
		end
		return
	end

	local plan = bulk_plan_lookup(world, (from :: any).bulk_insert_plan, ids, n)
		or bulk_insert_plan(world, from, ids, n)
	local to = plan.to
	local exists = plan.exists

	local replaced = plan.ids_out
	if replaced then
		-- Same rule as world:add/set: the replaced target's OnRemove runs first.
		for _, old in replaced do
			local on_remove = component_index[old].on_remove
			if on_remove then
				on_remove(entity, old)
				if from ~= r.archetype then
					error(ON_REMOVE_STRUCTURAL_WARN)
				end
			end
		end
	end

	if to ~= from then
		if from == world.ROOT_ARCHETYPE then
			new_entity(entity, r, to)
		else
			entity_move(entity_index, entity, r, to)
		end
	end

	local columns_map = to.columns_map
	local row = r.row
	if exists == nil then
		for i = 1, n do
			local value = values[i]
			if value ~= nil then
				columns_map[ids[i]][row] = value
			end
		end
		for i = 1, n do
			local id = ids[i]
			local on_add = component_index[id].on_add
			if on_add then
				on_add(entity, id, values[i], from)
			end
		end
		return
	end

	for i = 1, n do
		local value = values[i]
		if value ~= nil and exists[i] ~= nil then
			columns_map[ids[i]][row] = value
		end
	end

	for i = 1, n do
		local existed = exists[i]
		if existed == nil then
			continue
		end
		local id = ids[i]
		local idr = component_index[id]
		if existed then
			local on_change = idr.on_change
			if on_change then
				on_change(entity, id, values[i], from)
			end
		else
			local on_add = idr.on_add
			if on_add then
				on_add(entity, id, values[i], from)
			end
		end
	end
end

local function bulk_remove_plan(world: world, from: archetype, ids: { i53 }, n: number): bulk_plan
	local columns_map = from.columns_map
	local removed = {} :: { i53 }
	for i, id in ids do
		-- columns_map also holds the (R, *) / (*, T) wildcard columns, which are
		-- not types of the archetype and cannot be removed. Repeats count once.
		if columns_map[id] == nil or table.find(ids, id) ~= i or ECS_ID_IS_WILDCARD(id) then
			continue
		end
		table.insert(removed, id)
	end

	local to = from
	if #removed > 0 then
		local from_types = from.types
		local dst_types = table.create(#from_types - #removed) :: { i53 }
		for _, id in from_types do
			if not table.find(removed, id) then
				table.insert(dst_types, id)
			end
		end
		to = archetype_ensure(world, dst_types)
	end

	local plan: bulk_plan = {
		n = n,
		ids = table.clone(ids),
		to = to,
		ids_out = removed,
	}
	(from :: any).bulk_remove_plan = plan
	return plan
end

local function ecs_bulk_remove(world: world, entity: i53, ids: { i53 })
	local entity_index = world.entity_index
	local r = entity_index_try_get(entity_index, entity)
	if not r then
		return
	end
	local from = r.archetype
	local n = #ids
	local plan = bulk_plan_lookup(world, (from :: any).bulk_remove_plan, ids, n)
		or bulk_remove_plan(world, from, ids, n)
	local to = plan.to
	if to == from then
		return
	end

	local component_index = world.component_index
	for _, id in plan.ids_out :: { i53 } do
		local on_remove = component_index[id].on_remove
		if on_remove then
			on_remove(entity, id)
			if from ~= r.archetype then
				error(ON_REMOVE_STRUCTURAL_WARN)
			end
		end
	end

	entity_move(entity_index, entity, r, to)
end

local function world_new(DEBUG: boolean?)
	local eindex_dense_array = {} :: { i53 }
	local eindex_sparse_array = {} :: { record }

	local entity_index: entityindex = {
		dense_array = eindex_dense_array,
		sparse_array = eindex_sparse_array,
		alive_count = 0,
		max_id = 0,
	}

	-- NOTE(marcus): with the way the component index is accessed, we want to
	-- ensure that components range has fast access.
	local component_index = table.create(EcsRest) :: Map<i53, componentrecord>

	local archetype_index = {} :: { [string]: archetype }
	local archetypes = {} :: Map<i53, archetype>
	local archetype_edges = {} :: { [number]: { [i53]: archetype } }

	local observable = {}

	type Signal = { [i53]: { Listener<any> } }

	local signals = {
		added = {} :: Signal,
		changed = {} :: Signal,
		removed = {} :: Signal
	}

	-- We need to cache the moment the world is registered, that way
	-- `world:component` will not pollute the global registration of components.
	local max_component_id = ecs_max_component_id

	local world = {
		archetype_edges = archetype_edges,
		archetype_edges_exclusive_in = {},

		component_index = component_index,
		entity_index = entity_index,
		ROOT_ARCHETYPE = nil :: any,

		archetypes = archetypes,
		archetype_index = archetype_index,
		max_archetype_id = 0,
		max_component_id = ecs_max_component_id,

		observable = observable,
		signals = signals,
	} :: world

	local ROOT_ARCHETYPE = archetype_create(world, {}, "")
	world.ROOT_ARCHETYPE = ROOT_ARCHETYPE

	local function entity_index_try_get_any(entity: i53): record?
		local r = eindex_sparse_array[ECS_ENTITY_T_LO(entity)]
		return r
	end

	local function inner_archetype_move(
		entity: i53,
		dst: archetype,
		dst_row: i24,
		src: archetype,
		src_row: i24
	)
		-- Same as archetype_move at module level; inlined here for speed (a call
		-- to the module-level one measured 4-8% slower). Keep the two in sync.
		local src_entities = src.entities
		local dst_entities = dst.entities
		-- the last destination first, then every destination seen before
		local s = src :: any
		local plan
		if s.move_dst == dst then
			plan = s.move_plan
		else
			local plans = s.move_plans
			plan = plans and plans[dst] or archetype_move_plan(src, dst)
			s.move_dst = dst
			s.move_plan = plan
		end

		local src_last = #src_entities
		-- If the entity is the last row in the archetype then swapping it would be meaningless.
		if src_row ~= src_last then
			for k = 1, #plan, 2 do
				local src_column = plan[k]
				local dst_column = plan[k + 1]
				if dst_column then
					dst_column[dst_row] = src_column[src_row]
				end
				src_column[src_row] = src_column[src_last]
				src_column[src_last] = nil
			end

			-- Move the entity from the source to the destination archetype.
			-- Because we have swapped columns we now have to update the records
			-- corresponding to the entities' rows that were swapped.

			local e2 = src_entities[src_last]
			src_entities[src_row] = e2

			local sparse_array = entity_index.sparse_array
			local record2 = sparse_array[ECS_ID(e2)]
			record2.row = src_row
		else
			for k = 1, #plan, 2 do
				local src_column = plan[k]
				local dst_column = plan[k + 1]
				if dst_column then
					dst_column[dst_row] = src_column[src_row]
				end
				src_column[src_last] = nil
			end
		end

		src_entities[src_last] = nil
		dst_entities[dst_row] = entity
	end

	local function inner_entity_move(
		entity: i53,
		record: record,
		to: archetype
	)
		local sourceRow = record.row
		local from = record.archetype
		if to == ROOT_ARCHETYPE then
			-- ROOT_ARCHETYPE stores no rows: a component-less entity keeps row 0.
			archetype_delete(entity_index, from, sourceRow)
			record.archetype = to
			record.row = 0
			return
		end
		local dst_row = archetype_append(entity, to)
		inner_archetype_move(entity, to, dst_row, from, sourceRow)
		record.archetype = to
		record.row = dst_row
	end

	-- local function entity_index_try_get(entity: number): Record?
	-- 	local r = entity_index_try_get_any(entity)
	-- 	if r then
	-- 		local r_dense = r.dense
	-- 		if r_dense > entity_index.alive_count then
	-- 			return nil
	-- 		end
	-- 		if eindex_dense_array[r_dense] ~= entity then
	-- 			return nil
	-- 		end
	-- 	end
	-- 	return r
	-- end

	local function entity_index_try_get_unsafe(entity: i53): record?
		local eindex_sparse_array = eindex_sparse_array
		local eindex_dense_array = eindex_dense_array
		local r = eindex_sparse_array[ECS_ENTITY_T_LO(entity)]
		if r then
			local r_dense = r.dense
			-- if r_dense > entity_index.alive_count then
			-- 	return nil
			-- end
			if eindex_dense_array[r_dense] ~= entity then
				return nil
			end
		end
		return r
	end

	local function exclusive_traverse_add(
		archetype: archetype,
		cr: number,
		id: i53
	)
		local edge = archetype_edges[archetype.id]
		local to = edge[id]
		if not to then
			local dst = table.clone(archetype.types)
			dst[cr] = id
			to = archetype_ensure(world, dst)
			edge[id] = to
			-- No reverse edge exists for this swap; record it so that
			-- archetype_destroy(to) can drop the edge instead of leaving it stale.
			local exclusive_in = world.archetype_edges_exclusive_in
			local incoming = exclusive_in[to.id]
			if not incoming then
				incoming = {}
				exclusive_in[to.id] = incoming
			end
			incoming[archetype] = id
		end
		return to
	end

	local function world_set(world: world, entity: i53, id: i53, data): ()
		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return
		end

		local src = record.archetype
		local column = src.columns_map[id]
		if column then
			local idr = component_index[id]
			column[record.row] = data

			-- If the archetypes are the same it can avoid moving the entity
			-- and just set the data directly.
			local on_change = idr.on_change
			if on_change then
				on_change(entity, id, data, src)
			end
		else
			local to: archetype
			local idr: componentrecord
			if ECS_IS_PAIR(id) then
				local first = ECS_PAIR_FIRST(id)
				local wc = ECS_PAIR(first, EcsWildcard)
				idr = component_index[wc]

				local edge = archetype_edges[src.id]
				to = edge[id]
				if to == nil then
					if idr and (bit32.btest(idr.flags, ECS_ID_IS_EXCLUSIVE) == true) then
						local cr = idr.records[src.id]
						if cr then
							local on_remove = idr.on_remove
							local id_types = src.types
							if on_remove then
								on_remove(entity, id_types[cr])
								if src ~= record.archetype then
									error(ON_REMOVE_STRUCTURAL_WARN)
								end
							end

							to = exclusive_traverse_add(src, cr, id)
						end
					end

					if not to then
						to = find_archetype_with(world, id, src)
						if not idr then
							idr = component_index[wc]
						end
						edge[id] = to
						archetype_edges[(to :: Archetype).id][id] = src
					end
				else
					if bit32.btest(idr.flags, ECS_ID_IS_EXCLUSIVE) then
						local on_remove = idr.on_remove
						if on_remove then
							local cr = idr.records[src.id]
							if cr then
								local id_types = src.types
								on_remove(entity, id_types[cr])
								if src ~= record.archetype then
									error(ON_REMOVE_STRUCTURAL_WARN)
								end
							end
						end
					end
				end
			else
				local edges = archetype_edges
				local edge = edges[src.id]

				to = edge[id]
				if not to then
					to = find_archetype_with(world, id, src)
					edge[id] = to
					edges[to.id][id] = src
				end
				idr = component_index[id]
			end

			local ROOT_ARCHETYPE = ROOT_ARCHETYPE
			local src_is_root_archetype = src == ROOT_ARCHETYPE
			if not src_is_root_archetype then
				-- If there was a previous archetype, then the entity needs to move the archetype
				inner_entity_move(entity, record, to)
			else
				new_entity(entity, record, to)
			end

			column = to.columns_map[id]
			column[record.row] = data

			local on_add = idr.on_add
			if on_add then
				on_add(entity, id, data, src)
			end
		end
	end

	local function world_add(
		world: world,
		entity: i53,
		id: i53
	): ()
		local record = entity_index_try_get_unsafe(entity :: number)
		if not record then
			return
		end

		local src = record.archetype
		if src.columns_map[id] then
			return
		end
		local to: archetype
		local idr: componentrecord

		if ECS_IS_PAIR(id) then
			local first = ECS_PAIR_FIRST(id)
			local wc = ECS_PAIR(first, EcsWildcard)
			idr = component_index[wc]

			local edge = archetype_edges[src.id]
			to = edge[id]
			if to == nil then
				if idr and (bit32.btest(idr.flags, ECS_ID_IS_EXCLUSIVE) == true) then
					local cr = idr.records[src.id]
					if cr then
						local on_remove = idr.on_remove
						local id_types = src.types
						if on_remove then
							on_remove(entity, id_types[cr])
							if src ~= record.archetype then 
								error(ON_REMOVE_STRUCTURAL_WARN)
							end
						end

						to = exclusive_traverse_add(src, cr, id)
					end
				end

				if not to then
					to = find_archetype_with(world, id, src)
					if not idr then
						idr = component_index[wc]
					end
					edge[id] = to
					archetype_edges[(to :: Archetype).id][id] = src
				end
			else
				if bit32.btest(idr.flags, ECS_ID_IS_EXCLUSIVE) then
					local on_remove = idr.on_remove
					if on_remove then
						local cr = idr.records[src.id]
						if cr then
							local id_types = src.types
							on_remove(entity, id_types[cr])
							local arche = record.archetype
							if src ~= arche then
								id_types = arche.types
								cr = idr.records[arche.id]
								to = exclusive_traverse_add(arche, cr, id)
							end
						end
					end
				end
			end
		else
			local edges = archetype_edges
			local edge = edges[src.id]

			to = edge[id]
			if not to then
				to = find_archetype_with(world, id, src)
				edge[id] = to
				edges[to.id][id] = src
			end
			idr = component_index[id]
		end

		local ROOT_ARCHETYPE = ROOT_ARCHETYPE
		local src_is_root_archetype = src == ROOT_ARCHETYPE
		if not src_is_root_archetype then
			-- Inline the hot add path. Keep row swaps and column transfers in sync
			-- with inner_archetype_move. Hooks above may have changed the source.
			local from = record.archetype
			if to == ROOT_ARCHETYPE then
				inner_entity_move(entity, record, to)
			else
				local src_row = record.row
				local src_entities = from.entities
				local dst_entities = to.entities
				local dst_row = #dst_entities + 1
				dst_entities[dst_row] = entity
				local s = from :: any
				local plan
				if s.move_dst == to then
					plan = s.move_plan
				else
					local plans = s.move_plans
					plan = plans and plans[to] or archetype_move_plan(from, to)
					s.move_dst = to
					s.move_plan = plan
				end
				local src_last = #src_entities
				if src_row ~= src_last then
					for k = 1, #plan, 2 do
						local src_column = plan[k]
						local dst_column = plan[k + 1]
						if dst_column then
							dst_column[dst_row] = src_column[src_row]
						end
						src_column[src_row] = src_column[src_last]
						src_column[src_last] = nil
					end
					local e2 = src_entities[src_last]
					src_entities[src_row] = e2
					entity_index.sparse_array[ECS_ID(e2)].row = src_row
				else
					for k = 1, #plan, 2 do
						local src_column = plan[k]
						local dst_column = plan[k + 1]
						if dst_column then
							dst_column[dst_row] = src_column[src_row]
						end
						src_column[src_last] = nil
					end
				end
				src_entities[src_last] = nil
				record.archetype = to
				record.row = dst_row
			end
		else
			if #to.types > 0 then
				new_entity(entity, record, to)
			end
		end

		local on_add = idr.on_add

		if on_add then
			on_add(entity, id, nil, src)
		end
	end

	local function world_get(world: world, entity: i53,
		a: i53, b: i53?, c: i53?, d: i53?, e: i53?): ...any
		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return nil
		end

		local archetype = record.archetype

		local columns_map = archetype.columns_map
		local row = record.row

		local va = fetch(a, columns_map, row)

		if not b then
			return va
		elseif not c then
			return va, fetch(b, columns_map, row)
		elseif not d then
			return va, fetch(b, columns_map, row), fetch(c, columns_map, row)
		elseif not e then
			return va, fetch(b, columns_map, row), fetch(c, columns_map, row), fetch(d, columns_map, row)
		else
			error("args exceeded")
		end
	end

	type Listener<T> =
		& ((e: i53, id: i53, value: T, oldarchetype: archetype) -> ())
		& ((e: i53, id: i53, delete: boolean?) -> ())

	-- Listener arrays are copy-on-write: connect and disconnect publish a new
	-- array, so a dispatch already running keeps iterating the one it started
	-- with and never skips a listener.
	local function signal_connect(
		listeners_by_id: Signal,
		hook: i53,
		field: "on_add" | "on_change" | "on_remove",
		component: i53,
		fn: Listener<any>
	): () -> ()
		local listeners = listeners_by_id[component]
		if not listeners then
			listeners = {}
			local existing_hook = world_get(world, component, hook) :: Listener<any>?
			if existing_hook then
				table.insert(listeners, existing_hook)
			end
			listeners_by_id[component] = listeners

			local dispatch
			if hook == EcsOnRemove then
				dispatch = function(entity, id, delete)
					for _, listener in listeners_by_id[component] :: { any } do
						listener(entity, id, delete)
					end
				end
			else
				dispatch = function(entity, id, value, oldarchetype)
					for _, listener in listeners_by_id[component] do
						listener(entity, id, value, oldarchetype)
					end
				end
			end

			-- Records created before this call read the hook once at creation, so
			-- patch the plain record and every pair record of the component.
			local idr = component_index[component]
			if idr then
				(idr :: any)[field] = dispatch
			end
			local idr_pair = component_index[ECS_PAIR(component, EcsWildcard)]
			if idr_pair then
				local wildcard_pairs = idr_pair.wildcard_pairs
				if wildcard_pairs then
					for _, cr in wildcard_pairs do
						(cr :: any)[field] = dispatch
					end
				end
				(idr_pair :: any)[field] = dispatch
			end

			world_set(world, component, hook, dispatch)
		end
		listeners = table.clone(listeners)
		table.insert(listeners, fn)
		listeners_by_id[component] = listeners

		return function()
			local current = listeners_by_id[component]
			local i = table.find(current, fn)
			assert(i, "Listener not found, maybe you tried to disconnect it twice")
			current = table.clone(current)
			local n = #current
			current[i] = current[n]
			current[n] = nil
			listeners_by_id[component] = current
		end
	end

	world.added = function<T>(_: world, component: i53, fn: Listener<T>)
		return signal_connect(signals.added, EcsOnAdd, "on_add", component, fn)
	end

	world.changed = function<T>(_: world, component: i53, fn: Listener<T>)
		return signal_connect(signals.changed, EcsOnChange, "on_change", component, fn)
	end

	world.removed = function<T>(_: world, component: i53, fn: (i53, i53, boolean?) -> ())
		return signal_connect(signals.removed, EcsOnRemove, "on_remove", component, fn :: any)
	end

	local function world_has(world: World, entity: i53,
		a: i53, b: i53?, c: i53?, d: i53?, e: i53?): boolean

		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return false
		end

		local archetype = record.archetype
		if not archetype then
			return false
		end

		local columns_map = archetype.columns_map

		return columns_map[a] ~= nil and
			(b == nil or columns_map[b] ~= nil) and
			(c == nil or columns_map[c] ~= nil) and
			(d == nil or columns_map[d] ~= nil) and
			(e == nil or error("args exceeded"))
	end

	local function world_target(world: world, entity: i53, relation: i53, index: number?): i53?
		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return nil
		end

		local archetype = record.archetype
		if not archetype then
			return nil
		end

		local r = ECS_PAIR(relation, EcsWildcard)
		local idr = world.component_index[r]

		if not idr then
			return nil
		end

		local archetype_id = archetype.id
		local count = idr.counts[archetype_id]
		if not count then
			return nil
		end

		local nth = index or 0

		if nth >= count then
			return nil
		end

		nth = archetype.types[nth + idr.records[archetype_id]]

		if not nth then
			return nil
		end

		return entity_index_get_alive(world.entity_index,
		    ECS_PAIR_SECOND(nth))
	end

	local NOOP = NOOP :: () -> i53

	local function world_targets(world: world, entity: i53, relation: i53): () -> i53?
		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return NOOP
		end

		local archetype = record.archetype
		if not archetype then
			return NOOP
		end

		local r = ECS_PAIR(relation, EcsWildcard)
		local ct_idx = world.component_index
		local idr = ct_idx[r]

		if not idr then
			return NOOP
		end

		local archetype_id = archetype.id
		local count = idr.counts[archetype_id]
		if not count then
			return NOOP
		end

		local nth = idr.records[archetype_id]
		local end_count = nth + count

		local archetype_types = archetype.types
		local sparse_array = entity_index.sparse_array
		local dense_array = entity_index.dense_array

		return function(): i53?
			if nth == end_count then
				return nil
			end
			local target = dense_array[sparse_array[ECS_PAIR_SECOND(archetype_types[nth])].dense]
			nth += 1
			return target
		end
	end

	local function world_parent(world: world, entity: i53): i53?
		return world_target(world, entity, EcsChildOf, 0)
	end

	local function world_remove(world: world, entity: i53, id: i53)
		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return
		end
		local from = record.archetype

		if from.columns_map[id] then
			local idr = world.component_index[id]
			local on_remove = idr.on_remove

			if on_remove then
				on_remove(entity, id)
			end

			local to = archetype_traverse_remove(world, id, record.archetype)

			inner_entity_move(entity, record, to)
		end
	end

	-- Frees the entity's id: swaps it out of the alive part of the dense array
	-- and leaves the next generation in its free-list slot.
	local function entity_index_free(entity: i53, record: record)
		local dense = record.dense
		local i_swap = entity_index.alive_count
		entity_index.alive_count = i_swap - 1

		local e_swap = eindex_dense_array[i_swap]
		local r_swap = eindex_sparse_array[ECS_ID(e_swap)]
		r_swap.dense = dense
		record.archetype = ROOT_ARCHETYPE
		record.row = 0
		record.dense = i_swap

		eindex_dense_array[dense] = e_swap
		eindex_dense_array[i_swap] = ECS_GENERATION_INC(entity)
	end

	-- Entities whose relationship cleanup is running (see world_delete).
	local deleting: { [i53]: true } = {}

	-- Runs the entity's OnRemove hooks (delete = true) and drops its row.
	local function world_delete_own_components(entity: i53, record: record)
		local archetype = record.archetype
		if archetype == ROOT_ARCHETYPE then
			return
		end
		-- NOTE(marcus): It is important to remove the data and invoke
		-- the hooks before the archetype and certain component records are
		-- invalidated or else it will have a nasty runtime error.
		for _, id in archetype.types do
			local on_remove = component_index[id].on_remove
			if on_remove then
				on_remove(entity, id, true)
			end
		end
		archetype_delete(entity_index, record.archetype, record.row)
		record.archetype = ROOT_ARCHETYPE
		record.row = 0
	end

	local function world_delete(world: world, entity: i53)
		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return
		end

		local component_index = world.component_index
		local archetypes = world.archetypes

		local idr: componentrecord?, idr_t: componentrecord?, idr_r: componentrecord?
		if record.used_as_id or entity_index.used_as_id_unindexed then
			idr = component_index[entity]
			idr_t = component_index[ECS_PAIR(EcsWildcard, entity)]
			idr_r = component_index[ECS_PAIR(entity, EcsWildcard)]
			if not (idr or idr_t or idr_r) then
				record.used_as_id = nil
			end
		end

		if not (idr or idr_t or idr_r) then
			-- Hot path, world_delete_own_components inlined: nothing refers to
			-- the entity.
			local archetype = record.archetype
			if archetype ~= ROOT_ARCHETYPE then
				for _, id in archetype.types do
					local on_remove = component_index[id].on_remove
					if on_remove then
						on_remove(entity, id, true)
					end
				end
				archetype_delete(entity_index, record.archetype, record.row)
			end
			entity_index_free(entity, record)
			return
		end

		if deleting[entity] then
			-- Re-entered through a relationship cycle: leave the archetype now so
			-- the outer cascade can finish; the outer call frees the id.
			world_delete_own_components(entity, record)
			return
		end
		deleting[entity] = true

		-- Dependents are cleaned up before the entity's own components, so
		-- OnRemove runs for children before parents (how_to/110_hooks.luau).
		-- If the entity's own archetype refers to the entity, its row goes
		-- first instead, so the cascade below cannot reach the entity itself.
		local columns_map = record.archetype.columns_map
		local self_ref = (idr ~= nil and columns_map[entity] ~= nil)
			or (idr_t ~= nil and columns_map[ECS_PAIR(EcsWildcard, entity)] ~= nil)
			or (idr_r ~= nil and columns_map[ECS_PAIR(entity, EcsWildcard)] ~= nil)
		if self_ref then
			world_delete_own_components(entity, record)
		end

		--[[
			It is important to note that `world_delete` uses a depth-first
			traversal that prunes the children of the entity before their
			parents. archetypes can be destroyed and removed from component
			records while we're still iterating over those records. The
			recursive nature of this function entails that archetype ids can be
			removed from component records (idr_t.records, idr.records and
			idr_r.records) while that collection is still being iterated over.
			If we try to look up an archetype by ID after it has been destroyed,
			we get nil. This is hard to debug because the removal happens deep
			in the opaque call stack. Essentially the entry is removed on a
			first come first serve basis.

			The solution is to separate processing from cleanup. We first iterate
			over the archetypes to process entities (move them, call hooks, etc.),
			but do not destroy the archetypes yet. Then we iterate again to destroy
			the archetypes, but check if they still exist (archetypes[archetype_id]
			is not nil) before destroying. This handles the case where recursive
			world_delete calls have already destroyed some archetypes.

										- Marcus
		]]
		if idr then
			local flags = idr.flags
			if (bit32.btest(flags, ECS_ID_DELETE) == true) then
				for archetype_id in idr.records do
					local idr_archetype = archetypes[archetype_id]

					local entities = idr_archetype.entities
					local n = #entities
					for i = n, 1, -1 do
						world_delete(world, entities[i])
					end
					archetype_destroy(world, idr_archetype)
				end
			else
				local on_remove = idr.on_remove
				if on_remove then
					for archetype_id in idr.records do
						local idr_archetype = archetypes[archetype_id]
						local to = archetype_traverse_remove(world, entity, idr_archetype)
						local entities = idr_archetype.entities
						local n = #entities
						for i = n, 1, -1 do
							local e = entities[i]
							on_remove(e, entity)
							local r = eindex_sparse_array[ECS_ID(e :: number)]
							local from = r.archetype
							if from ~= idr_archetype then
								to = archetype_traverse_remove(world, entity, from)
							end
							inner_entity_move(e, r, to)
						end
						archetype_destroy(world, idr_archetype)
					end
				else
					for archetype_id in idr.records do
						local idr_archetype = archetypes[archetype_id]
						local to = archetype_traverse_remove(world, entity, idr_archetype)
						local entities = idr_archetype.entities
						local n = #entities
						for i = n, 1, -1 do
							local e = entities[i]
							inner_entity_move(e, eindex_sparse_array[ECS_ID(e :: number)], to)
						end
						archetype_destroy(world, idr_archetype)
					end
				end
			end
		end

		if idr_t then
			local to_remove = {} :: { [i53]: componentrecord }
			local cache = idr_t.cache
			for i = #cache, 1, -1 do 
				local archetype_id = cache[i]
				local idr_t_archetype = archetypes[archetype_id]
				if not idr_t_archetype then
					continue
				end
				local idr_t_types = idr_t_archetype.types
				local entities = idr_t_archetype.entities
                local deleted_any  = false
                local remove_count = 0

				for _, id in idr_t_types do
					if not ECS_IS_PAIR(id) then
						continue
					end
					local object = entity_index_get_alive(entity_index, ECS_PAIR_SECOND(id))
					if object ~= entity then
						continue
					end
					local id_record = component_index[id]
					local has_delete = bit32.btest(id_record.flags, ECS_ID_DELETE_TARGET)
					if has_delete then
						deleted_any = true
						break
					else
                        to_remove[id] = id_record
                        remove_count += 1
					end
				end

				if deleted_any then
					for row = #entities, 1, -1 do
						world_delete(world, entities[row])
					end
					archetype_destroy(world, idr_t_archetype)
					continue
				end
				if remove_count == 1 then
					local id, id_record = next(to_remove)
					local to = archetype_traverse_remove(world, id::i53, idr_t_archetype)
					local on_remove = id_record.on_remove
					for row = #entities, 1, -1 do
						local child = entities[row]
						local r = entity_index_try_get_unsafe(child)::record
						local dst = to
						if on_remove then
							on_remove(child, id :: i53)
						end
						inner_entity_move(child, r, dst)
					end
					archetype_destroy(world, idr_t_archetype)
				else
					local dst_types = table.clone(idr_t_archetype.types)
					for id in to_remove do
						table.remove(dst_types, table.find(dst_types, id))
					end
					
					local dst = archetype_ensure(world, dst_types)
					
					for row = #entities, 1, -1 do
						local child = entities[row]
						local r = entity_index_try_get_unsafe(child) :: record
						for id, component_record in to_remove do
							local on_remove = component_record.on_remove
							if on_remove then
								on_remove(child, id)
							end
						end
						inner_entity_move(child, r, dst)
					end
					archetype_destroy(world, idr_t_archetype)
				end

				table.clear(to_remove)
			end
		end

		if idr_r then
			local archetype_ids = idr_r.records
			local flags = idr_r.flags
			local has_delete_policy = bit32.btest(flags, ECS_ID_DELETE)
			if has_delete_policy then
				for archetype_id in archetype_ids do
					local idr_r_archetype = archetypes[archetype_id]
					local entities = idr_r_archetype.entities
					local n = #entities
					for i = n, 1, -1 do
						world_delete(world, entities[i])
					end
					archetype_destroy(world, idr_r_archetype)
				end
			else
				local counts = idr_r.counts
				local records = idr_r.records
				for archetype_id in archetype_ids do
					local idr_r_archetype = archetypes[archetype_id]
					-- local node = idr_r_archetype
					local entities = idr_r_archetype.entities
					local tr = records[archetype_id]
					local tr_count = counts[archetype_id]
					local idr_r_types = idr_r_archetype.types
					local dst = table.clone(idr_r_types)
					for i = tr, tr + tr_count - 1 do
						local id = idr_r_types[i]
						local at = table.find(dst, id)
						if at then
							table.remove(dst, at)
						end
						-- node = archetype_traverse_remove(world, id, node)
						local on_remove = component_index[id].on_remove
						if on_remove then
							-- NOTE(marcus): Since hooks can move the entities
							-- assumptions about which archetype it jumps to is
							-- diminished. We assume that people who delete
							-- relation will never have hooks on them.
							for _, entity in entities do
								on_remove(entity, id)
							end
						end
					end

					local node = archetype_ensure(world, dst)

					for i = #entities, 1, -1 do
						local e = entities[i]
						local r = entity_index_try_get_unsafe(e) :: record
						inner_entity_move(e, r, node)
					end
					archetype_destroy(world, idr_r_archetype)
				end
			end
		end

		deleting[entity] = nil
		if eindex_dense_array[record.dense] ~= entity then
			-- a hook in the cascade already deleted this entity
			return
		end
		if not self_ref then
			world_delete_own_components(entity, record)
		end
		entity_index_free(entity, record)
	end

	local function world_entity(world: world, entity: i53?): i53
		local sparse_array = eindex_sparse_array
		local dense_array = eindex_dense_array

		if entity then
			local r = sparse_array[ECS_ID(entity)]
			if r then
				local dense = r.dense
				if dense ~= 0 and dense <= entity_index.alive_count then
					local alive = dense_array[dense]
					if alive == entity then
						return entity
					end
					-- POLICY (pending owner decision): another generation of this
					-- index is alive. It is deleted first (its OnRemove hooks run
					-- with delete = true) and then the requested id is created.
					-- To reject the request instead, replace this line with an error.
					world_delete(world, alive)
				end
			end
			return entity_index_ensure_inner(entity_index, entity, ROOT_ARCHETYPE)
		end

		local alive_count = entity_index.alive_count
		local max_id = entity_index.max_id
		local next_count = alive_count + 1
		if alive_count < max_id then
			entity = dense_array[next_count]
			if entity then
				if entity_index.range_begin == nil or entity_index_in_range(entity_index, entity) then
					entity_index.alive_count = next_count
					return entity
				end
				entity_index_park_free(entity_index, next_count)
			end
		end
		local id = max_id + 1
		local range_end = entity_index.range_end
		ecs_assert(range_end == nil or id < range_end, ECS_INTERNAL_ERROR_INCOMPATIBLE_ENTITY)
		entity_index.max_id = id
		entity_index.alive_count = next_count
		dense_array[next_count] = id
		sparse_array[id] = { dense = next_count, row = 0, archetype = ROOT_ARCHETYPE }
		return id
	end

	local function world_clear(world: world, entity: i53)
		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return
		end

		local archetype = record.archetype
		if archetype == ROOT_ARCHETYPE then
			return
		end
		for _, id in archetype.types do
			local idr = component_index[id]
			local on_remove = idr.on_remove
			if on_remove then
				on_remove(entity, id)
			end
		end
		archetype_delete(entity_index, record.archetype, record.row)
		record.archetype = ROOT_ARCHETYPE
		record.row = 0
	end

	-- True while any generation of the entity's index is alive.
	local function world_exists(world: world, entity: i53): boolean
		local r = entity_index_try_get_any(entity)
		if not r then
			return false
		end
		local dense = r.dense
		return dense ~= 0 and dense <= entity_index.alive_count
	end

	local function world_contains(world: world, entity: i53): boolean
		return entity_index_is_alive(entity_index, entity)
	end

	local function world_cleanup(world: world)
		for _, archetype in archetypes do
			if #archetype.entities == 0 then
				archetype_destroy(world, archetype)
			end
		end

		local new_archetypes = {}
		local new_archetype_map = {}

		for index, archetype in archetypes do
			new_archetypes[index] = archetype
			new_archetype_map[archetype.type] = archetype
		end

		archetypes = new_archetypes
		archetype_index = new_archetype_map

		world.archetypes = new_archetypes
		world.archetype_index = new_archetype_map
	end

	local function world_component(world: world): i53
		-- world.max_component_id is shared with jecs.new_low_id.
		local id = world.max_component_id + 1
		if id > HI_COMPONENT_ID then
			-- IDs are partitioned into ranges because component IDs are not nominal,
			-- so it needs to error when IDs intersect into the entity range.
			error("Too many components, consider using world:entity() instead to create components.")
		end
		world.max_component_id = id
		world_add(world, id, EcsComponent)

		return id
	end

	world.entity = world_entity
	world.query = world_query :: any
	world.remove = world_remove
	world.clear = world_clear
	-- world.purge = world_purge
	world.delete = world_delete
	world.component = world_component
	world.add = world_add
	world.set = world_set
	world.get = world_get :: any
	world.has = world_has :: any
	world.target = world_target
	world.targets = world_targets
	world.parent = world_parent
	world.contains = world_contains
	world.exists = world_exists
	world.cleanup = world_cleanup
	world.each = world_each
	world.children = world_children
	world.range = world_range

	if DEBUG then
		-- NOTE(marcus): Make it easy to grep the debug functions and
		-- being able to read the specification, without having to look
		-- at the implementation to understand invariants.

		local DEBUG_DELETING_ENTITY
		local function DEBUG_IS_DELETING_ENTITY(entity: i53)
			if DEBUG_DELETING_ENTITY == entity then
				error([[
					Tried to make structural changes while the entity is in process
					of being deleted. You called this function inside of the
					OnRemove hook, but the entity is going to remove all of its
					components making this operation moot.
				]], 2)
			end
		end

		local function DEBUG_IS_INVALID_ENTITY(entity: i53)
			local entity_id = ECS_ID(entity)
			local r = eindex_sparse_array[entity_id]
			local canonical_entity = eindex_dense_array[r.dense]

			if canonical_entity ~= entity then
				error([[
					This Entity handle has an outdated generation. You are
					probably holding onto an entity that you got from outside the ECS
				]], 2)
			end
		end

		local function DEBUG_ID_IS_INVALID(id: number)
			if ECS_IS_PAIR(id) then
				if ECS_ID_IS_WILDCARD(id) then
					error([[
						You tried to pass in a wildcard pair. This is strictly
						forbidden. You probably want to iterate the targets and
						remove them one by one. You can also populate a list of
						targets to remove and use jecs.bulk_remove.
					]], 2)
				end
				local first = ecs_pair_first(world, id)
				local second = ecs_pair_second(world, id)

				assert(world:contains(first), `The first element of the pair is invalid because it is not alive in the entity index. You might be holding onto an outdated handle or may have forward declared ids via jecs.component() and jecs.tag(). In the latter case, ensure that their calls precede jecs.world() or otherwise they will not register correctly`)
				assert(world:contains(second), `The second element of the pair is invalid because it is not alive in the entity index. You might be holding onto an outdated handle or may have forward declared ids via jecs.component() and jecs.tag(). In the latter case, ensure that their calls precede jecs.world() or otherwise they will not register correctly`)
			else
				assert(world:contains(id), `The component in your parameters is invalid because it is not alive in the entity index. You might be holding onto an outdated handle or may have forward declared ids via jecs.component() and jecs.tag(). In the latter case, ensure that their calls precede jecs.world() or otherwise they will not register correctly`)
			end
		end

		-- Traits are read once, when an id's component record is created, so a
		-- trait added to an id that is already in use would be silently ignored.
		local function DEBUG_TRAIT_AFTER_USE(entity: i53, id: i53)
			local is_trait = id == EcsOnAdd or id == EcsOnChange or id == EcsOnRemove or id == EcsExclusive
				or (ECS_IS_PAIR(id) and (ECS_PAIR_FIRST(id) == EcsOnDelete or ECS_PAIR_FIRST(id) == EcsOnDeleteTarget))
			if is_trait and (component_index[entity] or component_index[ECS_PAIR(entity, EcsWildcard)]) then
				error([[
					This trait (OnAdd/OnChange/OnRemove hook, Exclusive, OnDelete or
					OnDeleteTarget) is added to an id that is already in use. Traits
					are read when the id is first used, so it would have no effect on
					entities that already have the id. Add traits before using the id.
				]], 3)
			end
		end

		-- NOTE(marcus): I have to save the old function and overriding the
		-- upvalue in order to actually allow cascaded deletions to also be
		-- checked by our program because we use the world_delete ptr internally.
		local canonical_world_delete = world_delete
		local function world_delete_checked(world: world, entity: i53)
			DEBUG_IS_INVALID_ENTITY(entity)
			-- cascades nest: restore the outer entity when the inner one is done
			local outer = DEBUG_DELETING_ENTITY
			DEBUG_DELETING_ENTITY = entity
			canonical_world_delete(world, entity)
			DEBUG_DELETING_ENTITY = outer
		end
		world_delete = world_delete_checked
		world.delete = world_delete_checked

		local function world_remove_checked(world: world, entity: i53, id: i53)
			DEBUG_IS_DELETING_ENTITY(entity)
			DEBUG_IS_INVALID_ENTITY(entity)
			DEBUG_ID_IS_INVALID(id)

			world_remove(world, entity, id)
		end
		local function world_add_checked(world: world, entity: i53, id: i53)
			DEBUG_IS_DELETING_ENTITY(entity)
			DEBUG_IS_INVALID_ENTITY(entity)
			DEBUG_ID_IS_INVALID(id)
			DEBUG_TRAIT_AFTER_USE(entity, id)

			world_add(world, entity, id)
		end
		local function world_set_checked(world: world, entity: i53, id: i53, value: any)
			DEBUG_IS_DELETING_ENTITY(entity)
			DEBUG_IS_INVALID_ENTITY(entity)
			DEBUG_ID_IS_INVALID(id)
			DEBUG_TRAIT_AFTER_USE(entity, id)

			world_set(world, entity, id, value)
		end
		world.remove = world_remove_checked
		world.add = world_add_checked
		world.set = world_set_checked
	end

	for i = 1, EcsRest do
		ENTITY_INDEX_NEW_ID(world)
	end

	for i = 1, max_component_id do
		world_add(world, i, EcsComponent)
	end

	world_add(world, EcsName, EcsComponent)
	world_add(world, EcsOnChange, EcsComponent)
	world_add(world, EcsOnAdd, EcsComponent)
	world_add(world, EcsOnRemove, EcsComponent)
	world_add(world, EcsWildcard, EcsComponent)
	world_add(world, EcsRest, EcsComponent)

	world_set(world, EcsOnAdd, EcsName, "jecs.OnAdd")
	world_set(world, EcsOnRemove, EcsName, "jecs.OnRemove")
	world_set(world, EcsOnChange, EcsName, "jecs.OnChange")
	world_set(world, EcsWildcard, EcsName, "jecs.Wildcard")
	world_set(world, EcsChildOf, EcsName, "jecs.ChildOf")
	world_set(world, EcsComponent, EcsName, "jecs.Component")

	world_set(world, EcsOnDelete, EcsName, "jecs.OnDelete")
	world_set(world, EcsOnDeleteTarget, EcsName, "jecs.OnDeleteTarget")

	world_set(world, EcsDelete, EcsName, "jecs.Delete")
	world_set(world, EcsRemove, EcsName, "jecs.Remove")
	world_set(world, EcsName, EcsName, "jecs.Name")
	world_set(world, EcsRest, EcsRest, "jecs.Rest")

	world_add(world, EcsChildOf, ECS_PAIR(EcsOnDeleteTarget, EcsDelete))
	world_add(world, EcsChildOf, EcsExclusive)

	world_add(world, EcsOnDelete, EcsExclusive)
	world_add(world, EcsOnDeleteTarget, EcsExclusive)

	for i = EcsRest + 1, ecs_max_tag_id do
		ENTITY_INDEX_NEW_ID(world)
	end

	for i, bundle in ecs_metadata do
		for ty, value in bundle do
			if value == NULL then
				world_add(world, i, ty)
			else
				world_set(world, i, ty, value)
			end
		end
	end

	return world
end

local function ecs_is_tag(world: world, entity: i53): boolean
	if ECS_IS_PAIR(entity) then
		return ecs_is_tag(world, ecs_pair_first(world, entity)) and ecs_is_tag(world, ecs_pair_second(world, entity))
	end
	local idr = world.component_index[entity]
	if idr then
		return bit32.btest(idr.flags, ECS_ID_IS_TAG)
	end
	return not WORLD_HAS(world, entity, EcsComponent)
end

local function ecs_entity_record(world: world, entity: i53)
	return entity_index_try_get(world.entity_index, entity)
end

local function entity_index_ensure(entity_index: entityindex, e: i53)
	return entity_index_ensure_inner(entity_index, e, nil)
end

local function new(world: world)
	local e = ENTITY_INDEX_NEW_ID(world)
	return e
end

-- Shares world.max_component_id with world:component(), so neither hands out
-- an id the other already returned.
local function new_low_id(world: world)
	local id = world.max_component_id + 1
	while id <= HI_COMPONENT_ID and WORLD_HAS(world, id, EcsComponent) do
		id += 1
	end
	if id > HI_COMPONENT_ID then
		return ENTITY_INDEX_NEW_ID(world)
	end
	world.max_component_id = id
	local entity_index = world.entity_index
	return entity_index_get_alive(entity_index, id)
		or entity_index_ensure_inner(entity_index, id, world.ROOT_ARCHETYPE)
end

local function new_w_id(world: world, id: i53)
	local e = ENTITY_INDEX_NEW_ID(world)
	world.add(world, e, id)
	return e
end

return {
	new = new,
	new_w_id = new_w_id,
	new_low_id = new_low_id,

	--- Create the world
	world = world_new :: (boolean?) -> World,
	World = {
		new = world_new
	},
	--- Create a preregistered ID (see more how_to/011_preregistering_components.luau)
	component = (ECS_COMPONENT :: any) :: <T>() -> Entity<T>,
	tag = (ECS_TAG :: any) :: () -> Entity<nil>,
	--- Give the preregistered ID some data (see more how_to/011_preregistering_components.luau)
	meta = (ECS_META :: any) :: <T, a>(id: Entity<T>, id: Component<a>, value: a?) -> Entity<T>,
	--- Check if the ID is a tag
	is_tag = (ecs_is_tag :: any) :: <T>(World, Component<T>) -> boolean,

	--- OnAdd Hook to detect added components (see more how_to/110_hooks.luau)
    OnAdd = (EcsOnAdd :: any) :: Component<<T>(entity: Entity, id: Id<T>, data: T) -> ()>,
    --- OnRemove Hook to detect removed components (see more how_to/110_hooks.luau)
	OnRemove = (EcsOnRemove :: any) :: Component<<T>(entity: Entity, id: Id<T>, delete: boolean?) -> ()>,
	--- OnChange Hook to detect mutations (see more how_to/110_hooks.luau)
	OnChange = (EcsOnChange :: any) :: Component<<T>(entity: Entity, id: Id<T>, data: T) -> ()>,
	--- Relationship to define the parent of an entity
	ChildOf = (EcsChildOf :: any) :: Entity<nil>,
	--- This marks an ID as a component and can therefore have data (see more how_to/010_how_components_work.luau)
	Component = (EcsComponent :: any) :: Entity<nil>,
	--- Used for querying relationships of any target (see more how_to/041_entity_relationships.luau)
	Wildcard = (EcsWildcard :: any) :: Component,
	--- Alias for jecs.Wildcard
	w = (EcsWildcard :: any) :: Component,
	--- OnDelete Cleanup condition (see more 100_cleanup_traits)
	OnDelete = (EcsOnDelete :: any) :: Entity<nil>,
	--- OnDeleteTarget Cleanup condition (see more 100_cleanup_traits)
	OnDeleteTarget = (EcsOnDeleteTarget :: any) :: Entity<nil>,
	--- Delete Cleanup action (see more 100_cleanup_traits)
	Delete = (EcsDelete :: any) :: Entity<nil>,
	--- Remove Cleanup action (see more 100_cleanup_traits)
	Remove = (EcsRemove :: any) :: Entity<nil>,
	--- This can be used to name your components with, either as some discriminant or for debugging purposes
	Name = (EcsName :: any) :: Component<string>,
	--- Used to mark whether a relationship is exclusive or not (see more 041_entity_relationships.luau)
	Exclusive = (EcsExclusive :: any) :: Entity<nil>,
	ArchetypeCreate = (EcsOnArchetypeCreate :: any) :: Entity<nil>,
	ArchetypeDelete = (EcsOnArchetypeDelete :: any) :: Entity<nil>,
	Rest = (EcsRest :: any) :: Entity<nil>,

	--- Create a pair between two components
	pair = ECS_PAIR :: <P, O>(first: Entity<P>, second: Entity<O>) -> Pair<P, O>,

	--- To check if a component is a pair
	IS_PAIR = ECS_IS_PAIR :: (pair: Component) -> boolean,
	ECS_PAIR_FIRST = ECS_PAIR_FIRST :: <P, O>(pair: Id<P>) -> Component<P>,
	ECS_PAIR_SECOND = ECS_PAIR_SECOND :: <P, O>(pair: Id<P>) -> Component<O>,
	--- Lookup the first element in a pair
	pair_first = ecs_pair_first :: <P, O>(world: World, pair: Id<P>) -> Component<P>,
	--- Lookup the second element in a pair
	pair_second = ecs_pair_second :: <P, O>(world: World, pair: Id<P>) -> Component<O>,
	entity_index_get_alive = entity_index_get_alive,

	archetype_append_to_records = archetype_append_to_records,
	id_record_ensure = id_record_ensure :: (World, Component) -> ComponentRecord,
	--- Grabs metadata on the component
	component_record = id_record_get :: (World, Component) -> ComponentRecord?,
	--- Grabs metadata on the entity
	record = ecs_entity_record :: (World, Entity<any>) -> Record,

	archetype_create = archetype_create :: (World, { Component }, string) -> Archetype,
	archetype_ensure = archetype_ensure :: (World, { Component }) -> Archetype,
	find_insert = find_insert,
	find_archetype_with = find_archetype_with :: (World, Component, Archetype) -> Archetype,
	find_archetype_without = find_archetype_without :: (World, Component, Archetype) -> Archetype,
	create_edge_for_remove = create_edge_for_remove,
	archetype_traverse_add = archetype_traverse_add :: (World, Component, Archetype) -> Archetype,
	archetype_traverse_remove = archetype_traverse_remove :: (World, Component, Archetype) -> Archetype,
	--- For bulk inserting components to an entity
	bulk_insert = ecs_bulk_insert :: (World, Entity, { Component }, { any }) -> (),
	--- For bulk removing components from an entity
	bulk_remove = ecs_bulk_remove :: (World, Entity, { Component }) -> (),

	entity_move = entity_move :: (EntityIndex, Entity, Record, Archetype) -> (),

	entity_index_try_get = entity_index_try_get :: (EntityIndex, Entity) -> Record?,
	entity_index_try_get_fast = entity_index_try_get_fast :: (EntityIndex, Entity) -> Record?,
	entity_index_try_get_any = entity_index_try_get_any :: (EntityIndex, Entity) -> Record,
	entity_index_is_alive = entity_index_is_alive :: (EntityIndex, Entity) -> boolean,
	entity_index_new_id = ENTITY_INDEX_NEW_ID :: (EntityIndex) -> Entity,
	entity_index_ensure = entity_index_ensure,

	Query = Query,

	query_iter = query_iter,
	query_iter_init = query_iter_init,
	query_with = query_with,
	query_without = query_without,
	query_archetypes = query_archetypes,
	query_match = query_match,

	find_observers = find_observers :: (World, Component, Component) -> { Observer },

	ECS_ID = ECS_ENTITY_T_LO :: (Entity) -> number,
	ECS_GENERATION_INC = ECS_GENERATION_INC :: (Entity) -> Entity,
	ECS_GENERATION = ECS_GENERATION :: (Entity) -> number,
	ECS_ID_IS_WILDCARD = ECS_ID_IS_WILDCARD,
	ECS_ID_IS_EXCLUSIVE = ECS_ID_IS_EXCLUSIVE,
	ECS_ID_DELETE = ECS_ID_DELETE,
	ECS_META_RESET = ECS_META_RESET,
	ECS_COMBINE = ECS_COMBINE :: (number, number) -> Entity,
	ECS_ENTITY_MASK = ECS_ENTITY_MASK,
}
