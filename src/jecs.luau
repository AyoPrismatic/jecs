--!strict
--!optimize 2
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
	columns_map: { [Component]: Column },
	owned_columns_map: { [Component]: Column }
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
		sort: (Cached_Query<T...>, (Archetype, Archetype) -> boolean) -> Cached_Query<T...>,

		ids: { Id<any> },
		filter_with: { Id<any> }?,
		filter_without: { Id<any> }?,
		archetypes_map: { [number]: number },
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
		archetypes: (Query<T...>, override: boolean?) -> { Archetype },
		cached: (Query<T...>) -> Cached_Query<T...>,
		has: (Query<T...>, Entity) -> boolean,
		sort: (Query<T...>, (Archetype, Archetype) -> boolean) -> Query<T...>,
		ids: { Id<any> },
		filter_with: { Id<any> }?,
		filter_without: { Id<any> }?,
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

export type QueryInner = {
	compatible_archetypes: { Archetype },
	archetypes_map: { [number]: number },
	ids: { Component },
	filter_with: { Component },
	filter_without: { Component },
	next: () -> (Entity, ...any),

	df: boolean?,
	df_with: { i53 }?,
	df_without: { i53 }?,
	df_frag_without: { i53 }?,
	df_only: boolean?,
	df_union_with: { i53 }?,
	df_union_without: { i53 }?,
}

type query = {
	compatible_archetypes: { archetype },
	archetypes_map: { [number]: number }?,
	ids: { i53 },
	filter_with: { i53 },
	filter_without: { i53 },
	next: () -> (i53, ...any),
	world: world,

	df: boolean?,
	df_with: { i53 }?,
	df_without: { i53 }?,
	df_frag_without: { i53 }?,
	df_only: boolean?,
	df_union_with: { i53 }?,
	df_union_without: { i53 }?,
}

export type observer = {
	callback: (archetype: archetype) -> (),
	query: query,
}

type archetype = {
	id: number,
	types: { i53 },
	idrs: { componentrecord },
	type: string,
	entities: { i53 },
	columns: { Column },
	columns_map: { [i53]: Column },
	owned_columns_map: { [i53]: Column }
}

type pool = {
	map_max: number,
	map: buffer,

	capacity: number,
	size: number,
	entities: buffer,
	-- NOTE(marcus): For pools that are indexed into the component_index via the
	-- wildcard alias, there is no point in storing values, but we do need a list
	-- to store targets so we may as well just reuse that field for it.
	values: { any },
	wc: boolean?,
	exclusive: boolean?,
}

type componentrecord = {
	component: i53,
	records: { [number]: number },
	counts: { [i53]: number },
	flags: number,
	size: number,
	cache: { number },

	sparse: pool?,
	dont_fragment_pairs: Map<i53, componentrecord>?,

	on_add: ((entity: i53, id: i53, value: any, oldarchetype: archetype) -> ())?,
	on_change: ((entity: i53, id: i53, value: any, oldarchetype: archetype) -> ())?,
	on_remove: ((entity: i53, id: i53, delete: boolean?) -> ())?,

	wildcard_pairs: { [number]: componentrecord }?,
}
type record = {
	archetype: archetype,
	row: number,
	dense: i24,
	df: boolean?,
	cr: boolean?,
}
type entityindex = {
	dense_array: Map<number, i53>,
	dense_count: number,
	sparse_array: Map<i24, record>,
	alive_count: number,
	max_id: number,
	range_begin: number?,
	range_end: number?,
	-- an id with no sparse record yet got a component record, so world_delete
	-- cannot trust a missing record.cr flag
	cr_unindexed: true?,
}
type world = {
	debug: boolean?,
	magic: number,
	archetype_edges: Map<i53, Map<i53, archetype>>,
	exclusive_back_edges: Map<i53, Map<i53, i53>>,
	archetype_index: { [string]: archetype },
	archetypes: { [i53]: archetype },
	component_index: Map<i53, componentrecord>,
	entity_index: entityindex,
	ROOT_ARCHETYPE: archetype,

	df_enabled: boolean,
	-- mirrors df_enabled into an upvalue of world_new (see world_get)
	on_df_enabled: () -> (),
	df_records: Map<i53, componentrecord>,

	max_component_id: number,
	max_archetype_id: number,

	observable: Map<i53, Map<i53, { Observer }>>,

	range: (self: world, range_begin: number, range_end: number?) -> (),
	entity: (self: world, id: i53?) -> i53,
	component: (self: world) -> i53,
	target: (self: world, id: i53, relation: i53, index: number?) -> i53?,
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
	archetype_edges: Map<number, Map<Component, Archetype>>,
	exclusive_back_edges: Map<number, Map<number, Entity>>,
	archetype_index: { [string]: Archetype },
	archetypes: Archetypes,
	component_index: ComponentIndex,
	entity_index: EntityIndex,
	ROOT_ARCHETYPE: Archetype,

	max_component_id: number,
	max_archetype_id: number,

	observable: Map<Component, Map<Component, { Observer }>>,

	debug: boolean?,
	magic: number?,

	added: <T>(World, Component<T>, (e: Entity, id: Id<T>, value: T, oldarchetype: Archetype) -> ()) -> () -> (),
	removed: <T>(World, Component<T>, (e: Entity, id: Id<T>, delete: boolean?) -> ()) -> () -> (),
	changed: <T>(World, Component<T>, (e: Entity, id: Id<T>, value: T, oldarchetype: Archetype) -> ()) -> () -> (),

	--- Enforce a check on entities to be created within desired range
	range: (self: World, range_begin: number, range_end: number?) -> (),

	--- Creates a new entity
	entity:
			& ((self: World) -> Entity<nil>)
			& ((self: World, id: number) -> Entity)
			& (<T>(self: World, id: Component<T>) -> Component<T>),
	--- Creates a new entity located in the first 256 ids.
	--- These should be used for static components for fast access.
	component: <T>(self: World) -> Entity<T>,

	--- Gets the target of a relationship. For example, when a user calls
	--- `world:target(id, ChildOf(parent), 0)`, you will obtain the parent entity.
	target: <T, a>(self: World, id: Entity<T> | number, relation: ecs_entity_t<Component>, index: number?) -> Entity<unknown>?,

	--- Deletes an entity and all its related components and relationships.
	delete: <T>(self: World, id: Entity<T>) -> (),

	--- Adds a component to the entity with no value
	add: <a>(self: World, id: ecs_entity_t<Entity<any>>, component: Component<a>) -> (),

	--- Assigns a value to a component on the given entity
	set: <T, a>(self: World, id: Entity<T>, component: Component<a>, data: a) -> (),

	--- Removes empty archetypes and other potentially stale objects.
	--- It is designed to only be called by itself and not within the interior of
	--- another operation as that may cause undefined behaviour,
	cleanup: (self: World) -> (),

	--- Removes all components from the entity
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
	cache: { ArchetypeId },
	wildcard_pairs: { [Component]: ComponentRecord }?,
	records: { [i24]: number },
	counts: { [i24]: number },
	flags: number,
	size: number,

	sparse: pool?,

	on_add: (<T>(entity: Entity, id: Entity<T>, value: T, oldarchetype: Archetype) -> ())?,
	on_change: (<T>(entity: Entity, id: Entity<T>, value: T, oldArchetype: Archetype) -> ())?,
	on_remove: ((entity: Entity, id: Entity, delete: boolean?) -> ())?,
}
export type ComponentIndex = Map<Component, ComponentRecord>
export type Archetypes = { [i24]: Archetype }

export type EntityIndex = {
	dense_array: Map<number, Entity>,
	dense_count: number,
	sparse_array: Map<i24, Record>,
	alive_count: number,
	max_id: number,
	range_begin: number?,
	range_end: number?,
}

local ECS_ENTITY_MASK =                                 bit32.lshift(1, 24)
local ECS_GENERATION_MASK =                             bit32.lshift(1, 16)
local ECS_PAIR_OFFSET =                                                2^48
local ECS_ID_DELETE =                                              0b000001
local ECS_ID_IS_TAG =                                              0b000010
local ECS_ID_IS_EXCLUSIVE =                                        0b000100
local ECS_ID_HAS_BASES =                                           0b001000
local ECS_ID_DONT_FRAGMENT =                                       0b010000

local ECS_ID_MARKED_FOR_DELETE =                                   0b100000
local ECS_ID_MARKED_FOR_DELETE_CLEAR = bit32.bnot(ECS_ID_MARKED_FOR_DELETE)
local ECS_ID_DELETE_TARGET =                                      0b1000000
local ECS_ID_MASK =                                                0b000000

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
local EcsIsA =               HI_COMPONENT_ID + 15
local EcsDontFragment =      HI_COMPONENT_ID + 16
local EcsRest =              HI_COMPONENT_ID + 17

local NULL_ARRAY = table.freeze({}) :: Column
local NULL = newproxy(false)
local JECS_MAGIC_NUMBER = 0x_01_01_16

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

local function ECS_ASSERT_VALID_VERSION(world: world)
	local expected = JECS_MAGIC_NUMBER
	local actual = world.magic

	if actual == expected then return end

	if actual > expected then
		-- TODO(marcus): is this correct..
		expected, actual = actual, expected
	end

	error(string.format([[
	Well... looks like someone made an oopsie !
	This world was created by a different jecs module instance than the one currently being used.

		> Expected v%s but got v%s.

	This can happen when your project or one of its dependencies resolves to a different copy of jecs,
	for example a patched/local version or a transitive dependency with its own pinned version.

	Make sure every package resolves to the same jecs module/version, and do not pass worlds,
	queries, or entities between helpers from different jecs copies.
	This could be because you have a patched version of jecs that you are using that do not match with what your dependencies expect.

]], tostring(expected), tostring(actual)))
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

@native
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

@native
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

local ECS_PAIR_ISA_WILDCARD = EcsWildcard + (EcsIsA * ECS_ENTITY_MASK) + ECS_PAIR_OFFSET

local ECS_DEBUG_ERROR_TRAIT_IN_USE = [=[
	Cannot change the traits of a component that is already in use as storage.
	Traits are snapshotted when the component's storage is first created; set
	them before the component is added to any entity.
]=]

local ECS_DEBUG_ERROR_BASE_IN_USE = [=[
	Cannot delete a base while a component that inherits from it is in use as
	storage. Deleting the base removes the (IsA, base) trait from the derived
	component, which is a late trait change. Delete the derived component
	before deleting the base.
]=]

local function entity_index_try_get_any(entity_index: entityindex, entity: i53): record?
	local r = entity_index.sparse_array[ECS_ID(entity)]

	if not r or r.dense == 0 then
		return nil
	end

	return r
end

@native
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

@native
local function entity_index_try_get_fast(entity_index: entityindex, entity: i53): record?
	local r = entity_index_try_get_any(entity_index, entity)
	if r then
		local r_dense = r.dense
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

@native
local function ENTITY_INDEX_NEW_ID(world: world): i53
	local entity_index = world.entity_index
	local ROOT_ARCHETYPE = world.ROOT_ARCHETYPE
	local dense_array = entity_index.dense_array
	local alive_count = entity_index.alive_count
	local sparse_array = entity_index.sparse_array
	local next_count = alive_count + 1
	local range_end = entity_index.range_end

	local recycled = dense_array[next_count]
	if recycled then
		if entity_index.range_begin == nil or entity_index_in_range(entity_index, recycled) then
			entity_index.alive_count = next_count
			return recycled
		end
		entity_index_park_free(entity_index, next_count)
	end

	local id = entity_index.max_id + 1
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
		local range_end = entity_index.range_end
		-- an explicit id past range_end must not drag the allocator out of its range
		if index > max_id and (range_end == nil or index < range_end) then
			for i = max_id + 1, index - 1 do
				if not sparse_array[i] then
					sparse_array[i] = { dense = 0, row = 0, archetype = root } :: any
				end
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

-- query_match for a query with DontFragment terms: those live in pools, so they are
-- not matched against the archetype's columns.
local function query_match_df(query: query, archetype: archetype)
	local columns_map = archetype.columns_map
	local component_index = query.world.component_index
	for _, id in query.filter_with do
		local map = component_index[id]
		if map and map.sparse then
			continue
		end
		if not columns_map[id] then
			return false
		end
	end
	local without = query.filter_without
	if without then
		for _, id in without do
			local map = component_index[id]
			if map and map.sparse then
				continue
			end
			if columns_map[id] then
				return false
			end
		end
	end
	return true
end

-- query_match without DontFragment terms. Small enough to be inlined where
-- archetypes are created and destroyed.
local function query_match_columns(query: query, archetype: archetype)
	local columns_map = archetype.columns_map
	local with = query.filter_with
	local without = query.filter_without

	for _, id in with do
		if not columns_map[id] then
			return false
		end
	end

	if without then
		for _, id in without do
			if columns_map[id] then
				return false
			end
		end
	end

	return true
end

local function query_match(query: query, archetype: archetype)
	if query.df then
		return query_match_df(query, archetype)
	end
	return query_match_columns(query, archetype)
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
-- that moves skip the sorted merge of the two type lists. Only columns the
-- archetypes own are listed, never IsA aliases, since `types` has no aliases.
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

@native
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

local function archetype_append(entity: i53, archetype: archetype): number
	local entities = archetype.entities
	local length = #entities + 1
	entities[length] = entity
	return length
end

local function new_entity(entity: i53, record: record, archetype: archetype): record
	local row = archetype_append(entity, archetype)
	record.archetype = archetype
	record.row = row
	return record
end

local function entity_move(entity_index: entityindex, entity: i53, record: record, to: archetype)
	local sourceRow = record.row
	local from = record.archetype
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

	return entity_index_get_alive(entity_index, ECS_PAIR_SECOND(nth :: number))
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

--[[
	DontFragment keeps a component in a sparse set per id instead of in archetype columns. It is meant for ids that churn or have many pair targets, such
	as status effects, one-frame flags and pair(Targeting, enemy) across many enemies, where a fragmenting add moves every column of the entity and each
	distinct id mints archetypes that every query has to walk. Read-mostly data is better off in columns, so fragmenting stays the default. flecs went
	through switch/case and Union relationships before settling on sparse storage behind a trait, and jecs starts from there. The trait only changes the
	storage, so add/set/get/remove and queries look the same at the call site.

	A pool is a dense entity buffer, a parallel values table, and a buffer map from entity index to dense row. Removal swaps with the last entry so the
	dense side stays packed for iteration. We considered these alternatives.

	1. A Luau table from entity to row. has/get on sparse terms run inside query loops, and a table lookup hashes a 53-bit key where the buffer map is a
	   bounds check and a u32 read. The buffer costs memory proportional to the highest entity index seen. Its key also drops the generation, so a
	   recycled entity lands on its predecessor's slot. world_delete sweeps pools when an entity dies, which keeps that sound, and debug worlds assert
	   liveness at the API edge.

	2. Values in a buffer as well. That only works for numeric components, and specializing pools by value width adds a dispatch to every access that
	   costs more than it saves. values stays a table so a component can hold anything.

	3. Values on the entity record, entity -> { [id] = value }. Every entity pays for a table whether it uses DontFragment or not, and queries get no
	   dense storage to iterate, so matching falls back to walking the entity index.

	4. A separate sparse-set world next to the archetype one, with the user choosing per component. The storage decision would then be made at every
	   call site instead of once when the component's storage is created.

	Queries read sparse terms through pool_find per candidate entity instead of from a column, and a cached query needs at least one fragmenting term
	since the cache is keyed on archetypes. Uncached queries already scan a pool when the first term is sparse, so caching all-sparse queries means
	teaching the cache to key on pools. That is probably doable and has not mattered enough yet. Pool maps also never shrink after a burst of high-index
	entities. Nothing here rules out fixing either.

												- marcus
]]
local function pool_create(): pool
	return {
		map_max = 3,
		map = buffer.create(4 * 4),
		capacity = 4,
		size = 0,
		entities = buffer.create(4 * 8),
		values = {},
	}
end

@native
local function pool_find(pool: pool, e: i53): number
	local key = ECS_ENTITY_T_LO(e)
	if key > pool.map_max then
		return 0
	end
	return buffer.readu32(pool.map, key * 4)
end

@native
local function pool_insert(pool: pool, e: i53, v: any)
	local n = pool.size + 1
	if n > pool.capacity then
		local capacity = pool.capacity * 2
		local entities = buffer.create(capacity * 8)
		buffer.copy(entities, 0, pool.entities)
		pool.entities = entities
		pool.capacity = capacity
	end
	local key = ECS_ENTITY_T_LO(e)
	local map_max = pool.map_max
	if key > map_max then
		local map_capacity = map_max + 1
		repeat
			map_capacity *= 2
		until key < map_capacity
		local map = buffer.create(map_capacity * 4)
		buffer.copy(map, 0, pool.map)
		pool.map = map
		pool.map_max = map_capacity - 1
	end
	buffer.writeu32(pool.map, key * 4, n)
	buffer.writef64(pool.entities, (n - 1) * 8, e)
	pool.values[n] = v
	pool.size = n
end

local function pool_reset(pool: pool)
	local n = pool.size
	local map = pool.map
	if (pool.map_max + 1) * 4 <= n * 1024 then
		buffer.fill(map, 0, 0)
	else
		local entities = pool.entities
		for i = 0, n - 1 do
			buffer.writeu32(map, ECS_ENTITY_T_LO(buffer.readf64(entities, i * 8)) * 4, 0)
		end
	end
	table.clear(pool.values)
	pool.size = 0
end

@native
local function pool_remove(pool: pool, idx: number, e: i53)
	local map = pool.map
	local entities = pool.entities
	local values = pool.values
	local n = pool.size
	if idx ~= n then
		local last = buffer.readf64(entities, (n - 1) * 8)
		buffer.writef64(entities, (idx - 1) * 8, last)
		buffer.writeu32(map, (ECS_ENTITY_T_LO(last)) * 4, idx)
		values[idx] = values[n]
	end
	buffer.writeu32(map, (ECS_ENTITY_T_LO(e)) * 4, 0)
	values[n] = nil
	pool.size = n - 1
end

@native
local function pool_erase(pool: pool, e: i53)
	local key = ECS_ENTITY_T_LO(e)
	if key > pool.map_max then
		return
	end
	local map = pool.map
	local idx = buffer.readu32(map, key * 4)
	if idx == 0 then
		return
	end
	local n = pool.size
	local values = pool.values
	if idx ~= n then
		local entities = pool.entities
		local last = buffer.readf64(entities, (n - 1) * 8)
		buffer.writef64(entities, (idx - 1) * 8, last)
		buffer.writeu32(map, ECS_ENTITY_T_LO(last) * 4, idx)
		values[idx] = values[n]
	end
	values[n] = nil
	buffer.writeu32(map, key * 4, 0)
	pool.size = n - 1
end

local id_record_create

-- Gives the record of a DontFragment id its pool and links it to the wildcard records.
-- Separate from id_record_create to keep that function small for every other id.
local function id_record_setup_sparse(world: world, component_index: Map<i53, componentrecord>,
	idr: componentrecord, id: i53, is_exclusive: boolean)
	local is_pair = ECS_IS_PAIR(id :: number)
	local sparse = pool_create()
	if is_pair and ECS_PAIR_SECOND(id :: number) == EcsWildcard then
		sparse.wc = true
		if is_exclusive then
			sparse.exclusive = true
		end
	end
	idr.sparse = sparse
	world.df_enabled = true
	world.on_df_enabled()
	if is_pair and ECS_PAIR_SECOND(id :: number) ~= EcsWildcard then
		local t = ECS_PAIR(EcsWildcard, ECS_PAIR_SECOND(id :: number))
		local idr_t = component_index[t]
		if not idr_t then
			idr_t = id_record_create(world, component_index, t)
		end
		local df_pairs = idr_t.dont_fragment_pairs
		if df_pairs then
			df_pairs[id] = idr
		else
			idr_t.dont_fragment_pairs = { [id] = idr }
		end
	else
		world.df_records[id] = idr
	end
end

function id_record_create(world: world, component_index: Map<i53, componentrecord>, id: i53): componentrecord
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
		ecs_assert(relation and entity_index_is_alive(entity_index, relation), ECS_INTERNAL_ERROR_INVALID_ENTITIES)
		target = entity_index_get_alive(entity_index, ECS_PAIR_SECOND(id)) :: i53
		ecs_assert(target and entity_index_is_alive(entity_index, target), ECS_INTERNAL_ERROR_INVALID_ENTITIES)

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

	local on_add, on_change, on_remove = WORLD_GET(world, relation, EcsOnAdd, EcsOnChange, EcsOnRemove)

	local is_tag = not WORLD_HAS(world, relation, EcsComponent)

	if is_tag and is_pair then
		is_tag = not WORLD_HAS(world, target, EcsComponent)
	end

	-- An id can only have a trait that has been used as an id itself, which gave it a
	-- component record. Without one, skip the checks for that trait.
	local is_dont_fragment = component_index[EcsDontFragment] ~= nil
		and WORLD_HAS(world, relation, EcsDontFragment)

	local has_bases = false
	if not is_pair and component_index[ECS_PAIR_ISA_WILDCARD] ~= nil then
		local r_component = entity_index_try_get_any(entity_index, id)
		if r_component then
			local component_archetype = r_component.archetype
			if component_archetype and component_archetype.columns_map[ECS_PAIR_ISA_WILDCARD] ~= nil then
				has_bases = true
			end
		end
	end

	flags = bit32.bor(
		flags,
		if has_delete then ECS_ID_DELETE else 0,
		if has_delete_target then ECS_ID_DELETE_TARGET else 0,
		if is_tag then ECS_ID_IS_TAG else 0,
		if is_exclusive then ECS_ID_IS_EXCLUSIVE else 0,
		if has_bases then ECS_ID_HAS_BASES else 0,
		if is_dont_fragment then ECS_ID_DONT_FRAGMENT else 0
	)

	if is_pair then
		-- relation and target were asserted alive above, so their records exist
		local sparse_array = entity_index.sparse_array
		if relation ~= EcsWildcard then
			sparse_array[ECS_ID(relation :: number)].cr = true
		end
		if target ~= EcsWildcard then
			sparse_array[ECS_ID(target :: number)].cr = true
		end
	else
		local r_id = entity_index.sparse_array[ECS_ID(id :: number)]
		if r_id then
			r_id.cr = true
		else
			entity_index.cr_unindexed = true
		end
	end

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

	if is_pair and relation ~= EcsWildcard and target ~= EcsWildcard then
		local wc = ECS_PAIR(ECS_PAIR_FIRST(id :: number), EcsWildcard)
		local idr_wc = component_index[wc]
		if not idr_wc then
			idr_wc = id_record_create(world, component_index, wc)
		end
		local wc_pairs = idr_wc.wildcard_pairs
		if wc_pairs then
			wc_pairs[id] = idr
		else
			idr_wc.wildcard_pairs = { [id] = idr }
		end
	end

	if is_dont_fragment then
		id_record_setup_sparse(world, component_index, idr, id, is_exclusive)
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

local function dont_fragment_insert(world: world, record: record, entity: i53, id: i53, idr: componentrecord, value: any, is_set: boolean?)
	local sparse = idr.sparse :: pool
	local existing = pool_find(sparse, entity)

	if existing ~= 0 then
		if is_set then
			sparse.values[existing] = value
			local on_change = idr.on_change
			if on_change then
				on_change(entity, id, value, record.archetype)
			end
		end
		return
	end

	if ECS_IS_PAIR(id) then
		local wc = ECS_PAIR(ECS_PAIR_FIRST(id), EcsWildcard)
		local idr_wc = world.component_index[wc]
		local wsparse = idr_wc.sparse :: pool
		if wsparse.exclusive then
			local widx = pool_find(wsparse, entity)
			if widx ~= 0 then
				local prev = wsparse.values[widx]
				if prev ~= id then
					local idr_prev = world.component_index[prev]
					local on_remove = idr_prev.on_remove
					if on_remove then
						on_remove(entity, prev)
					end
					local psparse = idr_prev.sparse :: pool
					local pidx = pool_find(psparse, entity)
					if pidx ~= 0 then
						pool_remove(psparse, pidx, entity)
					end
				end
				wsparse.values[widx] = id
			else
				pool_insert(wsparse, entity, id)
			end
		else
			local widx = pool_find(wsparse, entity)
			if widx ~= 0 then
				table.insert(wsparse.values[widx], id)
			else
				pool_insert(wsparse, entity, { id })
			end
		end
	end

	pool_insert(sparse, entity, value)
	record.df = true

	local on_add = idr.on_add
	if on_add then
		on_add(entity, id, value, record.archetype)
	end
end

-- world:add of a DontFragment component (not a pair). Kept out of world:add so that
-- the sparse path does not grow the hot function.
local function dont_fragment_add(world: world, record: record, entity: i53, id: i53, idr: componentrecord)
	local sparse = idr.sparse :: pool
	if idr.on_add then
		dont_fragment_insert(world, record, entity, id, idr, nil, false)
		return
	end
	local key = ECS_ENTITY_T_LO(entity)
	local map_max = sparse.map_max
	if key <= map_max and buffer.readu32(sparse.map, key * 4) ~= 0 then
		return
	end
	local n = sparse.size + 1
	if n > sparse.capacity or key > map_max then
		pool_insert(sparse, entity, nil)
	else
		buffer.writeu32(sparse.map, key * 4, n)
		buffer.writef64(sparse.entities, (n - 1) * 8, entity)
		sparse.size = n
	end
	record.df = true
end

local function dont_fragment_remove(world: world, entity: i53, id: i53, idr: componentrecord)
	local sparse = idr.sparse :: pool
	local idx = pool_find(sparse, entity)
	if idx == 0 then
		return
	end

	local on_remove = idr.on_remove
	if on_remove then
		on_remove(entity, id)
		idx = pool_find(sparse, entity)
		if idx == 0 then
			return
		end
	end

	pool_remove(sparse, idx, entity)

	if ECS_IS_PAIR(id) then
		local wc = ECS_PAIR(ECS_PAIR_FIRST(id), EcsWildcard)
		local idr_wc = world.component_index[wc]
		if idr_wc then
			local wsparse = idr_wc.sparse :: pool
			local widx = pool_find(wsparse, entity)
			if widx ~= 0 then
				if wsparse.exclusive then
					if wsparse.values[widx] == id then
						pool_remove(wsparse, widx, entity)
					end
				else
					local v = wsparse.values[widx]
					local at = table.find(v, id)
					if at then
						local n = #v
						v[at] = v[n]
						v[n] = nil
						if n == 1 then
							pool_remove(wsparse, widx, entity)
						end
					end
				end
			end
		end
	end
end

local function dont_fragment_entity_sweep(world: world, entity: i53, deleted: boolean?)
	local component_index = world.component_index
	local key = ECS_ENTITY_T_LO(entity)
	for id, idr in world.df_records do
		local sparse = idr.sparse :: pool
		local idx = if key > sparse.map_max then 0 else buffer.readu32(sparse.map, key * 4)
		if idx == 0 then
			continue
		end
		if ECS_IS_PAIR(id) then
			local v = sparse.values[idx]
			if sparse.exclusive then
				local idr_p = component_index[v]
				local psparse = idr_p.sparse :: pool
				local pidx = if key > psparse.map_max then 0 else buffer.readu32(psparse.map, key * 4)
				if pidx ~= 0 then
					local on_remove = idr_p.on_remove
					if on_remove then
						on_remove(entity, v, deleted)
						pidx = pool_find(psparse, entity)
					end
					if pidx ~= 0 then
						pool_remove(psparse, pidx, entity)
					end
				end
			else
				for i = #v, 1, -1 do
					local pair_id = v[i]
					local idr_p = component_index[pair_id]
					local psparse = idr_p.sparse :: pool
					local pidx = if key > psparse.map_max then 0 else buffer.readu32(psparse.map, key * 4)
					if pidx ~= 0 then
						local on_remove = idr_p.on_remove
						if on_remove then
							on_remove(entity, pair_id, deleted)
							pidx = pool_find(psparse, entity)
						end
						if pidx ~= 0 then
							pool_remove(psparse, pidx, entity)
						end
					end
				end
			end
			idx = pool_find(sparse, entity)
			if idx ~= 0 then
				pool_remove(sparse, idx, entity)
			end
		else
			local on_remove = idr.on_remove
			if on_remove then
				on_remove(entity, id, deleted)
				idx = pool_find(sparse, entity)
				if idx == 0 then
					continue
				end
			end
			pool_remove(sparse, idx, entity)
		end
	end
end

@native
local function dont_fragment_has(world: world, columns_map: { [i53]: Column }, entity: i53, id: i53): boolean
	if columns_map[id] ~= nil then
		return true
	end
	local idr = world.component_index[id]
	if not idr then
		return false
	end
	local sparse = idr.sparse
	if sparse ~= nil and pool_find(sparse, entity) ~= 0 then
		return true
	end
	local df_pairs = idr.dont_fragment_pairs
	if df_pairs then
		for _, idr_p in df_pairs do
			if pool_find(idr_p.sparse :: pool, entity) ~= 0 then
				return true
			end
		end
	end
	return false
end

local function archetype_append_to_records(idr: componentrecord, archetype_id: number, columns_map: { [i53]: Column }, id: i53, index: number, column: Column)
	local idr_records = idr.records
	local idr_counts = idr.counts
	local tr = idr_records[archetype_id]
	if not tr then
		idr.size += 1
		idr_records[archetype_id] = index
		idr_counts[archetype_id] = 1
		columns_map[id] = column
		table.insert(idr.cache, archetype_id)
	else
		local max_count = idr_counts[archetype_id] + 1
		idr_counts[archetype_id] = max_count
	end
end

-- NOTE(marcus): IsA is resolved here by aliasing base columns into the archetype's columns_map, so has/get/queries never walk the IsA chain at
-- access time. The cost is that archetypes built before a base changes keep the old aliases (see id_record_create).
local function archetype_register_inherited(world: world, archetype: archetype, derived_index: number, column: Column, component: i53)
	local entity_index = world.entity_index
	local r = entity_index_try_get_any(entity_index, component)
	if not r then
		return
	end

	local component_archetype = r.archetype
	if not component_archetype then
		return
	end

	local idr_isa = world.component_index[ECS_PAIR_ISA_WILDCARD]
	if not idr_isa then
		return
	end

	local component_archetype_id = component_archetype.id
	local tr = idr_isa.records[component_archetype_id]
	if not tr then
		return
	end

	local count = idr_isa.counts[component_archetype_id]
	local component_types = component_archetype.types
	local columns_map = archetype.columns_map
	local archetype_id = archetype.id
	for i = tr, tr + count - 1 do
		local base = entity_index_get_alive(entity_index, ECS_PAIR_SECOND(component_types[i]))
		if base and columns_map[base] == nil then
			local idr_base = id_record_ensure(world, base)
			if bit32.btest(idr_base.flags, bit32.bor(ECS_ID_DONT_FRAGMENT, ECS_ID_MARKED_FOR_DELETE)) then
				continue
			end
			archetype_append_to_records(idr_base, archetype_id, columns_map, base, derived_index, column)
			archetype_register_inherited(world, archetype, derived_index, column, base)
		end
	end
end

-- For an archetype holding components with (IsA, Base) traits: adds aliases for the base
-- columns to columns_map and records which columns the archetype owns itself.
local function archetype_alias_bases(world: world, archetype: archetype)
	local component_index = world.component_index
	local columns = archetype.columns
	local columns_map = archetype.columns_map
	local read_map = table.clone(columns_map)
	archetype.columns_map = read_map
	for i, component_id in archetype.types do
		if not ECS_IS_PAIR(component_id) then
			local idr = component_index[component_id]

			if bit32.btest(idr.flags, ECS_ID_HAS_BASES) then
				archetype_register_inherited(world, archetype, i, columns[i], component_id)
			end
		end
	end
	local owned = table.clone(read_map)
	for id in read_map do
		if columns_map[id] == nil then
			owned[id] = nil
		end
	end
	archetype.owned_columns_map = owned
end

local function archetype_create(world: world, id_types: { i53 }, ty, prev: i53?): archetype
	local archetype_id = (world.max_archetype_id :: number) + 1
	world.max_archetype_id = archetype_id

	local length = #id_types
	local columns = (table.create(length) :: any) :: { Column }
	local idrs = (table.create(length) :: any) :: { componentrecord }

	local columns_map: { [i53]: Column } = {}

	-- Field order matters. owned_columns_map hashes to the same slot as columns_map, and
	-- declared last it lands below it. Luau resizes a table by re-inserting from the
	-- highest slot down, so columns_map keeps its own slot in resized and unresized
	-- tables alike, which the hot paths rely on for Luau's per-instruction slot cache.
	local archetype: archetype = {
		columns = columns,
		columns_map = columns_map,
		entities = {},
		id = archetype_id,
		type = ty,
		types = id_types,
		idrs = idrs,
		owned_columns_map = columns_map
	}

	local all_flags = 0
	for i, component_id in archetype.types do
		local idr = id_record_ensure(world, component_id)
		idrs[i] = idr
		local idr_flags = idr.flags
		all_flags = bit32.bor(all_flags, idr_flags)
		local is_tag = bit32.btest(idr_flags, ECS_ID_IS_TAG)
		local column = if is_tag then NULL_ARRAY else {}
		columns[i] = column

		archetype_append_to_records(idr, archetype_id, columns_map, component_id :: number, i, column)

		if ECS_IS_PAIR(component_id) then
			local relation = ECS_PAIR_FIRST(component_id)
			local object = ECS_PAIR_SECOND(component_id)

			local r = ECS_PAIR(relation, EcsWildcard)
			local idr_r = id_record_ensure(world, r)

			archetype_append_to_records(idr_r, archetype_id, columns_map, r, i, column)
			local idr_r_wc_pairs = idr_r.wildcard_pairs :: {[i53]: componentrecord }
			if not idr_r_wc_pairs then
				idr_r_wc_pairs = {}
				idr_r.wildcard_pairs = idr_r_wc_pairs
			end
			idr_r_wc_pairs[component_id] = idr

			local t = ECS_PAIR(EcsWildcard, object)
			local idr_t = id_record_ensure(world, t)

			archetype_append_to_records(idr_t, archetype_id, columns_map, t, i, column)
		end
	end

	if bit32.btest(all_flags, ECS_ID_DONT_FRAGMENT) then
		error("archetype cannot contain a DontFragment id (use world:add/world:set)")
	end

	if bit32.btest(all_flags, ECS_ID_HAS_BASES) then
		archetype_alias_bases(world, archetype)
	end

	world.archetype_index[ty] = archetype
	world.archetypes[archetype_id] = archetype
	world.archetype_edges[archetype_id] = {} :: Map<i53, archetype>

	for id in archetype.columns_map do
		local observer_list = find_observers(world, EcsOnArchetypeCreate, id)
		if not observer_list then
			continue
		end

		for _, observer in observer_list do
			local query = observer.query
			local matches
			if query.df then
				matches = query_match_df(query, archetype)
			else
				matches = query_match_columns(query, archetype)
			end
			if matches then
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
		-- Reserve the ids below the range as not-yet-used slots (dense = 0). They stay
		-- creatable with world:entity(id) but are never alive by accident, and dead ids
		-- in the free list keep their generation.
		local sparse_array = entity_index.sparse_array

		for i = max_id + 1, range_begin do
			if not sparse_array[i] then
				sparse_array[i] = {
					dense = 0,
					row = 0,
					archetype = world.ROOT_ARCHETYPE
				}
			end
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

local function find_archetype_without(world: world, node: archetype, id: i53): archetype
	local id_types = node.types
	local at = table.find(id_types, id)
	if at == nil then
		return node
	end
	local dst = table.clone(id_types)
	table.remove(dst, at)
	return archetype_ensure(world, dst)
end


local function create_edge_for_remove(world: world, node: archetype, edge: Map<i53, archetype>, id: i53): archetype
	local to = find_archetype_without(world, node, id)
	local edges = world.archetype_edges
	local archetype_id = node.id
	edges[archetype_id][id] = to
	edges[to.id][id] = node
	return to
end

-- NOTE(marcus): Transitions are cached as graph edges. edges[from][id] holds the destination, so only the first traversal pays for the clone, sorted
-- insert and hash lookup. One table per archetype serves both directions (A's add edge for id is B's remove edge for id), which halves the bookkeeping
-- compared to separate add and remove tables. The cost is that archetype_destroy has to unlink both sides, and exclusive replacement edges cannot be
-- mirrored, so they keep a one-way back-edge registry instead (see exclusive_traverse_add).
local function archetype_traverse_remove(world: world, id: i53, from: archetype): archetype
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

local function find_archetype_with(world: world, id: i53, from: archetype): archetype
	local id_types = from.types
	local dst = table.clone(id_types)

	local at = find_insert(id_types :: { number } , id :: number)

	table.insert(dst, at, id)

	return archetype_ensure(world, dst)
end

local function archetype_traverse_add(world: world, id: i53, from: archetype): archetype
	from = from or world.ROOT_ARCHETYPE
	if from.owned_columns_map[id] then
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

@native
local function archetype_fast_delete_last(columns: { Column }, column_count: number)
	for i, column in columns do
		if column ~= NULL_ARRAY then
			column[column_count] = nil
		end
	end
end

@native
local function archetype_fast_delete(columns: { Column }, column_count: number, row: number)
	for i, column in columns do
		if column ~= NULL_ARRAY then
			column[row] = column[column_count]
			column[column_count] = nil
		end
	end
end

@native
local function archetype_delete(world: world, archetype: archetype, row: number)
	local entity_index = world.entity_index
	local columns = archetype.columns
	local entities = archetype.entities
	local column_count = #entities
	local last = #entities
	local move = entities[last]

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


local function archetype_destroy(world: world, archetype: archetype)
	if archetype == world.ROOT_ARCHETYPE then
		return
	end
	if world.archetypes[archetype.id] ~= archetype then
		return
	end
	if #archetype.entities > 0 then
		return
	end

	local component_index = world.component_index
	local archetype_edges = world.archetype_edges
	local edges = archetype_edges[archetype.id]
	local exclusive_back_edges = world.exclusive_back_edges
	for id, node in edges do
		local node_edges = archetype_edges[node.id]
		if node_edges[id] == archetype then
			node_edges[id] = nil
		else
			local back_node = exclusive_back_edges[node.id]
			if back_node then
				back_node[archetype.id] = nil
			end
		end
		edges[id] = nil
	end

	local back = exclusive_back_edges[archetype.id]
	if back then
		for src_id, id in back do
			local src_edges = archetype_edges[src_id]
			if src_edges and src_edges[id] == archetype then
				src_edges[id] = nil
			end
		end
		exclusive_back_edges[archetype.id] = nil
	end

	local archetype_id = archetype.id
	archetype_edges[archetype_id] = nil
	world.archetypes[archetype_id] = nil :: any
	local archetype_index = world.archetype_index
	archetype_index[archetype.type] = nil :: any
	local columns_map = archetype.columns_map

	for id in columns_map do
		local idr = component_index[id]
		idr.records[archetype_id] = nil :: any
		idr.counts[archetype_id] = nil
		local size = idr.size - 1
		idr.size = size
		-- Drop the id from the cache, or it grows without bound as archetypes churn. A record marked
		-- for delete is being walked by a cascade in world_delete, which needs a stable cache.
		if not bit32.btest(idr.flags, ECS_ID_MARKED_FOR_DELETE) then
			local cache = idr.cache
			local cache_index = table.find(cache, archetype_id)
			if cache_index then
				local last = #cache
				cache[cache_index] = cache[last]
				cache[last] = nil
			end
		end
		-- Sparse storage can keep a record alive without any archetypes.
		-- only a world with DontFragment ids has pools, so only there read the absent fields
		if size == 0 and (not world.df_enabled
			or (not idr.sparse and (not idr.dont_fragment_pairs or next(idr.dont_fragment_pairs) == nil)))
		then
			component_index[id] = nil :: any
			if ECS_IS_PAIR(id) and not ECS_ID_IS_WILDCARD(id) then
				local wildcard = component_index[ECS_PAIR(ECS_PAIR_FIRST(id), EcsWildcard)]
				if wildcard and wildcard.wildcard_pairs then
					wildcard.wildcard_pairs[id] = nil
				end
			end
		end
		local observer_list = find_observers(world, EcsOnArchetypeDelete, id)
		if not observer_list then
			continue
		end
		for _, observer in observer_list do
			local query = observer.query
			local matches
			if query.df then
				matches = query_match_df(query, archetype)
			else
				matches = query_match_columns(query, archetype)
			end
			if matches then
				observer.callback(archetype::any)
			end
		end
	end
end

local function NOOP()
end

-- Matching for a world with DontFragment ids: a term can then live in a pool instead of
-- (or as well as) the archetype columns, so every term has to be classified.
local function query_archetypes_df(query: query)
		local world = query.world
		local archetypes = world.archetypes
		local compatible_archetypes: { archetype }

		local component_index = world.component_index

		local df_enabled = world.df_enabled

		local idr: componentrecord?
		local with = query.filter_with
		local df_with: { i53 }?
		local df_union_with: { i53 }?
		local has_recordless = false
		for _, id in with do
			local map = component_index[id]
			if not map then
				has_recordless = true
				continue
			end

			if df_enabled and map.sparse then
				local arr = df_with
				if not arr then
					arr = {}
					df_with = arr
				end
				table.insert(arr :: { i53 }, id)
				continue
			end

			-- NOTE(marcus): This condition is true if a (*, T) term can be in either
			-- storage making it an union term. So our best approach to ensuring we get
			-- all entities is to first walk the archetypes through the first found
			-- wildcard alias then we look it up against through its sparse sets. We
			-- later deduplicate entities whose archetype have a column for that term by
			-- simplying check `if op.arch.columns_map[(*, T)] == nil`

			if df_enabled and map.dont_fragment_pairs then
				local df_union_with_temp: { i53 } = df_union_with :: any
				if not df_union_with_temp then
					df_union_with_temp = {}
					df_union_with = df_union_with_temp
				end

				table.insert(df_union_with_temp, id)
				if #df_union_with_temp > 1 then
					continue
				end
			end

			if idr == nil or (map.size :: number) < (idr.size :: number) then
				idr = map
			end
		end

		local without = query.filter_without
		local df_without: { i53 }?
		local df_union_without: { i53 }?
		if without and df_enabled then
			for _, id in without do
				local map = component_index[id]
				if map and map.sparse then
					local df_without_tmp = df_without
					if not df_without_tmp then
						df_without_tmp = {}
						df_without = df_without_tmp
					end

					table.insert(df_without :: { i53 }, id)
				elseif map and map.dont_fragment_pairs then
					local df_union_without_tmp = df_union_without
					if not df_union_without_tmp then
						df_union_without_tmp = {}
						df_union_without = df_union_without_tmp
					end

					table.insert(df_union_without_tmp :: { i53 }, id)
				end
			end
			if df_without then
				local frag_without = {}
				for _, id in without do
					local map = component_index[id]
					if not (map and map.sparse) then
						table.insert(frag_without, id)
					end
				end
				without = if #frag_without > 0 then frag_without else nil
			end
		end

		-- Plain queries skip these writes. query.df ~= nil catches a query that had DontFragment terms on a previous run.
		if df_enabled and (df_with ~= nil or df_without ~= nil or df_union_with ~= nil or df_union_without ~= nil or query.df ~= nil) then
			query.df = if df_with or df_without or df_union_with or df_union_without then true else nil
			query.df_with = df_with
			query.df_without = df_without
			query.df_union_with = df_union_with
			query.df_union_without = df_union_without
			query.df_only = nil
			query.df_frag_without = nil
		end

		if has_recordless then
			-- nothing has this id, in either storage, so nothing can match
			compatible_archetypes = {} :: { archetype }
			query.compatible_archetypes = compatible_archetypes
			return compatible_archetypes
		end

		local idr_size = if idr then idr.size else 0
		compatible_archetypes = table.create(idr_size) :: { archetype }
		query.compatible_archetypes = compatible_archetypes

		if idr == nil then
			if df_with and not has_recordless then
				query.df_only = true
				query.df_frag_without = without
			end
			return compatible_archetypes
		end

		local frag_with = with
		if df_with or df_union_with then
			frag_with = {}
			local primary_union = if df_union_with then df_union_with[1] else 0
			for _, id in with do
				local map = component_index[id]
				if not (map and map.sparse) and not (map and map.dont_fragment_pairs and id ~= primary_union) then
					table.insert(frag_with, id)
				end
			end
		end

		local n_compatible = 0
		for _, archetype_id in idr.cache do
			local archetype = archetypes[archetype_id]
			if archetype == nil then
				continue
			end
			local columns_map = archetype.columns_map
			local skip = false
			for _, component in frag_with do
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

			n_compatible += 1
			compatible_archetypes[n_compatible] = archetype
		end
		return compatible_archetypes
end

-- returns the matching archetypes and, in a world with DontFragment ids, query.df
@native
local function query_resolve(query: query, override: boolean?): ({ archetype }, ...boolean?)
	local compatible_archetypes: { archetype } = query.compatible_archetypes :: any
	if not compatible_archetypes or override then
		local world = query.world
		if world.df_enabled then
			return query_archetypes_df(query), query.df
		end

		-- No id in this world is DontFragment (df_enabled never goes back to false), so
		-- terms need no classifying: they are matched on archetype columns alone.
		local archetypes = world.archetypes

		local component_index = world.component_index

		local idr: componentrecord?
		local with = query.filter_with
		for _, id in with do
			local map = component_index[id]
			if not map then
				-- no archetype has this id, so nothing can match
				compatible_archetypes = {} :: { archetype }
				query.compatible_archetypes = compatible_archetypes
				return compatible_archetypes
			end

			if idr == nil or (map.size :: number) < (idr.size :: number) then
				idr = map
			end
		end

		compatible_archetypes = table.create(if idr then idr.size else 0) :: { archetype }
		query.compatible_archetypes = compatible_archetypes
		if idr == nil then
			return compatible_archetypes
		end

		local without = query.filter_without
		local count = 0

		for _, archetype_id in idr.cache do
			local archetype = archetypes[archetype_id]
			if archetype == nil then
				continue
			end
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
	elseif query.world.df_enabled then
		return compatible_archetypes, query.df
	end
	return compatible_archetypes
end

local function query_archetypes(query: query, override: boolean?)
	return (query_resolve(query, override))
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

--[[
	A couple of years ago I set out to figure out what the best way was to query
	terms whose corresponding data for an entity would live in different types of
	storages. Naturally this was a very difficult problem because I was seeking out
	solutions to the problem from first principles that would have been better fit
	for luau.

	A couple of ideas that I had considered:

      1. If we separate the API so that one method accepts only fragmenting
      terms and another for non-fragmenting terms. With the fragmenting terms we
      could look up a leading component for all archetypes with it in common,
      filter them to the archetypes that match the subset of queried components.
      Then in the iterator check the entity and test against the non-fragmenting
      terms that are separated into being supplied in another chaining method.
      This is somewhat resembling what we settled on with the obvious caveat in
      ergonomics but also the inability to handle unions and quite inefficient
      at handling queries that were only composed of non-fragmenting terms. That
      would require specializing the iterator still so that wouldn't have kept
      the code small anyways.

	  2. A different storage or rather a very convoluted hybrid of the two being
	  archetype whose columns were implemented in sparse sets. It meant that entities
	  were still stored in archetypes so that querying them was algorithmically
	  faster than a linear iteration of all entities in the smallest pool. And
	  beyond that you could also cache the archetypes and it did not need
	  to pay the cost of copying data at the row for each column in the source
	  achetype. With our knowledge of caching the edges of archetypes, finding
	  archetypes was O(1) So besides the cost of growing the entities array in the
	  archetype it was basically always just O(1) to add/remove components.
	  Ostensibly this had no faults, but it was simulatanously not impressive for
	  any given profile and it strongly misrepresents the extremes of how people
	  structure and use components. It would remain sub optimal compared to just
	  using two distinct storages that were specialized for each characteristic.

	  3. A query engine similar to what is implemented in flecs and all it really
	  is a VM that does stuff using a switch statement of some opcodes. Instead of
	  having to specialize iterators for every possible combination of storage
	  types, which I definitely considered, it compiles the query into a set of
	  operations that determine where to look for matching entities and how to
	  combine the results. Obviously, what I settled upon was exactly this,
	  and it conveniently resolves unions i.e. wildcard pairs who can be in
	  either storage. But a real difficulty is deciding which operation should run
	  first. If a query contains one rare-fragmenting term and several fragmenting
	  term, starting with the non-fragmenting one could be much cheaper than
	  iterating every matching archetype. Conversely, archetypes could be more
	  selective. And these assumptions can be flipped on its head depending on so
	  many factors. This is still an unresolved problem and I have settled at just
	  letting the first term drive the semantics for how we handle this.

	                                  - Marcus
]]

local OP_ARCHETYPES       = 1
local OP_POOL             = 2
local OP_UNION            = 3
local OP_RESOLVE          = 4
local OP_DF_FETCH         = 5
local OP_DF_CHECK         = 6
local OP_DF_NOT           = 7
local OP_COL_FETCH        = 8
local OP_COL_CHECK        = 9
local OP_COL_NOT          = 10
local OP_WC_FETCH         = 11
local OP_UNION_NOT        = 12
local OP_UNION_DEDUPE     = 13
local OP_UNION_FETCH      = 14

type queryop = {
	kind: number,
	on_ok: number, -- op index; -1 = yield
	on_fail: number, -- op index; 0 = done
	id: i53,
	k: number, -- output position, 0 = none
	pool: pool?,
	pools: { pool }?,
	pa: archetype?,
	pc: Column?,
}

local function query_iter_df_plan(query: query): () -> (i53, ...any)
	local world = query.world
	local component_index = world.component_index
	local sparse_array = world.entity_index.sparse_array
	local ids = query.ids
	local n_ids = #ids
	local output = table.create(n_ids)
	local compatible = query.compatible_archetypes

	local df_union_with = query.df_union_with
	local id3: i53 = if df_union_with then df_union_with[1] else 0

	local function record_pool(id: i53): pool?
		local idr = component_index[id]
		return if idr then idr.sparse else nil
	end
	local function union_pools_of(id: i53): { pool }
		local arr = {}
		local idr = component_index[id]
		local df_pairs = if idr then idr.dont_fragment_pairs else nil
		if df_pairs then
			for _, idr_p in df_pairs do
				table.insert(arr, idr_p.sparse :: pool)
			end
		end
		return arr
	end
	local function plan_wc_fetch(id: i53, ent: i53): any
		local idr = component_index[id]
		local sparse = if idr then idr.sparse else nil
		if not sparse then
			return nil
		end
		local idx = pool_find(sparse, ent)
		if idx == 0 then
			return nil
		end
		local v = sparse.values[idx]
		local pair_id = if sparse.exclusive then v else v[1]
		local psparse = component_index[pair_id].sparse :: pool
		local pidx = pool_find(psparse, ent)
		return if pidx ~= 0 then psparse.values[pidx] else nil
	end

	local arr3: { pool }? = if id3 ~= 0 then union_pools_of(id3) else nil
	if arr3 and #arr3 == 0 then
		arr3 = nil
	end
	local union_pools: { [i53]: { pool } } = {}
	if df_union_with then
		for _, id in df_union_with do
			union_pools[id] = union_pools_of(id)
		end
	end

	-- df_only queries come here through union withouts and scan their first pooled term.
	local pool2: pool?
	local out2 = 0
	local cov2: i53 = 0
	do
		local id1 = ids[1]
		local idr1 = if id1 then component_index[id1] else nil
		local sp1 = if idr1 then idr1.sparse else nil
		if sp1 and not (ECS_IS_PAIR(id1) and ECS_PAIR_SECOND(id1) == EcsWildcard) then
			pool2 = sp1
			out2 = 1
			cov2 = id1
		elseif query.df_only then
			for k = 1, n_ids do
				local id = ids[k]
				local sp = record_pool(id)
				if sp then
					pool2 = sp
					cov2 = id
					if not (ECS_IS_PAIR(id) and ECS_PAIR_SECOND(id) == EcsWildcard) then
						out2 = k
					end
					break
				end
			end
			if pool2 == nil then
				local dfw = query.df_with :: { i53 }
				pool2 = record_pool(dfw[1])
				cov2 = dfw[1]
			end
		end
	end

	local ops: { queryop } = {}
	local n_ops = 0
	local function push(kind: number, id: i53, k: number, p: pool?, pools: { pool }?)
		n_ops += 1
		ops[n_ops] = { kind = kind, on_ok = 0, on_fail = 0, id = id, k = k, pool = p, pools = pools }
	end

	local queried: { [i53]: boolean } = {}
	for k = 1, n_ids do
		queried[ids[k]] = true
	end

	local function compile_block(iteration_kind: number): number
		local blk0 = n_ops + 1
		if iteration_kind == OP_ARCHETYPES then
			push(OP_ARCHETYPES, 0, 0, nil, nil)
		elseif iteration_kind == OP_POOL then
			push(OP_POOL, cov2, out2, pool2, nil)
		else
			local out3 = if queried[id3] then table.find(ids, id3) :: number else 0
			push(OP_UNION, id3, out3, nil, arr3)
		end
		local out0 = if iteration_kind == OP_POOL then out2 else 0
		local cov0 = if iteration_kind == OP_POOL then cov2 else 0
		local iterates_pools = iteration_kind ~= OP_ARCHETYPES
		local resolved = false
		local function need_resolve()
			if iterates_pools and not resolved then
				resolved = true
				push(OP_RESOLVE, 0, 0, nil, nil)
			end
		end
		if iteration_kind == OP_UNION then
			-- Skip entities the archetype block or an earlier pool of this union already yielded.
			need_resolve()
			push(OP_COL_NOT, id3, 0, nil, nil)
			push(OP_UNION_DEDUPE, 0, 0, nil, arr3)
		end
		for k = 1, n_ids do
			local id = ids[k]
			if k == out0 or (iteration_kind == OP_UNION and id == id3) then
				continue
			end
			local union = union_pools[id]
			local sp = record_pool(id)
			if union then
				need_resolve()
				push(OP_UNION_FETCH, id, k, nil, union)
			elseif sp then
				if ECS_IS_PAIR(id) and ECS_PAIR_SECOND(id) == EcsWildcard then
					if id ~= cov0 then
						push(OP_DF_CHECK, id, 0, sp, nil)
					end
					push(OP_WC_FETCH, id, k, nil, nil)
				else
					push(OP_DF_FETCH, id, k, sp, nil)
				end
			else
				need_resolve()
				push(OP_COL_FETCH, id, k, nil, nil)
			end
		end

		local df_with = query.df_with
		if df_with then
			for _, id in df_with do
				if not queried[id] and id ~= cov0 then
					push(OP_DF_CHECK, id, 0, record_pool(id), nil)
				end
			end
		end

		for _, id in query.filter_with do
			if not queried[id] and id ~= cov0 then
				local union = union_pools[id]
				if union and not (iteration_kind == OP_UNION and id == id3) then
					need_resolve()
					push(OP_UNION_FETCH, id, 0, nil, union)
				elseif iterates_pools and not union then
					local idr = component_index[id]
					if not (idr and idr.sparse) then
						need_resolve()
						push(OP_COL_CHECK, id, 0, nil, nil)
					end
				end
			end
		end

		local filter_without = query.filter_without
		if filter_without then
			for _, id in filter_without do
				local idr = component_index[id]
				local sp = if idr then idr.sparse else nil
				if sp then
					push(OP_DF_NOT, id, 0, sp, nil)
				elseif idr and idr.dont_fragment_pairs then
					if iterates_pools then
						need_resolve()
						push(OP_COL_NOT, id, 0, nil, nil)
					end
					push(OP_UNION_NOT, id, 0, nil, union_pools_of(id))
				elseif iterates_pools then
					need_resolve()
					push(OP_COL_NOT, id, 0, nil, nil)
				end
			end
		end
		for j = blk0, n_ops do
			ops[j].on_ok = j + 1
			ops[j].on_fail = blk0
		end
		ops[n_ops].on_ok = -1
		return blk0
	end

	local blk1 = compile_block(if pool2 then OP_POOL else OP_ARCHETYPES)
	local blk2 = 0
	if arr3 and not pool2 then
		blk2 = compile_block(OP_UNION)
		ops[blk2].on_fail = 0
	end
	ops[blk1].on_fail = if blk2 ~= 0 then blk2 else 0


	local e = 0
	local key = 0
	local row = 0
	local cm = NULL_ARRAY :: { [i53]: Column }

	-- Register suffixes are 0 for the resolved archetype, 1 for the archetype scan, 2 for the pool scan and 3 for the union scan. e/key/row/cm hold
	-- the current row. ip is the op being run and rp the scan op to resume after a yield.

	local arc0: archetype?     = nil
	local ent0: { i53 }? 	  = nil
	local row0 				= 0
	local cur1 				= 0
	local row1 				= 0
	local ent1 				= NULL_ARRAY :: { i53 }
	local cm1  				= NULL_ARRAY :: { [i53]: Column }
	local row2 				= if pool2 then (pool2 :: pool).size else 0
	local ent2 				= if pool2 then (pool2 :: pool).entities else nil
	local val2 				= if pool2 then (pool2 :: pool).values else nil
	local cur3 				= 0
	local row3 				= 0
	local ent3: buffer? 	= nil
	local val3: { any }? 	= nil
	local src3 				= 0
	local rp 				= 1
	local ip 				= 1

	@native
	local function it(): any
		while true do
			local op = ops[ip]
			local kind = op.kind
			local ok: boolean
			if kind == OP_POOL then
				local i2 = row2
				if i2 < 1 then
					ok = false
				else
					local j2 = i2 - 1
					row2 = j2
					e = buffer.readf64(ent2 :: buffer, j2 * 8)
					key = ECS_ENTITY_T_LO(e)
					local k = op.k
					if k ~= 0 then
						output[k] = (val2 :: { any })[i2]
					end
					rp = ip
					ok = true
				end
			elseif kind == OP_ARCHETYPES then
				ok = false
				while true do
					if row1 > 0 then
						e = ent1[row1]
						key = ECS_ENTITY_T_LO(e)
						row = row1
						cm = cm1
						row1 -= 1
						rp = ip
						ok = true
						break
					end
					cur1 += 1
					local a = compatible[cur1]
					if a == nil then
						break
					end
					ent1 = a.entities
					row1 = #ent1
					cm1 = a.columns_map
					arc0 = a
				end
			elseif kind == OP_UNION then
				ok = false
				local pools = op.pools :: { pool }
				while true do
					local i2 = row3
					if i2 >= 1 then
						local j2 = i2 - 1
						row3 = j2
						e = buffer.readf64(ent3 :: buffer, j2 * 8)
						key = ECS_ENTITY_T_LO(e)
						local k = op.k
						if k ~= 0 then
							output[k] = (val3 :: { any })[i2]
						end
						src3 = cur3
						rp = ip
						ok = true
						break
					end
					cur3 += 1
					local p = pools[cur3]
					if p == nil then
						break
					end
					ent3 = p.entities
					val3 = p.values
					row3 = p.size
				end
			elseif kind == OP_RESOLVE then
				-- Scans visit entities in a stable order and neighbouring entities tend to share an archetype, so the row before the previous one is
				-- tried first.
				local pr0 = row0 - 1
				local en0 = ent0
				if en0 ~= nil and pr0 >= 1 and en0[pr0] == e then
					row0 = pr0
					row = pr0
				else
					local r = sparse_array[key]
					row = r.row
					row0 = row
					local a = r.archetype
					if a ~= arc0 then
						arc0 = a
						cm = a.columns_map
						ent0 = a.entities
					end
				end
				ok = true
			elseif kind == OP_DF_FETCH then
				local p = op.pool :: pool
				local idx = if key > p.map_max then 0 else buffer.readu32(p.map, key * 4)
				if idx == 0 then
					ok = false
				else
					output[op.k] = p.values[idx]
					ok = true
				end
			elseif kind == OP_DF_CHECK then
				local p = op.pool :: pool
				ok = key <= p.map_max and buffer.readu32(p.map, key * 4) ~= 0
			elseif kind == OP_DF_NOT then
				local p = op.pool :: pool
				ok = key > p.map_max or buffer.readu32(p.map, key * 4) == 0
			elseif kind == OP_COL_FETCH then
				if op.pa ~= arc0 then
					op.pa = arc0
					op.pc = cm[op.id]
				end
				local column = op.pc
				if column == nil then
					ok = false
				else
					output[op.k] = column[row]
					ok = true
				end
			elseif kind == OP_COL_CHECK then
				if op.pa ~= arc0 then
					op.pa = arc0
					op.pc = cm[op.id]
				end
				ok = op.pc ~= nil
			elseif kind == OP_COL_NOT then
				if op.pa ~= arc0 then
					op.pa = arc0
					op.pc = cm[op.id]
				end
				ok = op.pc == nil
			elseif kind == OP_WC_FETCH then
				output[op.k] = plan_wc_fetch(op.id, e)
				ok = true
			elseif kind == OP_UNION_NOT then
				ok = true
				for _, p in op.pools :: { pool } do
					if key <= p.map_max and buffer.readu32(p.map, key * 4) ~= 0 then
						ok = false
						break
					end
				end
			elseif kind == OP_UNION_FETCH then
				if op.pa ~= arc0 then
					op.pa = arc0
					op.pc = cm[op.id]
				end
				local column = op.pc
				if column then
					if op.k ~= 0 then
						output[op.k] = column[row]
					end
					ok = true
				else
					ok = false
					for _, p in op.pools :: { pool } do
						local idx = if key > p.map_max then 0 else buffer.readu32(p.map, key * 4)
						if idx ~= 0 then
							if op.k ~= 0 then
								output[op.k] = p.values[idx]
							end
							ok = true
							break
						end
					end
				end
			else -- OP_UNION_DEDUPE
				ok = true
				local pools = op.pools :: { pool }
				for j = 1, src3 - 1 do
					local p = pools[j]
					if key <= p.map_max and buffer.readu32(p.map, key * 4) ~= 0 then
						ok = false
						break
					end
				end
			end
			local nxt = if ok then op.on_ok else op.on_fail
			if nxt > 0 then
				ip = nxt
			elseif nxt == -1 then
				ip = rp
				if n_ids == 1 then
					return e, output[1]
				elseif n_ids == 2 then
					return e, output[1], output[2]
				elseif n_ids == 3 then
					return e, output[1], output[2], output[3]
				elseif n_ids == 4 then
					return e, output[1], output[2], output[3], output[4]
				end
				return e, unpack(output, 1, n_ids)
			else
				ip = rp
				return nil
			end
		end
	end
	query.next = it
	return it
end

local function query_iter_df_init(query: query): () -> (i53, ...any)
	local world = query.world
	local component_index = world.component_index
	local ids = query.ids
	local n_ids = #ids

	if query.df_union_with ~= nil or query.df_union_without ~= nil then
		return query_iter_df_plan(query)
	end

	local df_with = query.df_with :: { i53 }
	local df_without = query.df_without

	local function fetch_value(id: i53, e: i53): any
		local sparse = component_index[id].sparse :: pool
		local idx = pool_find(sparse, e)
		local v = sparse.values[idx]

    	-- NOTE(marcus): Since DontFragment terms lack wildcard aliased columns
    	-- because they are disparate sets, we take the first target found and use
    	-- that. It is still O(1) so it should be fairly acceptable.
		if ECS_IS_PAIR(id) and ECS_PAIR_SECOND(id) == EcsWildcard then
			local pair_id = if sparse.exclusive then v else v[1]
			local psparse = component_index[pair_id].sparse :: pool
			local pidx = pool_find(psparse, e)
			v = if pidx ~= 0 then psparse.values[pidx] else nil
		end
		return v
	end

	local output = table.create(n_ids)

	local plan_pool 	= {} :: { [number]: pool }
	local planned  		= {} :: { [i53]: boolean }
	local df_ks 		= {} :: { number } -- queried plain DontFragment ids
	local wc_ks 		= {} :: { number } -- queried (R, *) DontFragment wildcards
	local col_ks		= {} :: { number } -- queried fragmenting ids
	local n_df_ks 		= 0
	local n_wc_ks 		= 0
	local n_col_ks 		= 0

	for k = 1, n_ids do
		local id = ids[k]
		local idr = component_index[id]
		local sp = idr and idr.sparse
		if sp then
			if ECS_IS_PAIR(id) and ECS_PAIR_SECOND(id) == EcsWildcard then
				n_wc_ks += 1
				wc_ks[n_wc_ks] = k
			else
				n_df_ks += 1
				df_ks[n_df_ks] = k
				plan_pool[k] = sp
				planned[id] = true
			end
		else
			n_col_ks += 1
			col_ks[n_col_ks] = k
		end
	end

	local check_pools: { pool }?
	if df_with then
		local arr = {}
		local n_arr = 0

		for _, id in df_with do
			if not planned[id] then
				local idr_c = component_index[id]
				if not idr_c then
					return NOOP :: any
				end
				n_arr += 1
				arr[n_arr] = idr_c.sparse :: pool
			end
		end

		if n_arr > 0 then
			check_pools = arr
		end
	end
	local without_pools: { pool }?
	if df_without then
		local arr = {}
		local n_arr = 0

		for _, id in df_without do
			local idr_c = component_index[id]
			if idr_c then
				n_arr += 1
				arr[n_arr] = idr_c.sparse :: pool
			end
		end

		if n_arr > 0 then
			without_pools = arr
		end
	end

	local has_wcs = n_wc_ks > 0
	local single_df_k: number = if n_df_ks == 1 then df_ks[1] else 0
	local single_df_pool: pool? = if n_df_ks == 1 then plan_pool[df_ks[1]] else nil
	local single_check: pool? = if check_pools and #check_pools == 1 then check_pools[1] else nil
	local single_without: pool? = if without_pools and #without_pools == 1 then without_pools[1] else nil

	local sdf_map: buffer, sdf_max: number, sdf_values: { any }
	if single_df_pool then
		sdf_map = single_df_pool.map
		sdf_max = single_df_pool.map_max
		sdf_values = single_df_pool.values
	end

	local sc_map: buffer, sc_max: number
	if single_check then
		sc_map = single_check.map
		sc_max = single_check.map_max
	end

	local swo_map: buffer, swo_max: number
	if single_without then
		swo_map = single_without.map
		swo_max = single_without.map_max
	end

	if query.df_only then
		local src: pool?
		local s_pos = 0

		for j = 1, n_df_ks do
			local k = df_ks[j]
			local sp = plan_pool[k]
			if src == nil or sp.size < (src :: pool).size then
				src = sp
				s_pos = k
			end
		end

		if src == nil then
			for _, id in df_with do
				local sp = component_index[id].sparse :: pool
				if src == nil or sp.size < (src :: pool).size then
					src = sp
				end
			end
		end
		local src_pool = src :: pool
		local src_entities = src_pool.entities
		local src_values = src_pool.values
		local n = src_pool.size

		local frag_without = query.df_frag_without
		local sparse_array = world.entity_index.sparse_array

		if check_pools == nil and without_pools == nil and frag_without == nil then
			if single_df_pool == src_pool and n_ids == 1 then
				@native
				local function it(): any
					local i = n
					if i < 1 then
						return nil
					end
					local j = i - 1
					n = j
					return buffer.readf64(src_entities, j * 8), src_values[i]
				end

				query.next = it

				return it

			elseif n_ids == 2 and n_df_ks == 2 then
				if s_pos == 1 then
					local other = plan_pool[2]
					local other_map = other.map
					local other_max = other.map_max
					local other_values = other.values

					@native
					local function it(): any
						for i = n, 1, -1 do
							local j = i - 1
							local e = buffer.readf64(src_entities, j * 8)
							local key = ECS_ENTITY_T_LO(e)
							local idx = if key > other_max then 0 else buffer.readu32(other_map, key * 4)
							if idx == 0 then
								continue
							end

							n = j

							return e, src_values[i], other_values[idx]
						end

						n = 0

						return nil
					end

					query.next = it

					return it
				end

				local other = plan_pool[1]
				local other_map = other.map
				local other_max = other.map_max
				local other_values = other.values

				@native
				local function it(): any
					for i = n, 1, -1 do
						local j = i - 1
						local e = buffer.readf64(src_entities, j * 8)
						local key = ECS_ENTITY_T_LO(e)
						local idx = if key > other_max then 0 else buffer.readu32(other_map, key * 4)
						if idx == 0 then
							continue
						end

						n = j

						return e, other_values[idx], src_values[i]
					end

					n = 0

					return nil
				end
				query.next = it
				return it
			elseif n_ids == 3 and n_df_ks == 3 then
				if s_pos == 1 then
					local pool2 = plan_pool[2]
					local map2 = pool2.map
					local max2 = pool2.map_max
					local values2 = pool2.values
					local pool3 = plan_pool[3]
					local map3 = pool3.map
					local max3 = pool3.map_max
					local values3 = pool3.values

					@native
					local function it(): any
						for i = n, 1, -1 do
							local j = i - 1
							local e = buffer.readf64(src_entities, j * 8)
							local key = ECS_ENTITY_T_LO(e)
							local idx2 = if key > max2 then 0 else buffer.readu32(map2, key * 4)
							if idx2 == 0 then
								continue
							end
							local idx3 = if key > max3 then 0 else buffer.readu32(map3, key * 4)
							if idx3 == 0 then
								continue
							end

							n = j

							return e, src_values[i], values2[idx2], values3[idx3]
						end

						n = 0

						return nil
					end

					query.next = it

					return it
				end
				local pool2 = plan_pool[1]
				local map2 = pool2.map
				local max2 = pool2.map_max
				local values2 = pool2.values
				local pool3 = plan_pool[if s_pos == 3 then 2 else 3]
				local map3 = pool3.map
				local max3 = pool3.map_max
				local values3 = pool3.values
				@native
				local function it(): any
					for i = n, 1, -1 do
						local j = i - 1
						local e = buffer.readf64(src_entities, j * 8)
						local key = ECS_ENTITY_T_LO(e)
						local idx2 = if key > max2 then 0 else buffer.readu32(map2, key * 4)
						if idx2 == 0 then
							continue
						end
						local idx3 = if key > max3 then 0 else buffer.readu32(map3, key * 4)
						if idx3 == 0 then
							continue
						end

						n = j

						if s_pos == 2 then
							return e, values2[idx2], src_values[i], values3[idx3]
						end

						return e, values2[idx2], values3[idx3], src_values[i]
					end

					n = 0

					return nil
				end

				query.next = it

				return it
			elseif n_ids == 4 and n_df_ks == 4 then
				if s_pos == 1 then
					local pool2 = plan_pool[2]
					local map2 = pool2.map
					local max2 = pool2.map_max
					local values2 = pool2.values
					local pool3 = plan_pool[3]
					local map3 = pool3.map
					local max3 = pool3.map_max
					local values3 = pool3.values
					local pool4 = plan_pool[4]
					local map4 = pool4.map
					local max4 = pool4.map_max
					local values4 = pool4.values
					@native
					local function it(): any
						for i = n, 1, -1 do
							local j = i - 1
							local e = buffer.readf64(src_entities, j * 8)
							local key = ECS_ENTITY_T_LO(e)
							local idx2 = if key > max2 then 0 else buffer.readu32(map2, key * 4)
							if idx2 == 0 then
								continue
							end
							local idx3 = if key > max3 then 0 else buffer.readu32(map3, key * 4)
							if idx3 == 0 then
								continue
							end
							local idx4 = if key > max4 then 0 else buffer.readu32(map4, key * 4)
							if idx4 == 0 then
								continue
							end

							n = j

							return e, src_values[i], values2[idx2], values3[idx3], values4[idx4]
						end

						n = 0

						return nil
					end

					query.next = it

					return it
				end
				local pool2 = plan_pool[1]
				local map2 = pool2.map
				local max2 = pool2.map_max
				local values2 = pool2.values
				local pool3 = plan_pool[if s_pos <= 2 then 3 else 2]
				local map3 = pool3.map
				local max3 = pool3.map_max
				local values3 = pool3.values
				local pool4 = plan_pool[if s_pos == 4 then 3 else 4]
				local map4 = pool4.map
				local max4 = pool4.map_max
				local values4 = pool4.values
				@native
				local function it(): any
					for i = n, 1, -1 do
						local j = i - 1
						local e = buffer.readf64(src_entities, j * 8)
						local key = ECS_ENTITY_T_LO(e)
						local idx2 = if key > max2 then 0 else buffer.readu32(map2, key * 4)
						if idx2 == 0 then
							continue
						end
						local idx3 = if key > max3 then 0 else buffer.readu32(map3, key * 4)
						if idx3 == 0 then
							continue
						end
						local idx4 = if key > max4 then 0 else buffer.readu32(map4, key * 4)
						if idx4 == 0 then
							continue
						end

						n = j

						if s_pos == 2 then
							return e, values2[idx2], src_values[i], values3[idx3], values4[idx4]
						elseif s_pos == 3 then
							return e, values2[idx2], values3[idx3], src_values[i], values4[idx4]
						end

						return e, values2[idx2], values3[idx3], values4[idx4], src_values[i]
					end

					n = 0

					return nil
				end

				query.next = it

				return it
			end
		end

		if n_ids >= 5 then

			local function slot(k: number): (number, buffer, number, { any }, i53)
				if k > n_ids then
					return 0, nil :: any, nil :: any, nil :: any, nil :: any
				end
				local p = plan_pool[k]
				if p == src_pool then
					return 2, nil :: any, nil :: any, nil :: any, nil :: any
				elseif p then
					return 1, p.map, p.map_max, p.values, nil :: any
				end
				return 3, nil :: any, nil :: any, nil :: any, ids[k]
			end

			local kind1, map1, max1, values1, id1 = slot(1)
			local kind2, map2, max2, values2, id2 = slot(2)
			local kind3, map3, max3, values3, id3 = slot(3)
			local kind4, map4, max4, values4, id4 = slot(4)
			local kind5, map5, max5, values5, id5 = slot(5)
			local kind6, map6, max6, values6, id6 = slot(6)
			local kind7, map7, max7, values7, id7 = slot(7)
			local kind8, map8, max8, values8, id8 = slot(8)

			local sp_probe_out: { number } = NULL_ARRAY :: any
			local sp_pools: { pool } = NULL_ARRAY :: any
			local sp_vals: { { any } } = NULL_ARRAY :: any
			local sp_src_out: { number } = NULL_ARRAY :: any
			local sp_fetch_out: { number } = NULL_ARRAY :: any
			local sp_fetch_ids: { i53 } = NULL_ARRAY :: any
			local n_sp_probe = 0
			local n_sp_src = 0
			local n_sp_fetch = 0

			if n_ids > 8 then
				sp_probe_out = {}
				sp_pools = {}
				sp_vals = {}
				sp_src_out = {}
				sp_fetch_out = {}
				sp_fetch_ids = {}

				for k = 9, n_ids do
					local p = plan_pool[k]
					if p == src_pool then
						n_sp_src += 1
						sp_src_out[n_sp_src] = k - 8
					elseif p then
						n_sp_probe += 1
						sp_probe_out[n_sp_probe] = k - 8
						sp_pools[n_sp_probe] = p
						sp_vals[n_sp_probe] = p.values
					else
						n_sp_fetch += 1
						sp_fetch_out[n_sp_fetch] = k - 8
						sp_fetch_ids[n_sp_fetch] = ids[k]
					end
				end
			end

			@native
			local function it(): any
				for i = n, 1, -1 do
					local i0 = i - 1
					local e = buffer.readf64(src_entities, i0 * 8)
					local key = ECS_ENTITY_T_LO(e)

					local v1, v2, v3, v4, v5, v6, v7, v8
					if kind1 == 1 then
						local idx = if key > max1 then 0 else buffer.readu32(map1, key * 4)
						if idx == 0 then
							continue
						end
						v1 = values1[idx]
					end
					if kind2 == 1 then
						local idx = if key > max2 then 0 else buffer.readu32(map2, key * 4)
						if idx == 0 then
							continue
						end
						v2 = values2[idx]
					end
					if kind3 == 1 then
						local idx = if key > max3 then 0 else buffer.readu32(map3, key * 4)
						if idx == 0 then
							continue
						end
						v3 = values3[idx]
					end
					if kind4 == 1 then
						local idx = if key > max4 then 0 else buffer.readu32(map4, key * 4)
						if idx == 0 then
							continue
						end
						v4 = values4[idx]
					end
					if kind5 == 1 then
						local idx = if key > max5 then 0 else buffer.readu32(map5, key * 4)
						if idx == 0 then
							continue
						end
						v5 = values5[idx]
					end
					if kind6 == 1 then
						local idx = if key > max6 then 0 else buffer.readu32(map6, key * 4)
						if idx == 0 then
							continue
						end
						v6 = values6[idx]
					end
					if kind7 == 1 then
						local idx = if key > max7 then 0 else buffer.readu32(map7, key * 4)
						if idx == 0 then
							continue
						end
						v7 = values7[idx]
					end
					if kind8 == 1 then
						local idx = if key > max8 then 0 else buffer.readu32(map8, key * 4)
						if idx == 0 then
							continue
						end
						v8 = values8[idx]
					end
					local ok = true
					for j = 1, n_sp_probe do
						local p = sp_pools[j]
						local idx = if key > p.map_max then 0 else buffer.readu32(p.map, key * 4)
						if idx == 0 then
							ok = false
							break
						end
						output[sp_probe_out[j]] = sp_vals[j][idx]
					end
					if not ok then
						continue
					end

					if sc_map then
						if key > sc_max or buffer.readu32(sc_map, key * 4) == 0 then
							continue
						end
					elseif check_pools then
						for _, p in check_pools :: { pool } do
							if key > p.map_max or buffer.readu32(p.map, key * 4) == 0 then
								ok = false
								break
							end
						end
						if not ok then
							continue
						end
					end

					if swo_map then
						if key <= swo_max and buffer.readu32(swo_map, key * 4) ~= 0 then
							continue
						end
					elseif without_pools then
						for _, p in without_pools :: { pool } do
							if key <= p.map_max and buffer.readu32(p.map, key * 4) ~= 0 then
								ok = false
								break
							end
						end
						if not ok then
							continue
						end
					end

					if frag_without then
						local fw = frag_without :: { i53 }
						local r = sparse_array[key]
						local columns_map = r.archetype.columns_map
						local skip = false
						for _, id in fw do
							if columns_map[id] then
								skip = true
								break
							end
						end
						if skip then
							continue
						end
					end

					if n_ids == 0 then
						n = i0
						return e
					end

					if kind1 == 2 then
						v1 = src_values[i]
					elseif kind1 == 3 then
						v1 = fetch_value(id1, e)
					end
					if kind2 == 2 then
						v2 = src_values[i]
					elseif kind2 == 3 then
						v2 = fetch_value(id2, e)
					end
					if kind3 == 2 then
						v3 = src_values[i]
					elseif kind3 == 3 then
						v3 = fetch_value(id3, e)
					end
					if kind4 == 2 then
						v4 = src_values[i]
					elseif kind4 == 3 then
						v4 = fetch_value(id4, e)
					end
					if kind5 == 2 then
						v5 = src_values[i]
					elseif kind5 == 3 then
						v5 = fetch_value(id5, e)
					end
					if kind6 == 2 then
						v6 = src_values[i]
					elseif kind6 == 3 then
						v6 = fetch_value(id6, e)
					end
					if kind7 == 2 then
						v7 = src_values[i]
					elseif kind7 == 3 then
						v7 = fetch_value(id7, e)
					end
					if kind8 == 2 then
						v8 = src_values[i]
					elseif kind8 == 3 then
						v8 = fetch_value(id8, e)
					end

					for j = 1, n_sp_src do
						output[sp_src_out[j]] = src_values[i]
					end
					for j = 1, n_sp_fetch do
						output[sp_fetch_out[j]] = fetch_value(sp_fetch_ids[j], e)
					end

					n = i0

					if n_ids == 1 then
						return e, v1
					elseif n_ids == 2 then
						return e, v1, v2
					elseif n_ids == 3 then
						return e, v1, v2, v3
					elseif n_ids == 4 then
						return e, v1, v2, v3, v4
					elseif n_ids == 5 then
						return e, v1, v2, v3, v4, v5
					elseif n_ids == 6 then
						return e, v1, v2, v3, v4, v5, v6
					elseif n_ids == 7 then
						return e, v1, v2, v3, v4, v5, v6, v7
					elseif n_ids == 8 then
						return e, v1, v2, v3, v4, v5, v6, v7, v8
					end

					return e, v1, v2, v3, v4, v5, v6, v7, v8, unpack(output, 1, n_ids - 8)
				end

				n = 0

				return nil
			end

			query.next = it

			return it
		end

		local src_ks: { number } = {}
		local other_ks: { number } = {}
		local other_pools: { pool } = {}
		local other_vals: { { any } } = {}
		local n_src_ks = 0
		local n_other_ks = 0

		for j = 1, n_df_ks do
			local k = df_ks[j]
			if plan_pool[k] == src_pool then
				n_src_ks += 1
				src_ks[n_src_ks] = k
			else
				n_other_ks += 1
				other_ks[n_other_ks] = k
				local p = plan_pool[k]
				other_pools[n_other_ks] = p
				other_vals[n_other_ks] = p.values
			end
		end

		@native
		local function it(): any
			for i = n, 1, -1 do
				local i0 = i - 1
				local e = buffer.readf64(src_entities, i0 * 8)
				local key = ECS_ENTITY_T_LO(e)

				local ok = true
				for j = 1, n_other_ks do
					local p = other_pools[j]
					local idx = if key > p.map_max then 0 else buffer.readu32(p.map, key * 4)
					if idx == 0 then
						ok = false
						break
					end
					output[other_ks[j]] = other_vals[j][idx]
				end
				if not ok then
					continue
				end
				if sc_map then
					if key > sc_max or buffer.readu32(sc_map, key * 4) == 0 then
						continue
					end
				elseif check_pools then
					for _, p in check_pools :: { pool } do
						if key > p.map_max or buffer.readu32(p.map, key * 4) == 0 then
							ok = false
							break
						end
					end
					if not ok then
						continue
					end
				end
				if swo_map then
					if key <= swo_max and buffer.readu32(swo_map, key * 4) ~= 0 then
						continue
					end
				elseif without_pools then
					for _, p in without_pools :: { pool } do
						if key <= p.map_max and buffer.readu32(p.map, key * 4) ~= 0 then
							ok = false
							break
						end
					end
					if not ok then
						continue
					end
				end

				if frag_without then
					local fw = frag_without :: { i53 }
					local r = sparse_array[key]
					local columns_map = r.archetype.columns_map
					local skip = false
					for _, id in fw do
						if columns_map[id] then
							skip = true
							break
						end
					end
					if skip then
						continue
					end
				end

				if n_ids == 0 then
					n = i0
					return e
				end

				for j = 1, n_src_ks do
					output[src_ks[j]] = src_values[i]
				end

				if has_wcs then
					for j = 1, n_wc_ks do
						local k = wc_ks[j]
						output[k] = fetch_value(ids[k], e)
					end
				end

				n = i0

				if n_ids == 1 then
					return e, output[1]
				elseif n_ids == 2 then
					return e, output[1], output[2]
				elseif n_ids == 3 then
					return e, output[1], output[2], output[3]
				end

				return e, output[1], output[2], output[3], output[4]
			end

			n = 0

			return nil
		end
		query.next = it
		return it
	end

	local mixed_src = plan_pool[1]
	if mixed_src then
		local src_entities = mixed_src.entities
		local src_values = mixed_src.values
		local n = mixed_src.size
		local sparse_array = world.entity_index.sparse_array

		local queried: { [i53]: boolean } = {}
		for j = 1, n_col_ks do
			queried[ids[col_ks[j]]] = true
		end

		local frag_with: { i53 } = {}
		local n_frag_with = 0

		for _, id in query.filter_with do
			local idr = component_index[id]
			if not (idr and idr.sparse) and not queried[id] then
				n_frag_with += 1
				frag_with[n_frag_with] = id
			end
		end

		local frag_without: { i53 }?
		local filter_without = query.filter_without
		if filter_without then
			local arr = {}
			local n_arr = 0
			for _, id in filter_without do
				local idr = component_index[id]
				if not (idr and idr.sparse) then
					n_arr += 1
					arr[n_arr] = id
				end
			end
			if n_arr > 0 then
				frag_without = arr
			end
		end

		local other_ks: { number } = {}
		local n_other_ks = 0
		for j = 1, n_df_ks do
			local k = df_ks[j]
			if k ~= 1 then
				n_other_ks += 1
				other_ks[n_other_ks] = k
			end
		end

		if n_ids == 2 and n_col_ks == 1 and n_other_ks == 0 and n_frag_with == 0
			and frag_without == nil and check_pools == nil and without_pools == nil
			and not has_wcs
		then
			-- NOTE(marcus): Pool neighbours usually share an archetype, so the previous archetype and row are tried before the record lookup.

			local col_id = ids[2]
			local prev_arch: archetype? = nil
			local prev_col: Column? = nil
			local prev_ents: { i53 }? = nil
			local prev_row = 0

			@native
			local function it(): any
				for j = n, 1, -1 do
					local j0 = j - 1
					local e = buffer.readf64(src_entities, j0 * 8)
					local row = prev_row - 1
					local pe = prev_ents
					if pe ~= nil and row >= 1 and pe[row] == e then
						prev_row = row
					else
						local r = sparse_array[ECS_ENTITY_T_LO(e)]
						row = r.row
						prev_row = row
						local arch = r.archetype
						if arch ~= prev_arch then
							prev_arch = arch
							prev_col = arch.columns_map[col_id]
							prev_ents = arch.entities
						end
					end
					local col = prev_col
					if col == nil then
						continue
					end

					n = j0

					return e, src_values[j], col[row]
				end

				n = 0

				return nil
			end

			query.next = it

			return it
		end

		if (n_ids == 3 or n_ids == 4) and n_col_ks >= 1 and n_frag_with == 0
			and frag_without == nil and check_pools == nil and without_pools == nil
			and not has_wcs then
			local pool2 = plan_pool[2]
			local pool3 = plan_pool[3]
			local id2 = ids[2]
			local id3 = ids[3]
			local map2: buffer, max2: number, values2: { any }
			if pool2 then
				map2 = pool2.map
				max2 = pool2.map_max
				values2 = pool2.values
			end
			local map3: buffer, max3: number, values3: { any }
			if pool3 then
				map3 = pool3.map
				max3 = pool3.map_max
				values3 = pool3.values
			end
			local prev_arch: archetype? = nil
			local prev_ents: { i53 }? = nil
			local prev_row = 0
			local col2: Column? = nil
			local col3: Column? = nil

			if n_ids == 3 then
				@native
				local function it(): any
					for j = n, 1, -1 do
						local j0 = j - 1
						local e = buffer.readf64(src_entities, j0 * 8)
						local key = ECS_ENTITY_T_LO(e)
						local v2, v3
						if map2 then
							local idx = if key > max2 then 0 else buffer.readu32(map2, key * 4)
							if idx == 0 then
								continue
							end
							v2 = values2[idx]
						end
						if map3 then
							local idx = if key > max3 then 0 else buffer.readu32(map3, key * 4)
							if idx == 0 then
								continue
							end
							v3 = values3[idx]
						end
						local row = prev_row - 1
						local pe = prev_ents
						if pe ~= nil and row >= 1 and pe[row] == e then
							prev_row = row
						else
							local r = sparse_array[key]
							row = r.row
							prev_row = row
							local arch = r.archetype
							if arch ~= prev_arch then
								prev_arch = arch
								prev_ents = arch.entities
								local cm = arch.columns_map
								if pool2 == nil then
									col2 = cm[id2]
								end
								if pool3 == nil then
									col3 = cm[id3]
								end
							end
						end
						if pool2 == nil then
							local col = col2
							if col == nil then
								continue
							end
							v2 = col[row]
						end
						if pool3 == nil then
							local col = col3
							if col == nil then
								continue
							end
							v3 = col[row]
						end
						n = j0
						return e, src_values[j], v2, v3
					end

					n = 0

					return nil
				end

				query.next = it

				return it
			end

			local pool4 = plan_pool[4]
			local id4 = ids[4]
			local map4: buffer, max4: number, values4: { any }
			if pool4 then
				map4 = pool4.map
				max4 = pool4.map_max
				values4 = pool4.values
			end
			local col4: Column? = nil

			@native
			local function it(): any
				for j = n, 1, -1 do
					local j0 = j - 1
					local e = buffer.readf64(src_entities, j0 * 8)
					local key = ECS_ENTITY_T_LO(e)
					local v2, v3, v4
					if map2 then
						local idx = if key > max2 then 0 else buffer.readu32(map2, key * 4)
						if idx == 0 then
							continue
						end
						v2 = values2[idx]
					end
					if map3 then
						local idx = if key > max3 then 0 else buffer.readu32(map3, key * 4)
						if idx == 0 then
							continue
						end
						v3 = values3[idx]
					end
					if map4 then
						local idx = if key > max4 then 0 else buffer.readu32(map4, key * 4)
						if idx == 0 then
							continue
						end
						v4 = values4[idx]
					end
					local row = prev_row - 1
					local pe = prev_ents
					if pe ~= nil and row >= 1 and pe[row] == e then
						prev_row = row
					else
						local r = sparse_array[key]
						row = r.row
						prev_row = row
						local arch = r.archetype
						if arch ~= prev_arch then
							prev_arch = arch
							prev_ents = arch.entities
							local cm = arch.columns_map
							if pool2 == nil then
								col2 = cm[id2]
							end
							if pool3 == nil then
								col3 = cm[id3]
							end
							if pool4 == nil then
								col4 = cm[id4]
							end
						end
					end
					if pool2 == nil then
						local col = col2
						if col == nil then
							continue
						end
						v2 = col[row]
					end
					if pool3 == nil then
						local col = col3
						if col == nil then
							continue
						end
						v3 = col[row]
					end
					if pool4 == nil then
						local col = col4
						if col == nil then
							continue
						end
						v4 = col[row]
					end
					n = j0
					return e, src_values[j], v2, v3, v4
				end

				n = 0

				return nil
			end

			query.next = it

			return it
		end

		if n_ids >= 5 then
			local wc_pos: { [number]: boolean }? = nil
			if n_wc_ks > 0 then
				local wp = {}
				for x = 1, n_wc_ks do
					wp[wc_ks[x]] = true
				end
				wc_pos = wp
			end

			local function slot(k: number): (number, buffer, number, { any }, i53)
				if k > n_ids then
					return 0, nil :: any, nil :: any, nil :: any, nil :: any
				end
				local p = plan_pool[k]
				if p then
					return 1, p.map, p.map_max, p.values, nil :: any
				elseif wc_pos and wc_pos[k] then
					return 3, nil :: any, nil :: any, nil :: any, ids[k]
				end
				return 2, nil :: any, nil :: any, nil :: any, ids[k]
			end

			local kind2, map2, max2, values2, id2 = slot(2)
			local kind3, map3, max3, values3, id3 = slot(3)
			local kind4, map4, max4, values4, id4 = slot(4)
			local kind5, map5, max5, values5, id5 = slot(5)
			local kind6, map6, max6, values6, id6 = slot(6)
			local kind7, map7, max7, values7, id7 = slot(7)
			local kind8, map8, max8, values8, id8 = slot(8)

			local sp_probe_out: { number } = NULL_ARRAY :: any
			local sp_pools: { pool } = NULL_ARRAY :: any
			local sp_vals: { { any } } = NULL_ARRAY :: any
			local sp_col_out: { number } = NULL_ARRAY :: any
			local sp_col_ids: { i53 } = NULL_ARRAY :: any
			local sp_cols: { [number]: Column } = NULL_ARRAY :: any
			local sp_fetch_out: { number } = NULL_ARRAY :: any
			local sp_fetch_ids: { i53 } = NULL_ARRAY :: any
			local n_sp_probe = 0
			local n_sp_col = 0
			local n_sp_fetch = 0

			if n_ids > 8 then
				sp_probe_out = {}
				sp_pools = {}
				sp_vals = {}
				sp_col_out = {}
				sp_col_ids = {}
				sp_cols = {}
				sp_fetch_out = {}
				sp_fetch_ids = {}

				for k = 9, n_ids do
					local p = plan_pool[k]
					if p then
						n_sp_probe += 1
						sp_probe_out[n_sp_probe] = k - 8
						sp_pools[n_sp_probe] = p
						sp_vals[n_sp_probe] = p.values
					elseif wc_pos and wc_pos[k] then
						n_sp_fetch += 1
						sp_fetch_out[n_sp_fetch] = k - 8
						sp_fetch_ids[n_sp_fetch] = ids[k]
					else
						n_sp_col += 1
						sp_col_out[n_sp_col] = k - 8
						sp_col_ids[n_sp_col] = ids[k]
					end
				end
			end

			local col2: Column?, col3: Column?, col4: Column?, col5: Column?
			local col6: Column?, col7: Column?, col8: Column?
			local needs_arch = n_col_ks > 0 or n_frag_with > 0 or frag_without ~= nil
			local prev_arch: archetype? = nil
			local prev_cm: { [i53]: Column } = NULL_ARRAY :: any
			local prev_ents: { i53 }? = nil
			local prev_row = 0

			@native
			local function it(): any
				for j = n, 1, -1 do
					local j0 = j - 1
					local e = buffer.readf64(src_entities, j0 * 8)
					local key = ECS_ENTITY_T_LO(e)
					local v2, v3, v4, v5, v6, v7, v8
					if kind2 == 1 then
						local idx = if key > max2 then 0 else buffer.readu32(map2, key * 4)
						if idx == 0 then
							continue
						end
						v2 = values2[idx]
					end
					if kind3 == 1 then
						local idx = if key > max3 then 0 else buffer.readu32(map3, key * 4)
						if idx == 0 then
							continue
						end
						v3 = values3[idx]
					end
					if kind4 == 1 then
						local idx = if key > max4 then 0 else buffer.readu32(map4, key * 4)
						if idx == 0 then
							continue
						end
						v4 = values4[idx]
					end
					if kind5 == 1 then
						local idx = if key > max5 then 0 else buffer.readu32(map5, key * 4)
						if idx == 0 then
							continue
						end
						v5 = values5[idx]
					end
					if kind6 == 1 then
						local idx = if key > max6 then 0 else buffer.readu32(map6, key * 4)
						if idx == 0 then
							continue
						end
						v6 = values6[idx]
					end
					if kind7 == 1 then
						local idx = if key > max7 then 0 else buffer.readu32(map7, key * 4)
						if idx == 0 then
							continue
						end
						v7 = values7[idx]
					end
					if kind8 == 1 then
						local idx = if key > max8 then 0 else buffer.readu32(map8, key * 4)
						if idx == 0 then
							continue
						end
						v8 = values8[idx]
					end
					local ok = true
					for x = 1, n_sp_probe do
						local p = sp_pools[x]
						local idx = if key > p.map_max then 0 else buffer.readu32(p.map, key * 4)
						if idx == 0 then
							ok = false
							break
						end
						output[sp_probe_out[x]] = sp_vals[x][idx]
					end

					if not ok then
						continue
					end

					if sc_map then
						if key > sc_max or buffer.readu32(sc_map, key * 4) == 0 then
							continue
						end
					elseif check_pools then
						for _, p in check_pools :: { pool } do
							if key > p.map_max or buffer.readu32(p.map, key * 4) == 0 then
								ok = false
								break
							end
						end
						if not ok then
							continue
						end
					end

					if swo_map then
						if key <= swo_max and buffer.readu32(swo_map, key * 4) ~= 0 then
							continue
						end
					elseif without_pools then
						for _, p in without_pools :: { pool } do
							if key <= p.map_max and buffer.readu32(p.map, key * 4) ~= 0 then
								ok = false
								break
							end
						end
						if not ok then
							continue
						end
					end

					local row = 0
					if needs_arch then
						row = prev_row - 1
						local pe = prev_ents
						if pe ~= nil and row >= 1 and pe[row] == e then
							prev_row = row
						else
							local r = sparse_array[key]
							row = r.row
							prev_row = row
							local arch = r.archetype
							if arch ~= prev_arch then
								prev_arch = arch
								prev_ents = arch.entities
								local cm = arch.columns_map
								prev_cm = cm
								if kind2 == 2 then
									col2 = cm[id2]
								end
								if kind3 == 2 then
									col3 = cm[id3]
								end
								if kind4 == 2 then
									col4 = cm[id4]
								end
								if kind5 == 2 then
									col5 = cm[id5]
								end
								if kind6 == 2 then
									col6 = cm[id6]
								end
								if kind7 == 2 then
									col7 = cm[id7]
								end
								if kind8 == 2 then
									col8 = cm[id8]
								end
								for x = 1, n_sp_col do
									sp_cols[x] = cm[sp_col_ids[x]]
								end
							end
						end

						for x = 1, n_frag_with do
							if not prev_cm[frag_with[x]] then
								ok = false
								break
							end
						end

						if not ok then
							continue
						end

						if frag_without then
							for _, id in frag_without :: { i53 } do
								if prev_cm[id] then
									ok = false
									break
								end
							end
							if not ok then
								continue
							end
						end
					end

					if kind2 == 2 then
						local col = col2
						if col == nil then
							continue
						end
						v2 = col[row]
					elseif kind2 == 3 then
						v2 = fetch_value(id2, e)
					end
					if kind3 == 2 then
						local col = col3
						if col == nil then
							continue
						end
						v3 = col[row]
					elseif kind3 == 3 then
						v3 = fetch_value(id3, e)
					end
					if kind4 == 2 then
						local col = col4
						if col == nil then
							continue
						end
						v4 = col[row]
					elseif kind4 == 3 then
						v4 = fetch_value(id4, e)
					end
					if kind5 == 2 then
						local col = col5
						if col == nil then
							continue
						end
						v5 = col[row]
					elseif kind5 == 3 then
						v5 = fetch_value(id5, e)
					end
					if kind6 == 2 then
						local col = col6
						if col == nil then
							continue
						end
						v6 = col[row]
					elseif kind6 == 3 then
						v6 = fetch_value(id6, e)
					end
					if kind7 == 2 then
						local col = col7
						if col == nil then
							continue
						end
						v7 = col[row]
					elseif kind7 == 3 then
						v7 = fetch_value(id7, e)
					end
					if kind8 == 2 then
						local col = col8
						if col == nil then
							continue
						end
						v8 = col[row]
					elseif kind8 == 3 then
						v8 = fetch_value(id8, e)
					end
					for x = 1, n_sp_col do
						local col = sp_cols[x]
						if col == nil then
							ok = false
							break
						end
						output[sp_col_out[x]] = col[row]
					end
					if not ok then
						continue
					end
					for x = 1, n_sp_fetch do
						output[sp_fetch_out[x]] = fetch_value(sp_fetch_ids[x], e)
					end
					local v1 = src_values[j]
					n = j0
					if n_ids == 1 then
						return e, v1
					elseif n_ids == 2 then
						return e, v1, v2
					elseif n_ids == 3 then
						return e, v1, v2, v3
					elseif n_ids == 4 then
						return e, v1, v2, v3, v4
					elseif n_ids == 5 then
						return e, v1, v2, v3, v4, v5
					elseif n_ids == 6 then
						return e, v1, v2, v3, v4, v5, v6
					elseif n_ids == 7 then
						return e, v1, v2, v3, v4, v5, v6, v7
					elseif n_ids == 8 then
						return e, v1, v2, v3, v4, v5, v6, v7, v8
					end
					return e, v1, v2, v3, v4, v5, v6, v7, v8, unpack(output, 1, n_ids - 8)
				end

				n = 0

				return nil
			end

			query.next = it

			return it
		end

		local other_pools = table.create(n_other_ks) :: { pool }
		local other_vals = table.create(n_other_ks) :: { { any } }

		for x = 1, n_other_ks do
			local p = plan_pool[other_ks[x]]
			other_pools[x] = p
			other_vals[x] = p.values
		end

		local needs_arch = n_col_ks > 0 or n_frag_with > 0 or frag_without ~= nil
		local cols = table.create(n_col_ks) :: { Column? }
		local prev_arch: archetype? = nil
		local prev_cm: { [i53]: Column } = NULL_ARRAY :: any
		local prev_ents: { i53 }? = nil
		local prev_row = 0

		@native
		local function it(): any
			for j = n, 1, -1 do
				local j0 = j - 1
				local e = buffer.readf64(src_entities, j0 * 8)
				local key = ECS_ENTITY_T_LO(e)
				local ok = true
				for x = 1, n_other_ks do
					local p = other_pools[x]
					local idx = if key > p.map_max then 0 else buffer.readu32(p.map, key * 4)
					if idx == 0 then
						ok = false
						break
					end
					output[other_ks[x]] = other_vals[x][idx]
				end

				if not ok then
					continue
				end
				if sc_map then
					if key > sc_max or buffer.readu32(sc_map, key * 4) == 0 then
						continue
					end
				elseif check_pools then
					for _, p in check_pools :: { pool } do
						if key > p.map_max or buffer.readu32(p.map, key * 4) == 0 then
							ok = false
							break
						end
					end
					if not ok then
						continue
					end
				end

				if swo_map then
					if key <= swo_max and buffer.readu32(swo_map, key * 4) ~= 0 then
						continue
					end
				elseif without_pools then
					for _, p in without_pools :: { pool } do
						if key <= p.map_max and buffer.readu32(p.map, key * 4) ~= 0 then
							ok = false
							break
						end
					end
					if not ok then
						continue
					end
				end

				if needs_arch then
					local row = prev_row - 1
					local pe = prev_ents
					if pe ~= nil and row >= 1 and pe[row] == e then
						prev_row = row
					else
						local r = sparse_array[key]
						row = r.row
						prev_row = row
						local arch = r.archetype
						if arch ~= prev_arch then
							prev_arch = arch
							prev_ents = arch.entities
							local cm = arch.columns_map
							prev_cm = cm
							for x = 1, n_col_ks do
								cols[x] = cm[ids[col_ks[x]]]
							end
						end
					end

					for x = 1, n_frag_with do
						if not prev_cm[frag_with[x]] then
							ok = false
							break
						end
					end

					if not ok then
						continue
					end

					if frag_without then
						for _, id in frag_without :: { i53 } do
							if prev_cm[id] then
								ok = false
								break
							end
						end
						if not ok then
							continue
						end
					end

					for x = 1, n_col_ks do
						local col = cols[x]
						if col == nil then
							ok = false
							break
						end
						output[col_ks[x]] = col[row]
					end

					if not ok then
						continue
					end
				end

				for x = 1, n_wc_ks do
					local k = wc_ks[x]
					output[k] = fetch_value(ids[k], e)

				end

				output[1] = src_values[j]
				n = j0

				if n_ids == 1 then
					return e, output[1]
				elseif n_ids == 2 then
					return e, output[1], output[2]
				elseif n_ids == 3 then
					return e, output[1], output[2], output[3]
				end
				return e, output[1], output[2], output[3], output[4]
			end

			n = 0

			return nil
		end

		query.next = it

		return it
	end

	local archetypes = query.compatible_archetypes
	local last_archetype = 1
	local archetype = archetypes[1]
	local entities: { i53 } = if archetype then archetype.entities else NULL_ARRAY :: any
	local i = #entities
	local columns_map: { [i53]: Column }? = if archetype then archetype.columns_map else nil

	if n_ids == 2 and n_col_ks == 1 and n_df_ks == 1 and single_df_k == 2 and not has_wcs and check_pools == nil and without_pools == nil then
		local col_id = ids[1]
		local col: Column = if columns_map then (columns_map :: { [i53]: Column })[col_id] else NULL_ARRAY
		@native
		local function it(): any
			while archetype do
				for row = i, 1, -1 do
					local e = entities[row]
					local key = ECS_ENTITY_T_LO(e)
					local idx = if key > sdf_max then 0 else buffer.readu32(sdf_map, key * 4)
					if idx == 0 then
						continue
					end
					i = row - 1
					return e, col[row], sdf_values[idx]
				end
				last_archetype += 1
				archetype = archetypes[last_archetype]
				if not archetype then
					return nil
				end
				entities = archetype.entities
				i = #entities
				col = archetype.columns_map[col_id]
			end
			return nil
		end

		query.next = it

		return it
	end

	if (n_ids == 3 or n_ids == 4) and n_df_ks >= 1 and not has_wcs and check_pools == nil and without_pools == nil then
		local id1 = ids[1]
		local pool2 = plan_pool[2]
		local pool3 = plan_pool[3]
		local id2 = ids[2]
		local id3 = ids[3]

		local map2: buffer, max2: number, values2: { any }
		if pool2 then
			map2 = pool2.map
			max2 = pool2.map_max
			values2 = pool2.values
		end

		local map3: buffer, max3: number, values3: { any }
		if pool3 then
			map3 = pool3.map
			max3 = pool3.map_max
			values3 = pool3.values
		end

		local cm0: { [i53]: Column }? = columns_map
		local col1: Column = if cm0 then cm0[id1] else NULL_ARRAY
		local col2: Column = if cm0 and pool2 == nil then cm0[id2] else NULL_ARRAY
		local col3: Column = if cm0 and pool3 == nil then cm0[id3] else NULL_ARRAY

		if n_ids == 3 then
			@native
			local function it(): any
				while archetype do
					for row = i, 1, -1 do
						local e = entities[row]
						local key = ECS_ENTITY_T_LO(e)
						local v2, v3
						if map2 then
							local idx = if key > max2 then 0 else buffer.readu32(map2, key * 4)
							if idx == 0 then
								continue
							end
							v2 = values2[idx]
						else
							v2 = col2[row]
						end
						if map3 then
							local idx = if key > max3 then 0 else buffer.readu32(map3, key * 4)
							if idx == 0 then
								continue
							end
							v3 = values3[idx]
						else
							v3 = col3[row]
						end

						i = row - 1

						return e, col1[row], v2, v3
					end

					last_archetype += 1
					archetype = archetypes[last_archetype]

					if not archetype then
						return nil
					end

					entities = archetype.entities
					i = #entities
					local cm = archetype.columns_map
					col1 = cm[id1]
					if pool2 == nil then
						col2 = cm[id2]
					end
					if pool3 == nil then
						col3 = cm[id3]
					end
				end

				return nil
			end

			query.next = it

			return it
		end

		local pool4 = plan_pool[4]
		local id4 = ids[4]
		local map4: buffer, max4: number, values4: { any }
		if pool4 then
			map4 = pool4.map
			max4 = pool4.map_max
			values4 = pool4.values
		end
		local col4: Column = if cm0 and pool4 == nil then cm0[id4] else NULL_ARRAY

		@native
		local function it(): any
			while archetype do
				for row = i, 1, -1 do
					local e = entities[row]
					local key = ECS_ENTITY_T_LO(e)
					local v2, v3, v4
					if map2 then
						local idx = if key > max2 then 0 else buffer.readu32(map2, key * 4)
						if idx == 0 then
							continue
						end
						v2 = values2[idx]
					else
						v2 = col2[row]
					end
					if map3 then
						local idx = if key > max3 then 0 else buffer.readu32(map3, key * 4)
						if idx == 0 then
							continue
						end
						v3 = values3[idx]
					else
						v3 = col3[row]
					end
					if map4 then
						local idx = if key > max4 then 0 else buffer.readu32(map4, key * 4)
						if idx == 0 then
							continue
						end
						v4 = values4[idx]
					else
						v4 = col4[row]
					end

					i = row - 1

					return e, col1[row], v2, v3, v4
				end

				last_archetype += 1
				archetype = archetypes[last_archetype]
				if not archetype then
					return nil
				end

				entities = archetype.entities
				i = #entities
				local cm = archetype.columns_map
				col1 = cm[id1]
				if pool2 == nil then
					col2 = cm[id2]
				end
				if pool3 == nil then
					col3 = cm[id3]
				end
				if pool4 == nil then
					col4 = cm[id4]
				end
			end

			return nil
		end

		query.next = it

		return it
	end

	if n_df_ks == 0 and n_wc_ks == 0 and check_pools == nil and swo_map ~= nil and without_pools and #without_pools == 1 then
		local cols = table.create(n_ids) :: { Column }
		if columns_map then
			local cm = columns_map :: { [i53]: Column }
			for k = 1, n_ids do
				cols[k] = cm[ids[k]]
			end
		end

		@native
		local function it(): any
			while archetype do
				for row = i, 1, -1 do
					local e = entities[row]
					local key = ECS_ENTITY_T_LO(e)
					if key <= swo_max and buffer.readu32(swo_map, key * 4) ~= 0 then
						continue
					end
					i = row - 1
					for k = 1, n_ids do
						output[k] = cols[k][row]
					end
					if n_ids == 1 then
						return e, output[1]
					elseif n_ids == 2 then
						return e, output[1], output[2]
					elseif n_ids == 3 then
						return e, output[1], output[2], output[3]
					elseif n_ids == 4 then
						return e, output[1], output[2], output[3], output[4]
					end

					return e, unpack(output, 1, n_ids)
				end

				last_archetype += 1
				archetype = archetypes[last_archetype]
				if not archetype then
					return nil
				end
				entities = archetype.entities
				i = #entities
				local cm = archetype.columns_map
				for k = 1, n_ids do
					cols[k] = cm[ids[k]]
				end
			end
			return nil
		end

		query.next = it

		return it
	end

	if n_ids >= 5 then
		local wc_pos: { [number]: boolean }? = nil
		if n_wc_ks > 0 then
			local wp = {}
			for x = 1, n_wc_ks do
				wp[wc_ks[x]] = true
			end
			wc_pos = wp
		end

		local function slot(k: number): (number, buffer, number, { any }, i53)
			if k > n_ids then
				return 0, nil :: any, nil :: any, nil :: any, nil :: any
			end
			local p = plan_pool[k]
			if p then
				return 1, p.map, p.map_max, p.values, nil :: any
			elseif wc_pos and wc_pos[k] then
				return 3, nil :: any, nil :: any, nil :: any, ids[k]
			end
			return 2, nil :: any, nil :: any, nil :: any, ids[k]
		end

		local kind1, map1, max1, values1, id1 = slot(1)
		local kind2, map2, max2, values2, id2 = slot(2)
		local kind3, map3, max3, values3, id3 = slot(3)
		local kind4, map4, max4, values4, id4 = slot(4)
		local kind5, map5, max5, values5, id5 = slot(5)
		local kind6, map6, max6, values6, id6 = slot(6)
		local kind7, map7, max7, values7, id7 = slot(7)
		local kind8, map8, max8, values8, id8 = slot(8)

		local sp_probe_out: { number } = NULL_ARRAY :: any
		local sp_pools: { pool } = NULL_ARRAY :: any
		local sp_vals: { { any } } = NULL_ARRAY :: any
		local sp_col_out: { number } = NULL_ARRAY :: any
		local sp_col_ids: { i53 } = NULL_ARRAY :: any
		local sp_cols: { [number]: Column } = NULL_ARRAY :: any
		local sp_fetch_out: { number } = NULL_ARRAY :: any
		local sp_fetch_ids: { i53 } = NULL_ARRAY :: any
		local n_sp_probe = 0
		local n_sp_col = 0
		local n_sp_fetch = 0

		if n_ids > 8 then
			sp_probe_out = {}
			sp_pools = {}
			sp_vals = {}
			sp_col_out = {}
			sp_col_ids = {}
			sp_cols = {}
			sp_fetch_out = {}
			sp_fetch_ids = {}
			for k = 9, n_ids do
				local p = plan_pool[k]
				if p then
					n_sp_probe += 1
					sp_probe_out[n_sp_probe] = k - 8
					sp_pools[n_sp_probe] = p
					sp_vals[n_sp_probe] = p.values
				elseif wc_pos and wc_pos[k] then
					n_sp_fetch += 1
					sp_fetch_out[n_sp_fetch] = k - 8
					sp_fetch_ids[n_sp_fetch] = ids[k]
				else
					n_sp_col += 1
					sp_col_out[n_sp_col] = k - 8
					sp_col_ids[n_sp_col] = ids[k]
				end
			end
		end

		local col1: Column, col2: Column, col3: Column, col4: Column
		local col5: Column, col6: Column, col7: Column, col8: Column

		if columns_map then
			local cm = columns_map
			if kind1 == 2 then
				col1 = cm[id1]
			end
			if kind2 == 2 then
				col2 = cm[id2]
			end
			if kind3 == 2 then
				col3 = cm[id3]
			end
			if kind4 == 2 then
				col4 = cm[id4]
			end
			if kind5 == 2 then
				col5 = cm[id5]
			end
			if kind6 == 2 then
				col6 = cm[id6]
			end
			if kind7 == 2 then
				col7 = cm[id7]
			end
			if kind8 == 2 then
				col8 = cm[id8]
			end
			for x = 1, n_sp_col do
				sp_cols[x] = cm[sp_col_ids[x]]
			end
		end

		@native
		local function it(): any
			while archetype do
				for row = i, 1, -1 do
					local e = entities[row]
					local key = ECS_ENTITY_T_LO(e)
					local v1, v2, v3, v4, v5, v6, v7, v8
					if kind1 == 1 then
						local idx = if key > max1 then 0 else buffer.readu32(map1, key * 4)
						if idx == 0 then
							continue
						end
						v1 = values1[idx]
					end
					if kind2 == 1 then
						local idx = if key > max2 then 0 else buffer.readu32(map2, key * 4)
						if idx == 0 then
							continue
						end
						v2 = values2[idx]
					end
					if kind3 == 1 then
						local idx = if key > max3 then 0 else buffer.readu32(map3, key * 4)
						if idx == 0 then
							continue
						end
						v3 = values3[idx]
					end
					if kind4 == 1 then
						local idx = if key > max4 then 0 else buffer.readu32(map4, key * 4)
						if idx == 0 then
							continue
						end
						v4 = values4[idx]
					end
					if kind5 == 1 then
						local idx = if key > max5 then 0 else buffer.readu32(map5, key * 4)
						if idx == 0 then
							continue
						end
						v5 = values5[idx]
					end
					if kind6 == 1 then
						local idx = if key > max6 then 0 else buffer.readu32(map6, key * 4)
						if idx == 0 then
							continue
						end
						v6 = values6[idx]
					end
					if kind7 == 1 then
						local idx = if key > max7 then 0 else buffer.readu32(map7, key * 4)
						if idx == 0 then
							continue
						end
						v7 = values7[idx]
					end
					if kind8 == 1 then
						local idx = if key > max8 then 0 else buffer.readu32(map8, key * 4)
						if idx == 0 then
							continue
						end
						v8 = values8[idx]
					end
					local ok = true
					for x = 1, n_sp_probe do
						local p = sp_pools[x]
						local idx = if key > p.map_max then 0 else buffer.readu32(p.map, key * 4)
						if idx == 0 then
							ok = false
							break
						end
						output[sp_probe_out[x]] = sp_vals[x][idx]
					end
					if not ok then
						continue
					end
					if sc_map then
						if key > sc_max or buffer.readu32(sc_map, key * 4) == 0 then
							continue
						end
					elseif check_pools then
						for _, p in check_pools :: { pool } do
							if key > p.map_max or buffer.readu32(p.map, key * 4) == 0 then
								ok = false
								break
							end
						end
						if not ok then
							continue
						end
					end
					if swo_map then
						if key <= swo_max and buffer.readu32(swo_map, key * 4) ~= 0 then
							continue
						end
					elseif without_pools then
						for _, p in without_pools :: { pool } do
							if key <= p.map_max and buffer.readu32(p.map, key * 4) ~= 0 then
								ok = false
								break
							end
						end
						if not ok then
							continue
						end
					end
					if kind1 == 2 then
						v1 = col1[row]
					elseif kind1 == 3 then
						v1 = fetch_value(id1, e)
					end
					if kind2 == 2 then
						v2 = col2[row]
					elseif kind2 == 3 then
						v2 = fetch_value(id2, e)
					end
					if kind3 == 2 then
						v3 = col3[row]
					elseif kind3 == 3 then
						v3 = fetch_value(id3, e)
					end
					if kind4 == 2 then
						v4 = col4[row]
					elseif kind4 == 3 then
						v4 = fetch_value(id4, e)
					end
					if kind5 == 2 then
						v5 = col5[row]
					elseif kind5 == 3 then
						v5 = fetch_value(id5, e)
					end
					if kind6 == 2 then
						v6 = col6[row]
					elseif kind6 == 3 then
						v6 = fetch_value(id6, e)
					end
					if kind7 == 2 then
						v7 = col7[row]
					elseif kind7 == 3 then
						v7 = fetch_value(id7, e)
					end
					if kind8 == 2 then
						v8 = col8[row]
					elseif kind8 == 3 then
						v8 = fetch_value(id8, e)
					end
					for x = 1, n_sp_col do
						output[sp_col_out[x]] = sp_cols[x][row]
					end
					for x = 1, n_sp_fetch do
						output[sp_fetch_out[x]] = fetch_value(sp_fetch_ids[x], e)
					end
					i = row - 1
					if n_ids == 0 then
						return e
					elseif n_ids == 1 then
						return e, v1
					elseif n_ids == 2 then
						return e, v1, v2
					elseif n_ids == 3 then
						return e, v1, v2, v3
					elseif n_ids == 4 then
						return e, v1, v2, v3, v4
					elseif n_ids == 5 then
						return e, v1, v2, v3, v4, v5
					elseif n_ids == 6 then
						return e, v1, v2, v3, v4, v5, v6
					elseif n_ids == 7 then
						return e, v1, v2, v3, v4, v5, v6, v7
					elseif n_ids == 8 then
						return e, v1, v2, v3, v4, v5, v6, v7, v8
					end
					return e, v1, v2, v3, v4, v5, v6, v7, v8, unpack(output, 1, n_ids - 8)
				end
				last_archetype += 1
				archetype = archetypes[last_archetype]
				if not archetype then
					return nil
				end
				entities = archetype.entities
				i = #entities

				local cm = archetype.columns_map
    			if kind1 == 2 then
    				col1 = cm[id1]
    			end
    			if kind2 == 2 then
    				col2 = cm[id2]
    			end
    			if kind3 == 2 then
    				col3 = cm[id3]
    			end
    			if kind4 == 2 then
    				col4 = cm[id4]
    			end
    			if kind5 == 2 then
    				col5 = cm[id5]
    			end
    			if kind6 == 2 then
    				col6 = cm[id6]
    			end
    			if kind7 == 2 then
    				col7 = cm[id7]
    			end
    			if kind8 == 2 then
    				col8 = cm[id8]
    			end
    			for x = 1, n_sp_col do
    				sp_cols[x] = cm[sp_col_ids[x]]
    			end

			end

			return nil
		end

		query.next = it

		return it
	end

	local df_pools = table.create(n_df_ks) :: { pool }
	local df_vals = table.create(n_df_ks) :: { { any } }
	for x = 1, n_df_ks do
		local p = plan_pool[df_ks[x]]
		df_pools[x] = p
		df_vals[x] = p.values
	end

	local cols = table.create(n_col_ks) :: { Column }
	if columns_map then
		local cm = columns_map :: { [i53]: Column }
		for x = 1, n_col_ks do
			cols[x] = cm[ids[col_ks[x]]]
		end
	end

	@native
	local function it(): any
		while archetype do
			for row = i, 1, -1 do
				local e = entities[row]
				local key = ECS_ENTITY_T_LO(e)
				local ok = true
				for x = 1, n_df_ks do
					local p = df_pools[x]
					local idx = if key > p.map_max then 0 else buffer.readu32(p.map, key * 4)
					if idx == 0 then
						ok = false
						break
					end
					output[df_ks[x]] = df_vals[x][idx]
				end
				if not ok then
					continue
				end
				if sc_map then
					if key > sc_max or buffer.readu32(sc_map, key * 4) == 0 then
						continue
					end
				elseif check_pools then
					for _, p in check_pools :: { pool } do
						if key > p.map_max or buffer.readu32(p.map, key * 4) == 0 then
							ok = false
							break
						end
					end
					if not ok then
						continue
					end
				end
				if swo_map then
					if key <= swo_max and buffer.readu32(swo_map, key * 4) ~= 0 then
						continue
					end
				elseif without_pools then
					for _, p in without_pools :: { pool } do
						if key <= p.map_max and buffer.readu32(p.map, key * 4) ~= 0 then
							ok = false
							break
						end
					end
					if not ok then
						continue
					end
				end
				for x = 1, n_col_ks do
					output[col_ks[x]] = cols[x][row]
				end
				for x = 1, n_wc_ks do
					local k = wc_ks[x]
					output[k] = fetch_value(ids[k], e)
				end

				i = row - 1

				if n_ids == 0 then
					return e
				elseif n_ids == 1 then
					return e, output[1]
				elseif n_ids == 2 then
					return e, output[1], output[2]
				elseif n_ids == 3 then
					return e, output[1], output[2], output[3]
				end

				return e, output[1], output[2], output[3], output[4]
			end

			last_archetype += 1
			archetype = archetypes[last_archetype]

			if not archetype then
				return nil
			end

			entities = archetype.entities
			i = #entities
			local cm = archetype.columns_map
			for x = 1, n_col_ks do
				cols[x] = cm[ids[col_ks[x]]]
			end
		end

		return nil
	end

	query.next = it

	return it
end

@native
local function query_iter_init(query: QueryInner): () -> (number, ...any)
	local world_query_iter_next

	local resolved, is_df = query_resolve(query::any)
	local compatible_archetypes_u = (resolved :: any) :: { Archetype }
	-- query_resolve hands df back so that a plain query does not read the absent query.df,
	-- which would walk the Query metatable
	if is_df then
		return query_iter_df_init(query :: any) :: any
	end
	local last_archetype_u = 1
	local archetype_u = compatible_archetypes_u[1]
	if not archetype_u then
		return NOOP :: () -> (number, ...any)
	end
	local entities_u = archetype_u.entities
	local i_u = #entities_u
	local columns_map_u = archetype_u.columns_map

	local ids_u = query.ids

	-- Only the first nine ids select the iterator. Read the rest through tail_u.
	local id0, id1, id2, id3, id4, id5, id6, id7, id8 =
		ids_u[1], ids_u[2], ids_u[3], ids_u[4], ids_u[5], ids_u[6], ids_u[7], ids_u[8], ids_u[9]
	local col0_u: Column, col1_u: Column, col2_u: Column, col3_u: Column
	local col4_u: Column, col5_u: Column, col6_u: Column, col7_u: Column

	if not id0 then
		@native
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
		@native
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
		@native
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
		@native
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
		@native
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
		@native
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
		@native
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
		@native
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
		@native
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
		-- columns of ids 9..n in the current archetype, resolved once per archetype
		local tail_len = #ids_u - 8
		local output = table.create(tail_len) :: Column
		local tail_u = table.create(tail_len) :: { Column }
		for i = 1, tail_len do
			tail_u[i] = columns_map_u[ids_u[i + 8]]
		end
		@native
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

			return e, col0[row], col1[row], col2[row], col3[row], col4[row], col5[row], col6[row], col7[row], unpack(output, 1, tail_len)
		end
	end

	query.next = world_query_iter_next
	return world_query_iter_next
end

@native
local function query_iter(query): () -> (number, ...any)
	local query_next = query.next
	if not query_next then
		query_next = query_iter_init(query)
	end
	return query_next
end

local function query_sort(query: query, cmp: (archetype, archetype) -> boolean)
	local compatible_archetypes = query_archetypes(query)
	table.sort(compatible_archetypes, cmp)
	-- cached queries must keep this order when an archetype is destroyed
	local q = query :: any
	q.sorted = true
	return query
end

local function query_cached_df(query: query)
	local world = query.world
	local component_index = world.component_index

	local id0
	for _, id in query.filter_with do
		local map = component_index[id]
		if not (map and map.sparse) then
			id0 = id
			break
		end
	end
	if not id0 then
		error("cannot cache a query with only DontFragment terms")
	end

	local archetypes = query.compatible_archetypes
	local archetypes_map = {}
	query.archetypes_map = archetypes_map
	for j, arche in archetypes do
		archetypes_map[arche.id] = j
	end

	local observable = (world :: any).observable
	local on_create_action = observable[EcsOnArchetypeCreate]
	if not on_create_action then
		on_create_action = {}
		observable[EcsOnArchetypeCreate] = on_create_action
	end
	local query_cache_on_create = on_create_action[id0]
	if not query_cache_on_create then
		query_cache_on_create = {}
		on_create_action[id0] = query_cache_on_create
	end

	local on_delete_action = observable[EcsOnArchetypeDelete]
	if not on_delete_action then
		on_delete_action = {}
		observable[EcsOnArchetypeDelete] = on_delete_action
	end
	local query_cache_on_delete = on_delete_action[id0]
	if not query_cache_on_delete then
		query_cache_on_delete = {}
		on_delete_action[id0] = query_cache_on_delete
	end

	local function on_create_callback(archetype: archetype)
		local n = #archetypes + 1
		archetypes[n] = archetype
		archetypes_map[archetype.id] = n
	end

	local function on_delete_callback(archetype: archetype)
		local n = #archetypes
		local lastarchetype = archetypes[n]
		local archetypeid = archetype.id
		local i = archetypes_map[archetypeid]

		archetypes[i] = lastarchetype
		archetypes[n] = nil

		archetypes_map[archetypeid] = nil
		archetypes_map[lastarchetype.id] = i
	end

	local observer_for_create = { query = query, callback = on_create_callback }
	local observer_for_delete = { query = query, callback = on_delete_callback }

	table.insert(query_cache_on_create, observer_for_create)
	table.insert(query_cache_on_delete, observer_for_delete)

	@native
	local function cached_query_iter()
		return query_iter_df_init(query)
	end

	local eindex = world.entity_index

	@native
	local function cached_query_has(_, entity: i53): boolean
		local r = entity_index_try_get_fast(eindex, entity)
		if not r then
			return false
		end
		local entityarchetype = r.archetype
		if not entityarchetype or archetypes_map[entityarchetype.id] == nil then
			return false
		end
		local df_with = query.df_with
		if df_with then
			for _, id in df_with do
				local idr = component_index[id]
				local sparse = idr and idr.sparse
				if not (sparse and pool_find(sparse, entity) ~= 0) then
					return false
				end
			end
		end
		local df_without = query.df_without
		if df_without then
			for _, id in df_without do
				local idr = component_index[id]
				local sparse = idr and idr.sparse
				if sparse and pool_find(sparse, entity) ~= 0 then
					return false
				end
			end
		end
		return true
	end

	local function cached_query_fini()
		local create_pos = table.find(query_cache_on_create, observer_for_create)
		if create_pos then
			table.remove(query_cache_on_create, create_pos)
		end

		local delete_pos = table.find(query_cache_on_delete, observer_for_delete)
		if delete_pos then
			table.remove(query_cache_on_delete, delete_pos)
		end
	end

	local cached_query = query :: any
	cached_query.archetypes = query_archetypes
	cached_query.__iter = cached_query_iter
	cached_query.iter = cached_query_iter
	cached_query.has = cached_query_has
	cached_query.fini = cached_query_fini
	cached_query.sort = query_sort
	setmetatable(cached_query, cached_query)
	return cached_query
end

local function query_cached(query: query)
	local ids_u = query.ids

	-- Only the first nine ids select the iterator. Read the rest through tail_u.
	local id0, id1, id2, id3, id4, id5, id6, id7, id8 =
		ids_u[1], ids_u[2], ids_u[3], ids_u[4], ids_u[5], ids_u[6], ids_u[7], ids_u[8], ids_u[9]
	-- A query without any term matches nothing and needs no observer.
	local first = id0 or query.filter_with[1]
	local col0_u: Column, col1_u: Column, col2_u: Column, col3_u: Column
	local col4_u: Column, col5_u: Column, col6_u: Column, col7_u: Column
	local tail_len = #ids_u - 8
	local tail_u: { Column } = if tail_len > 0 then table.create(tail_len) :: { Column } else NULL_ARRAY

	local world_query_iter_next

	local world = query.world
	local component_index = world.component_index
	local entity_index = world.entity_index

	local function df_terms_ensure(terms: { i53 })
		for _, id in terms do
			if not component_index[id] then
				local comp = id
				if ECS_IS_PAIR(id) then
					comp = entity_index_get_alive(entity_index, ECS_PAIR_FIRST(id)) or 0
				end

				if WORLD_HAS(world, comp, EcsDontFragment) then
					id_record_ensure(world, id)
				end
			end
		end
	end

	df_terms_ensure(query.filter_with)
	local filter_without = query.filter_without
	if filter_without then
		df_terms_ensure(filter_without)
	end

	local archetypes = query_archetypes(query, true) :: { Archetype }
	if query.df then
		return query_cached_df(query)
	end
	-- declared here so that reading them on archetype create/destroy finds the key
	local fields = query :: any
	fields.df = false
	fields.sorted = fields.sorted or false
	local archetypes_map = {}
	query.archetypes_map = archetypes_map

	for j, arche in archetypes do
		archetypes_map[arche.id] = j
	end

	local compatible_archetypes_u = archetypes :: { archetype }
	local last_archetype_u = 1
	local archetype_u = compatible_archetypes_u[1]
	local entities_u: { i53 }
	local i_u: number
	local columns_map_u: { [i53]: Column }
	if not archetype_u then
		entities_u = {}
		i_u = 0
		columns_map_u = {}
	else
		entities_u = archetype_u.entities
		i_u = #entities_u
		columns_map_u = archetype_u.columns_map
	end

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

		if (query :: any).sorted then
			-- keep the query:sort() order, which also leaves archetypes_map positions stale
			local at = table.find(archetypes, archetype) :: number
			table.remove(archetypes, at)
			if at <= last_archetype_u then
				last_archetype_u -= 1
			end
			return
		end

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

	-- One observer per event is enough since archetype events fire for every component of the archetype.
	local query_cache_on_create: { Observer }? = nil
	local query_cache_on_delete: { Observer }? = nil
	if first ~= nil then
		local observable = world.observable
		local on_create_action = observable[EcsOnArchetypeCreate]
		if not on_create_action then
			on_create_action = {} :: Map<i53, { Observer }>
			observable[EcsOnArchetypeCreate] = on_create_action
		end
		local on_create = on_create_action[first]
		if not on_create then
			on_create = {}
			on_create_action[first] = on_create
		end

		local on_delete_action = observable[EcsOnArchetypeDelete::any]
		if not on_delete_action then
			on_delete_action = {} :: Map<i53, { Observer }>
			observable[EcsOnArchetypeDelete] = on_delete_action
		end
		local on_delete = on_delete_action[first]
		if not on_delete then
			on_delete = {}
			on_delete_action[first] = on_delete
		end

		table.insert(on_create, observer_for_create)
		table.insert(on_delete, observer_for_delete)
		query_cache_on_create = on_create
		query_cache_on_delete = on_delete
	end

	@native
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
		@native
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
		@native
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
		@native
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
		@native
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
		@native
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
		@native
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
		@native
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
		@native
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
		@native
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
		local output = table.create(tail_len) :: Column
		@native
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

			return e, col0[row], col1[row], col2[row], col3[row], col4[row], col5[row], col6[row], col7[row], unpack(output, 1, tail_len)
		end
	end

	local eindex = world.entity_index :: entityindex

	@native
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
	end

	local cached_query = query :: any
	cached_query.archetypes = query_archetypes
	cached_query.__iter = cached_query_iter
	cached_query.iter = cached_query_iter
	cached_query.has = cached_query_has
	cached_query.fini = cached_query_fini
	cached_query.sort = query_sort
	setmetatable(cached_query, cached_query)
	return cached_query
end

@native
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
	local df_enabled = world.df_enabled
	for _, component in query.filter_with :: {number} do
		if not columns_map[component] then
			if not df_enabled then
				return false
			end
			if not dont_fragment_has(world, columns_map, entity, component) then
				return false
			end
		end
	end

	local filter_without = query.filter_without
	if filter_without then
		for _, component in filter_without :: {number} do
			if columns_map[component] then
				return false
			end
			if df_enabled and dont_fragment_has(world, columns_map, entity, component) then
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
Query.sort = query_sort
Query.cached = query_cached
Query.has = query_has

@native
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

	local sparse = idr.sparse
	if sparse then
		local entities = sparse.entities
		local n = sparse.size

		return @native function(): i53
			local i = n - 1
			n = i
			if i < 0 then
				return nil :: any
			end

			return buffer.readf64(entities, i * 8) :: any
		end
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

	return @native function()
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

local function DEBUG_BULK_ID_IS_DONT_FRAGMENT(world: world, ids: { i53 })
	for _, id in ids do
		if id_record_ensure(world, id).sparse then
			local why = string.format([[
				You tried to pass a DontFragment id to jecs.bulk_insert. This is
				strictly forbidden because bulk_insert is for moving an entity to an
				archetype in one move. Use world:add or world:set for (%s)
			]], tostring(WORLD_GET(world, id, EcsName) or id))

			error(why, 3)
		end
	end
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
		-- owned only: an id inherited through IsA is not on the entity itself
		local from_columns_map = from.owned_columns_map
		local flags = table.create(n) :: { boolean? }
		local merged_types = table.clone(from.types)
		for i = 1, n do
			local id = ids[i]
			local at = find_insert(merged_types :: { number }, id :: number)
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
					for j, other in merged_types do
						if ECS_IS_PAIR(other) and ECS_PAIR_FIRST(other) == first then
							table.remove(merged_types, j)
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
			table.insert(merged_types, at, id)
			flags[i] = false
		end
		-- an id the entity had, displaced and then re-added by the same call, was
		-- never removed
		for i = 1, n do
			if flags[i] == false and from_columns_map[ids[i]] then
				flags[i] = true
			end
		end
		if replaced then
			for j = #replaced, 1, -1 do
				if table.find(merged_types, replaced[j]) then
					table.remove(replaced, j)
				end
			end
		end
		exists = flags
		dst_types = merged_types
	end

	local plan: bulk_plan = {
		n = n,
		ids = table.clone(ids),
		to = archetype_ensure(world, dst_types :: { i53 }),
		exists = exists,
		ids_out = replaced,
	}
	local source = from :: any
	source.bulk_insert_plan = plan
	return plan
end

@native
local function ecs_bulk_insert(world: world, entity: i53, ids: { i53 }, values: { any })
	if world.debug then
		DEBUG_BULK_ID_IS_DONT_FRAGMENT(world, ids)
	end
	local entity_index = world.entity_index
	local r = entity_index_try_get(entity_index, entity)
	if not r then
		return
	end
	local from = r.archetype
	local component_index = world.component_index
	local from_columns_map = from.owned_columns_map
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
		if from == world.ROOT_ARCHETYPE and r.row == 0 then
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
	local columns_map = from.owned_columns_map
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
	local source = from :: any
	source.bulk_remove_plan = plan
	return plan
end

@native
local function ecs_bulk_remove(world: world, entity: i53, ids: { i53 })
	local entity_index = world.entity_index
	local r = entity_index_try_get(entity_index, entity)
	if not r then
		return
	end
	local from = r.archetype
	local component_index = world.component_index
	local n = #ids
	local plan = bulk_plan_lookup(world, (from :: any).bulk_remove_plan, ids, n)
		or bulk_remove_plan(world, from, ids, n)
	local to = plan.to

	if r.df then
		-- DontFragment ids live in pools, not in the archetype, so the plan cannot cover them
		local columns_map = from.owned_columns_map
		for _, id in ids do
			if columns_map[id] == nil then
				local idr = component_index[id]
				if idr and idr.sparse then
					dont_fragment_remove(world, entity, id, idr)
				end
			end
		end
	end

	if to == from then
		return
	end

	for _, id in plan.ids_out :: { i53 } do
		local on_remove = component_index[id].on_remove
		if on_remove then
			on_remove(entity, id)
			if from ~= r.archetype then
				error(ON_REMOVE_STRUCTURAL_WARN)
			end
		end
	end

	if to == world.ROOT_ARCHETYPE then
		-- Entities in the root archetype have no row.
		archetype_delete(world, r.archetype, r.row)
		r.archetype = to
		r.row = 0
	else
		entity_move(entity_index, entity, r, to)
	end
end

local function world_new(DEBUG: boolean?)
	local eindex_dense_array = {} :: { i53 }
	local eindex_sparse_array = {} :: { record }

	local entity_index: entityindex = {
		dense_array = eindex_dense_array,
		dense_count = 0,
		sparse_array = eindex_sparse_array,
		alive_count = 0,
		max_id = 0,
	}

	local component_index = table.create(EcsRest) :: Map<i53, componentrecord>

	local archetype_index = {} :: { [string]: archetype }
	local archetypes = {} :: Map<i53, archetype>
	local archetype_edges = {} :: { [number]: { [i53]: archetype } }
	local exclusive_back_edges = {} :: { [number]: { [number]: i53 } }

	local observable = {}

	type Signal = { [i53]: { Listener<any> } }

	local signals = {
		added = {} :: Signal,
		changed = {} :: Signal,
		removed = {} :: Signal
	}

	local max_component_id = ecs_max_component_id

	-- world.df_enabled as an upvalue, so that get/has on a world without DontFragment ids
	-- pay no table read for the feature
	local df_enabled = false

	local world = {
		archetype_edges = archetype_edges,
		exclusive_back_edges = exclusive_back_edges,

		component_index = component_index,
		entity_index = entity_index,
		ROOT_ARCHETYPE = nil :: any,

		df_enabled = false,
		on_df_enabled = function()
			df_enabled = true
		end,
		df_records = {} :: Map<i53, componentrecord>,

		archetypes = archetypes,
		archetype_index = archetype_index,
		max_archetype_id = 0,
		max_component_id = ecs_max_component_id,

		observable = observable,
		signals = signals,

		-- false, not nil: an absent key is a slow read in jecs.bulk_insert
		debug = DEBUG or false,
		magic = JECS_MAGIC_NUMBER,
	} :: world

	local ROOT_ARCHETYPE = archetype_create(world, {}, "")
	world.ROOT_ARCHETYPE = ROOT_ARCHETYPE
	-- The root archetype is never a move source: give it the fields an archetype that
	-- has moved entities gains, in the same order, so that world:add/set see one layout.
	local root_fields = ROOT_ARCHETYPE :: any
	root_fields.move_plans = setmetatable({}, { __mode = "k" })
	root_fields.move_dst = false
	root_fields.move_plan = false

	local function entity_index_try_get_any(entity: i53): record?
		local r = eindex_sparse_array[ECS_ENTITY_T_LO(entity)]
		return r
	end

	@native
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

	local function inner_entity_move(entity: i53, record: record, to: archetype)
		local sourceRow = record.row
		local from = record.archetype

		if to == ROOT_ARCHETYPE then
			-- Entities in the root archetype have no row.
			archetype_delete(world, from, sourceRow)
			record.archetype = ROOT_ARCHETYPE
			record.row = 0
			return
		end

		local dst_row = archetype_append(entity, to)
		inner_archetype_move(entity, to, dst_row, from, sourceRow)
		record.archetype = to
		record.row = dst_row
	end

	local function entity_index_try_get_unsafe(entity: i53): record?
		local eindex_sparse_array = eindex_sparse_array
		local eindex_dense_array = eindex_dense_array
		local r = eindex_sparse_array[ECS_ENTITY_T_LO(entity)]
		if r then
			local r_dense = r.dense
			if eindex_dense_array[r_dense] ~= entity then
				return nil
			end
		end
		return r
	end

	local function exclusive_traverse_add(archetype: archetype, cr: number, id: i53)
		local edge = archetype_edges[archetype.id]
		local to = edge[id]
		if not to then
			local dst = table.clone(archetype.types)
			dst[cr] = id
			to = archetype_ensure(world, dst)
			edge[id] = to
			-- NOTE(marcus): There is no reverse edge here. If there were, removing id from `to` would take you back to `from`, and `from` still has the old pair.
			-- The cost is that archetype_destroy only walks the edge table of `to`, so it can't see this edge. We record it in exclusive_back_edges so
			-- that a recycled target doesn't follow the edge into a destroyed archetype.
			local back = exclusive_back_edges[to.id]
			if not back then
				back = {}
				exclusive_back_edges[to.id] = back
			end
			back[archetype.id] = id
		end
		return to
	end

	-- First time `src` gains the non-pair `id`: links the graph edge. Returns no archetype
	-- for a DontFragment id, which never moves the entity. Kept out of world:add/set so that
	-- this cold path does not weigh on their hot one.
	local function traverse_add_component(src: archetype, id: i53): (archetype, componentrecord)
		local idr = component_index[id] or id_record_ensure(world, id)
		if bit32.btest(idr.flags, ECS_ID_DONT_FRAGMENT) then
			return nil :: any, idr
		end
		local to = find_archetype_with(world, id, src)
		archetype_edges[src.id][id] = to
		archetype_edges[to.id][id] = src
		return to, idr
	end

	@native
	local function world_set(world: world, entity: i53, id: i53, data): ()
		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return
		end

		local src = record.archetype
		local column = src.owned_columns_map[id]
		if column then
			local idr = component_index[id]
			column[record.row] = data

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
					local idr_df = id_record_ensure(world, id)
					if bit32.btest(idr_df.flags, ECS_ID_DONT_FRAGMENT) then
						dont_fragment_insert(world, record, entity, id, idr_df, data, true)
						return
					end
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
				if df_enabled then
					-- a DontFragment id never has an edge, so settle it before looking one up
					idr = component_index[id]
					if idr and idr.sparse then
						dont_fragment_insert(world, record, entity, id, idr, data, true)
						return
					end
				end

				local edges = archetype_edges
				local edge = edges[src.id]

				-- Edge first: only fragmenting ids ever get an edge, so a hit needs no
				-- DontFragment check.
				to = edge[id]
				if not to then
					to, idr = traverse_add_component(src, id)
					if not to then
						dont_fragment_insert(world, record, entity, id, idr, data, true)
						return
					end
				else
					idr = component_index[id]
				end
			end

			local ROOT_ARCHETYPE = ROOT_ARCHETYPE
			local src_is_root_archetype = src == ROOT_ARCHETYPE
			if not src_is_root_archetype then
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

	@native
	local function world_add(world: world, entity: i53, id: i53): ()
		local record = entity_index_try_get_unsafe(entity :: number)
		if not record then
			return
		end

		local src = record.archetype
		if src.owned_columns_map[id] then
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
				local idr_df = id_record_ensure(world, id)
				if bit32.btest(idr_df.flags, ECS_ID_DONT_FRAGMENT) then
					dont_fragment_insert(world, record, entity, id, idr_df, nil, false)
					return
				end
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
			if df_enabled then
				-- as in world_set; a tag without OnAdd is written straight into its pool
				idr = component_index[id]
				local sparse = if idr then idr.sparse else nil
				if sparse then
					if not idr.on_add then
						local key = ECS_ENTITY_T_LO(entity)
						local map_max = sparse.map_max
						if key <= map_max and buffer.readu32(sparse.map, key * 4) ~= 0 then
							return
						end
						local n = sparse.size + 1
						if n <= sparse.capacity and key <= map_max then
							buffer.writeu32(sparse.map, key * 4, n)
							buffer.writef64(sparse.entities, (n - 1) * 8, entity)
							sparse.size = n
							record.df = true
							return
						end
					end
					dont_fragment_add(world, record, entity, id, idr)
					return
				end
			end

			local edges = archetype_edges
			local edge = edges[src.id]

			-- Edge first, as in world_set.
			to = edge[id]
			if not to then
				to, idr = traverse_add_component(src, id)
				if not to then
					dont_fragment_add(world, record, entity, id, idr)
					return
				end
			else
				idr = component_index[id]
			end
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

	-- Callers check record.df first, which implies df_enabled.
	@native
	local function fetch_sparse(id: i53, entity: i53): any
		local idr = component_index[id]
		if not idr then
			return nil
		end
		local sparse = idr.sparse
		if not sparse then
			-- (*, T) records have no pool of their own.
			local df_pairs = idr.dont_fragment_pairs
			if df_pairs then
				for _, idr_p in df_pairs do
					local psparse = idr_p.sparse :: pool
					local pidx = pool_find(psparse, entity)
					if pidx ~= 0 then
						return psparse.values[pidx]
					end
				end
			end
			return nil
		end
		local idx = pool_find(sparse, entity)
		if idx == 0 then
			return nil
		end
		local v = sparse.values[idx]
		if sparse.wc then
			local pair_id = if sparse.exclusive then v else v[1]
			local psparse = component_index[pair_id].sparse :: pool
			local pidx = pool_find(psparse, entity)
			v = if pidx ~= 0 then psparse.values[pidx] else nil
		end
		return v
	end

	@native
	local function fetch_any(id: i53, entity: i53, record: record, columns_map: { [i53]: Column }, row: number): any
		local column = columns_map[id]
		if column then
			return column[row]
		end
		-- record.df is only set in a world with DontFragment ids
		if df_enabled and record.df then
			return fetch_sparse(id, entity)
		end
		return nil
	end

	@native
	local function world_get(world: world, entity: i53,
		a: i53, b: i53?, c: i53?, d: i53?, e: i53?): ...any
		-- entity_index_try_get_unsafe written out: the inliner leaves moves and jumps behind
		local record = eindex_sparse_array[ECS_ENTITY_T_LO(entity)]
		if not record or eindex_dense_array[record.dense] ~= entity then
			return nil
		end

		local archetype = record.archetype

		local columns_map = archetype.columns_map
		local row = record.row

		local va = fetch_any(a, entity, record, columns_map, row)

		if not b then
			return va
		elseif not c then
			return va, fetch_any(b, entity, record, columns_map, row)
		elseif not d then
			return va, fetch_any(b, entity, record, columns_map, row), fetch_any(c, entity, record, columns_map, row)
		elseif not e then
			return va, fetch_any(b, entity, record, columns_map, row), fetch_any(c, entity, record, columns_map, row), fetch_any(d, entity, record, columns_map, row)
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
					for _, listener in listeners_by_id[component] do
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

	-- world:has in a world with DontFragment ids: an id missing from the columns can
	-- still be in a pool.
	@native
	local function world_has_sparse(world: world, entity: i53, columns_map: { [i53]: Column },
		a: i53, b: i53?, c: i53?, d: i53?, e: i53?): boolean

		if columns_map[a] ~= nil and
			(b == nil or columns_map[b] ~= nil) and
			(c == nil or columns_map[c] ~= nil) and
			(d == nil or columns_map[d] ~= nil) and
			(e == nil or error("args exceeded"))
		then
			return true
		end

		if b == nil then
			local idr = component_index[a]
			if not idr then
				return false
			end
			local sparse = idr.sparse
			if sparse then
				local key = ECS_ENTITY_T_LO(entity)
				return key <= sparse.map_max and buffer.readu32(sparse.map, key * 4) ~= 0
			end
			return dont_fragment_has(world, columns_map, entity, a)
		end

		return dont_fragment_has(world, columns_map, entity, a) and
			(b == nil or dont_fragment_has(world, columns_map, entity, b)) and
			(c == nil or dont_fragment_has(world, columns_map, entity, c)) and
			(d == nil or dont_fragment_has(world, columns_map, entity, d))
	end

	@native
	local function world_has(world: world, entity: i53,
		a: i53, b: i53?, c: i53?, d: i53?, e: i53?): boolean

		-- entity_index_try_get_unsafe written out: the inliner leaves moves and jumps behind
		local record = eindex_sparse_array[ECS_ENTITY_T_LO(entity)]
		if not record or eindex_dense_array[record.dense] ~= entity then
			return false
		end

		local archetype = record.archetype
		if not archetype then
			return false
		end

		local columns_map = archetype.columns_map

		if columns_map[a] ~= nil and
			(b == nil or columns_map[b] ~= nil) and
			(c == nil or columns_map[c] ~= nil) and
			(d == nil or columns_map[d] ~= nil) and
			(e == nil or error("args exceeded"))
		then
			return true
		end
		-- only a miss can still be a DontFragment component
		if df_enabled then
			if b == nil then
				local idr = component_index[a]
				if not idr then
					return false
				end
				local sparse = idr.sparse
				if sparse then
					local key = ECS_ENTITY_T_LO(entity)
					return key <= sparse.map_max and buffer.readu32(sparse.map, key * 4) ~= 0
				end
			end
			return world_has_sparse(world, entity, columns_map, a, b, c, d, e)
		end
		return false
	end

	@native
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
		local idr = component_index[r]

		if not idr then
			return nil
		end

			local archetype_id = archetype.id
		local count = idr.counts[archetype_id]
		if not count then
			local wsparse = idr.sparse
			if wsparse then
				local widx = pool_find(wsparse, entity)
				if widx ~= 0 then
					local v = wsparse.values[widx]
					local nth_df = index or 0
					local pair_id
					if wsparse.exclusive then
						if nth_df == 0 then
							pair_id = v
						end
					else
						pair_id = v[nth_df + 1]
					end
					if pair_id then
						return entity_index_get_alive(world.entity_index, ECS_PAIR_SECOND(pair_id))
					end
				end
			end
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

		return entity_index_get_alive(world.entity_index, ECS_PAIR_SECOND(nth))
	end

	local function world_parent(world: world, entity: i53): i53?
		return world_target(world, entity, EcsChildOf, 0)
	end

	@native
	local function world_remove(world: world, entity: i53, id: i53)
		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return
		end
		local from = record.archetype

		if from.owned_columns_map[id] then
			local idr = component_index[id]
			local on_remove = idr.on_remove

			if on_remove then
				on_remove(entity, id)
			end

			local to = archetype_traverse_remove(world, id, record.archetype)

			inner_entity_move(entity, record, to)
		elseif world.df_enabled then
			local idr = component_index[id]
			if not idr then
				return
			end
			local sparse = idr.sparse
			if not sparse then
				return
			end
			if idr.on_remove or ECS_IS_PAIR(id) then
				dont_fragment_remove(world, entity, id, idr)
				return
			end
			pool_erase(sparse, entity)
		end
	end

	local dont_fragment_delete_component
	local dont_fragment_delete_relation
	local dont_fragment_delete_target

	-- Entities whose relationship cleanup is running (see world_delete).
	local deleting: { [i53]: true } = {}

	-- Runs the entity's OnRemove hooks with delete = true and takes it out of its archetype
	-- without freeing its id. Only for entities that something refers to; world_delete
	-- has this inline for the rest.
	local function world_delete_own_components(entity: i53, record: record)
		if record.df then
			dont_fragment_entity_sweep(world, entity, true)
			record.df = nil
		end

		local archetype = record.archetype
		if archetype and record.row ~= 0 then
			local id_types = archetype.types
			for i, cr in archetype.idrs do
				local on_remove = cr.on_remove
				if on_remove then
					on_remove(entity, id_types[i], true)
				end
			end
			local row = record.row
			if row ~= 0 then
				archetype_delete(world, record.archetype, row)
				record.archetype = ROOT_ARCHETYPE
				record.row = 0
			end
		end
	end

	@native
	local function world_delete(world: world, entity: i53)
		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return
		end

		if record.cr or entity_index.cr_unindexed then
			local component_index = world.component_index
			local archetypes = world.archetypes
			local tgt = ECS_PAIR(EcsWildcard, entity)
			local rel = ECS_PAIR(entity, EcsWildcard)

			local idr_t: componentrecord? = component_index[tgt]
			local idr: componentrecord? = component_index[entity]
			local idr_r: componentrecord? = component_index[rel]

			if not (idr or idr_t or idr_r) then
				-- nothing refers to this index any more, skip the lookups next time
				record.cr = nil
			elseif deleting[entity] then
				-- Re-entered through a relationship cycle, or a hook deleting an entity whose
				-- cleanup is running: drop its components now and let the outer call free the
				-- id. Freed early, the index could be reused while the cascade is still
				-- matching pairs on it.
				world_delete_own_components(entity, record)
				return
			else
				deleting[entity] = true
				-- Dependents are cleaned up before the entity's own components, so OnRemove
				-- runs for children before parents (how_to/110_hooks.luau). If the entity's
				-- own archetype refers to the entity, its row goes first instead, so the
				-- cascade below cannot reach the entity itself.
				local archetype = record.archetype
				if archetype then
					local columns_map = archetype.columns_map
					if (idr and columns_map[entity])
						or (idr_t and columns_map[tgt])
						or (idr_r and columns_map[rel])
					then
						world_delete_own_components(entity, record)
					end
				end
			end

			if idr then
				if bit32.btest(idr.flags, ECS_ID_MARKED_FOR_DELETE) then
					idr = nil
				else
					idr.flags = bit32.bor(idr.flags, ECS_ID_MARKED_FOR_DELETE)
				end
			end
			if idr_t then
				if bit32.btest(idr_t.flags, ECS_ID_MARKED_FOR_DELETE) then
					idr_t = nil
				else
					idr_t.flags = bit32.bor(idr_t.flags, ECS_ID_MARKED_FOR_DELETE)
				end
			end
			if idr_r then
				if bit32.btest(idr_r.flags, ECS_ID_MARKED_FOR_DELETE) then
					idr_r = nil
				else
					idr_r.flags = bit32.bor(idr_r.flags, ECS_ID_MARKED_FOR_DELETE)
				end
			end
			-- The cascade nils idr, idr_t and idr_r as it consumes them, so keep handles for unmarking.
			local marked_idr, marked_idr_t, marked_idr_r = idr, idr_t, idr_r

			if df_enabled then
				if idr and idr.sparse then
					dont_fragment_delete_component(entity, idr)
					idr = nil
				end
				if idr_r and idr_r.sparse then
					dont_fragment_delete_relation(rel, idr_r)
					idr_r = nil
				end
				if idr_t and idr_t.dont_fragment_pairs then
					dont_fragment_delete_target(idr_t)
				end
			end

			if idr then
				local flags = idr.flags
				if (bit32.btest(flags, ECS_ID_DELETE) == true) then
					local cache = idr.cache
					local cursor = 0
					while cursor < #cache do
						cursor += 1
						local archetype_id = cache[cursor]
						local idr_archetype = archetypes[archetype_id]
						if not idr_archetype then
							continue
						end

						local entities = idr_archetype.entities
						local i = #entities
						while i > 0 do
							world_delete(world, entities[i])
							i = #entities
						end
						archetype_destroy(world, idr_archetype)
					end
				else
					local on_remove = idr.on_remove
					if on_remove then
						for archetype_id in idr.records do
							local idr_archetype = archetypes[archetype_id]
							local to = archetype_traverse_remove(world, entity, idr_archetype)
							if to == idr_archetype then
								idr_archetype.columns_map[entity] = nil
							else
								local entities = idr_archetype.entities
								local n = #entities
								for i = n, 1, -1 do
									local e = entities[i]
									on_remove(e, entity)
									local r = eindex_sparse_array[ECS_ID(e :: number)]
									inner_entity_move(e, r, to)
								end
							end
							archetype_destroy(world, idr_archetype)
						end
					else
						for archetype_id in idr.records do
							local idr_archetype = archetypes[archetype_id]
							local to = archetype_traverse_remove(world, entity, idr_archetype)
							if to == idr_archetype then
								idr_archetype.columns_map[entity] = nil
							else
								local entities = idr_archetype.entities
								local n = #entities
								for i = n, 1, -1 do
									local e = entities[i]
									local r = eindex_sparse_array[ECS_ID(e :: number)]
									inner_entity_move(e, r, to)
								end
							end
							archetype_destroy(world, idr_archetype)
						end
					end
					component_index[entity] = nil
				end
			end

			if idr_t then
				local entity_lo = ECS_ENTITY_T_LO(entity)
				local to_remove = {} :: { [i53]: componentrecord }
				local cache = idr_t.cache
				local i = 0
				while i < #cache do
					i += 1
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
						if ECS_PAIR_SECOND(id) ~= entity_lo then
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
						if remove_count > 0 then
							table.clear(to_remove)
						end
						local row = #entities
						while row > 0 do
							world_delete(world, entities[row])
							row = #entities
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
					local cache = idr_r.cache
					local cursor = 0
					while cursor < #cache do
						cursor += 1
						local archetype_id = cache[cursor]
						local idr_r_archetype = archetypes[archetype_id]
						if not idr_r_archetype then
							-- Destroyed by a recursive delete while iterating.
							continue
						end
						local entities = idr_r_archetype.entities
						local i = #entities
						while i > 0 do
							world_delete(world, entities[i])
							i = #entities
						end
						archetype_destroy(world, idr_r_archetype)
					end
				else
					local counts = idr_r.counts
					local records = idr_r.records
					for archetype_id in archetype_ids do
						local idr_r_archetype = archetypes[archetype_id]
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
							local on_remove = component_index[id].on_remove
							if on_remove then
								-- NOTE(marcus): We assume these hooks do not move entities, since the destination is computed from the archetype they
								-- were in before the hooks ran.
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

			-- Harmless if the record was removed from component_index during the cascade.
			if marked_idr then
				marked_idr.flags = bit32.band(marked_idr.flags, ECS_ID_MARKED_FOR_DELETE_CLEAR)
			end
			if marked_idr_t then
				marked_idr_t.flags = bit32.band(marked_idr_t.flags, ECS_ID_MARKED_FOR_DELETE_CLEAR)
			end
			if marked_idr_r then
				marked_idr_r.flags = bit32.band(marked_idr_r.flags, ECS_ID_MARKED_FOR_DELETE_CLEAR)
			end

			deleting[entity] = nil
			if eindex_dense_array[record.dense] ~= entity then
				return
			end
		end

		if record.df then
			dont_fragment_entity_sweep(world, entity, true)
			record.df = nil
		end

		local archetype = record.archetype
		if archetype and record.row ~= 0 then
			-- Hooks run while the archetype and component records are still valid.
			local id_types = archetype.types
			for i, cr in archetype.idrs do
				local on_remove = cr.on_remove
				if on_remove then
					on_remove(entity, id_types[i], true)
				end
			end
			-- An on_remove hook can move the entity, so row is read again.
			local row = record.row
			if row ~= 0 then
				archetype_delete(world, record.archetype, row)
			end
		end

		local dense = record.dense
		local i_swap = entity_index.alive_count
		entity_index.alive_count = i_swap - 1

		local e_swap = eindex_dense_array[i_swap]
		local r_swap = entity_index_try_get_any(e_swap) :: record
		r_swap.dense = dense
		record.archetype = ROOT_ARCHETYPE
		record.row = 0
		record.dense = i_swap

		eindex_dense_array[dense] = e_swap
		eindex_dense_array[i_swap] = ECS_GENERATION_INC(entity)
	end

	function dont_fragment_delete_component(component: i53, idr: componentrecord)
		local sparse = idr.sparse :: pool
		if bit32.btest(idr.flags, ECS_ID_DELETE) then
			local n = sparse.size
			local holders = table.create(n) :: {i53}
			local ebuf = sparse.entities
			for i = 1, n do
				holders[i] = buffer.readf64(ebuf, (i - 1) * 8)
			end
			for i = n, 1, -1 do
				world_delete(world, holders[i])
			end
		else
			local on_remove = idr.on_remove
			if on_remove then
				local n = sparse.size
				local holders = table.create(n) :: {i53}
				local ebuf = sparse.entities
				for i = 1, n do
					holders[i] = buffer.readf64(ebuf, (i - 1) * 8)
				end
				for i = n, 1, -1 do
					local e = holders[i]
					if pool_find(sparse, e) ~= 0 then
						on_remove(e, component)
					end
				end
			end
			pool_reset(sparse)
		end
		world.df_records[component] = nil :: any
		component_index[component] = nil :: any
	end

	function dont_fragment_delete_relation(rel: i53, idr_r: componentrecord)
		local wsparse = idr_r.sparse :: pool
		local n = wsparse.size
		local holders = table.create(n) :: {i53}
		local ebuf = wsparse.entities
		for i = 1, n do
			holders[i] = buffer.readf64(ebuf, (i - 1) * 8)
		end
		if bit32.btest(idr_r.flags, ECS_ID_DELETE) then
			for i = n, 1, -1 do
				world_delete(world, holders[i])
			end
		else
			for i = n, 1, -1 do
				local e = holders[i]
				local widx = pool_find(wsparse, e)
				if widx ~= 0 then
					local v = wsparse.values[widx]
					if wsparse.exclusive then
						local idr_p = component_index[v]
						local on_remove = idr_p.on_remove
						if on_remove and pool_find(idr_p.sparse :: pool, e) ~= 0 then
							on_remove(e, v)
						end
					else
						for j = #v, 1, -1 do
							local pair_id = v[j]
							local idr_p = component_index[pair_id]
							local on_remove = idr_p.on_remove
							if on_remove and pool_find(idr_p.sparse :: pool, e) ~= 0 then
								on_remove(e, pair_id)
							end
						end
					end
				end
			end
		end
		local wc_pairs = idr_r.wildcard_pairs
		if wc_pairs then
			for pair_id, idr_p in wc_pairs do
				pool_reset(idr_p.sparse :: pool)
				component_index[pair_id] = nil :: any
				local idr_t2 = component_index[ECS_PAIR(EcsWildcard, ECS_PAIR_SECOND(pair_id))]
				if idr_t2 then
					local df_pairs = idr_t2.dont_fragment_pairs
					if df_pairs then
						df_pairs[pair_id] = nil :: any
					end
				end
			end
		end
		pool_reset(wsparse)
		world.df_records[rel] = nil :: any
		component_index[rel] = nil :: any
	end

	function dont_fragment_delete_target(idr_t: componentrecord)
		local df_pairs = idr_t.dont_fragment_pairs :: Map<i53, componentrecord>
		for pair_id, idr_p in df_pairs do
			local sparse = idr_p.sparse :: pool
			local n = sparse.size
			local holders = table.create(n) :: {i53}
			local ebuf = sparse.entities
			for i = 1, n do
				holders[i] = buffer.readf64(ebuf, (i - 1) * 8)
			end
			if bit32.btest(idr_p.flags, ECS_ID_DELETE_TARGET) then
				for i = n, 1, -1 do
					world_delete(world, holders[i])
				end
			else
				for i = n, 1, -1 do
					local e = holders[i]
					if pool_find(sparse, e) ~= 0 then
						dont_fragment_remove(world, e, pair_id, idr_p)
					end
				end
			end
			component_index[pair_id] = nil :: any
			local idr_wc = component_index[ECS_PAIR(ECS_PAIR_FIRST(pair_id), EcsWildcard)]
			if idr_wc then
				local wc_pairs = idr_wc.wildcard_pairs
				if wc_pairs then
					wc_pairs[pair_id] = nil :: any
				end
			end
			df_pairs[pair_id] = nil :: any
		end
		idr_t.dont_fragment_pairs = nil
	end

	@native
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
		local next_count = alive_count + 1
		-- Only ids from the allocator's range [range_begin, range_end) are recycled.
		local recycled = dense_array[next_count]
		if recycled then
			if entity_index.range_begin == nil or entity_index_in_range(entity_index, recycled) then
				entity_index.alive_count = next_count
				return recycled
			end
			entity_index_park_free(entity_index, next_count)
		end
		local id = entity_index.max_id + 1
		local range_end = entity_index.range_end
		ecs_assert(range_end == nil or id < range_end, ECS_INTERNAL_ERROR_INCOMPATIBLE_ENTITY)
		entity_index.max_id = id
		entity_index.alive_count = next_count
		dense_array[next_count] = id
		sparse_array[id] = { dense = next_count, row = 0, archetype = ROOT_ARCHETYPE }
		return id
	end

	@native
	local function world_clear(world: world, entity: i53)
		local record = entity_index_try_get_unsafe(entity)
		if not record then
			return
		end

		if record.df then
			dont_fragment_entity_sweep(world, entity)
			record.df = nil
		end

		-- Entities with only DontFragment components have no row, and sweep hooks can remove the last fragmenting component, so row is checked after
		-- the sweep.
		if record.row == 0 then return end

		local archetype = record.archetype
		local id_types = archetype.types
		for i, idr in archetype.idrs do
			local on_remove = idr.on_remove
			if on_remove then
				on_remove(entity, id_types[i])
			end
		end
		archetype_delete(world, record.archetype, record.row)

		record.archetype = world.ROOT_ARCHETYPE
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

	@native
	local function world_contains(world: world, entity: i53): boolean
		local r = eindex_sparse_array[ECS_ID(entity)]
		if not r then
			return false
		end
		local dense = r.dense
		if dense == 0 or dense > entity_index.alive_count then
			return false
		end
		return eindex_dense_array[dense] == entity
	end

	local function world_cleanup(world: world)
		for _, archetype in archetypes do
			if #archetype.entities == 0 then
				archetype_destroy(world, archetype)
			end
		end

		for _, idr in component_index do
			local cache = idr.cache
			local last = #cache
			if last == idr.size then
				continue
			end
			local n = 0
			if idr.size ~= 0 then
				local records = idr.records
				for i = 1, last do
					local archetype_id = cache[i]
					if records[archetype_id] then
						n += 1
						cache[n] = archetype_id
					end
				end
			end
			for i = n + 1, last do
				cache[i] = nil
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
		local id = world.max_component_id + 1
		if id > HI_COMPONENT_ID then
			-- Component ids are not nominal, so going past HI_COMPONENT_ID would collide with entity ids.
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
	world.delete = world_delete
	world.component = world_component
	world.add = world_add
	world.set = world_set
	world.get = world_get :: any
	world.has = world_has :: any
	world.target = world_target
	world.parent = world_parent
	world.contains = world_contains
	world.exists = world_exists
	world.cleanup = world_cleanup
	world.each = world_each
	world.children = world_children
	world.range = world_range

	if DEBUG then
		-- Debug checks are DEBUG_ prefixed so they can be grepped and read as the API's invariants without reading the implementation.
		local DEBUG_DELETING_ENTITY: i53?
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
			if not r then
				error([[
					This Entity handle was never created on this world. You are
					probably holding onto an entity from a different world or a
					malformed id.
				]], 2)
			end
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

		-- Cascading deletes call world_delete internally, so the checked version replaces the upvalue and calls the original through
		-- canonical_world_delete.
		local canonical_world_delete = world_delete
		local DEBUG_DERIVED_OF_DELETED: { i53 } = {}
		local function world_delete_checked(world: world, entity: i53)
			if DEBUG_DELETING_ENTITY == nil then
				DEBUG_IS_INVALID_ENTITY(entity)
			end
			local component_index = world.component_index
			local idr_isa = component_index[ECS_PAIR(EcsIsA, entity)]
			if idr_isa then
				for archetype_id in idr_isa.records do
					for _, derived in world.archetypes[archetype_id].entities do
						if component_index[derived] ~= nil then
							table.insert(DEBUG_DERIVED_OF_DELETED, derived)
						end
					end
				end
			end
			local parent_deleting = DEBUG_DELETING_ENTITY
			DEBUG_DELETING_ENTITY = entity
			canonical_world_delete(world, entity)
			DEBUG_DELETING_ENTITY = parent_deleting
			if parent_deleting == nil and #DEBUG_DERIVED_OF_DELETED > 0 then
				local derived_list = DEBUG_DERIVED_OF_DELETED
				DEBUG_DERIVED_OF_DELETED = {}
				for _, derived in derived_list do
					if world_contains(world, derived) and world.component_index[derived] ~= nil then
						error(ECS_DEBUG_ERROR_BASE_IN_USE, 2)
					end
				end
			end
		end
		world_delete = world_delete_checked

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
		world.delete = world_delete_checked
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
	world_set(world, EcsIsA, EcsName, "jecs.IsA")
	world_set(world, EcsDontFragment, EcsName, "jecs.DontFragment")

	world_set(world, EcsOnDelete, EcsName, "jecs.OnDelete")
	world_set(world, EcsOnDeleteTarget, EcsName, "jecs.OnDeleteTarget")

	world_set(world, EcsDelete, EcsName, "jecs.Delete")
	world_set(world, EcsRemove, EcsName, "jecs.Remove")
	world_set(world, EcsName, EcsName, "jecs.Name")
	world_set(world, EcsRest, EcsName, "jecs.Rest")

	world_add(world, EcsChildOf, ECS_PAIR(EcsOnDeleteTarget, EcsDelete))
	world_add(world, EcsChildOf, EcsExclusive)

	world_add(world, EcsOnDelete, EcsExclusive)
	world_add(world, EcsOnDeleteTarget, EcsExclusive)

	for i = EcsRest + 1, ecs_max_tag_id do
		ENTITY_INDEX_NEW_ID(world)
	end

	if DEBUG then
		-- Late trait changes are UB (see id_record_create) and unchecked in release. Debug worlds put OnAdd hooks on the trait ids, which records created
		-- afterwards pick up, so the guard runs when a trait is added and nothing else pays for it. This has to run before the ecs_metadata loop or
		-- preregistered components would pick up a nil hook. There is no remove guard because entity deletion strips (IsA, _) pairs through the same hook,
		-- and it could not tell a late trait removal from delete cleanup.
		local function trait_guard(entity: i53, id: i53)
			local component_index = world.component_index
			if component_index[entity] ~= nil or component_index[ECS_PAIR(entity, EcsWildcard)] ~= nil then
				error(ECS_DEBUG_ERROR_TRAIT_IN_USE)
			end
		end
		world_set(world, EcsDontFragment, EcsOnAdd, trait_guard)
		world_set(world, EcsIsA, EcsOnAdd, trait_guard)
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

local function sort_by_type_count_desc(a: Archetype, b: Archetype)
	return #a.types > #b.types
end

return {
	new = new,
	new_w_id = new_w_id,
	new_low_id = new_low_id,

	ECS_ASSERT_VALID_VERSION = ECS_ASSERT_VALID_VERSION :: (World) -> (),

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
	OnAdd = (EcsOnAdd :: any) :: Component<<T>(entity: Entity, id: Id<T>, data: T, oldArchetype: Archetype) -> ()>,
	--- OnRemove Hook to detect removed components (see more how_to/110_hooks.luau)
	OnRemove = (EcsOnRemove :: any) :: Component<<T>(entity: Entity, id: Id<T>, delete: boolean?) -> ()>,
	--- OnChange Hook to detect mutations (see more how_to/110_hooks.luau)
	OnChange = (EcsOnChange :: any) :: Component<<T>(entity: Entity, id: Id<T>, data: T, oldArchetype: Archetype) -> ()>,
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
	--- Relationship that establishes component inheritance. A component with an
	--- (IsA, Base) pair matches has/get/queries/each for Base. Resolved at
	--- archetype creation (storage-level), so it must be set up before the
	--- component is used.
	IsA = (EcsIsA :: any) :: Entity<nil>,
	--- Trait that stores a component in sparse storage instead of archetypes.
	--- Adding/removing it never moves the entity between archetypes. Works for
	--- components and relationships (including Exclusive). Must be added
	--- before the component is used.
	DontFragment = (EcsDontFragment :: any) :: Entity<nil>,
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
	query_sort = query_sort,
	sort_by_type_count_desc = sort_by_type_count_desc,

	find_observers = find_observers :: (World, Component, Component) -> { Observer },

	ECS_ID = ECS_ENTITY_T_LO :: (Entity) -> number,
	ECS_GENERATION_INC = ECS_GENERATION_INC :: (Entity) -> Entity,
	ECS_GENERATION = ECS_GENERATION :: (Entity) -> number,
	ECS_ID_IS_WILDCARD = ECS_ID_IS_WILDCARD,
	ECS_ID_IS_EXCLUSIVE = ECS_ID_IS_EXCLUSIVE,
	ECS_ID_DELETE = ECS_ID_DELETE,
	ECS_ID_DELETE_TARGET = ECS_ID_DELETE_TARGET,
	ECS_META_RESET = ECS_META_RESET,
	ECS_COMBINE = ECS_COMBINE :: (number, number) -> Entity,
	ECS_ENTITY_MASK = ECS_ENTITY_MASK,
}
