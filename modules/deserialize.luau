--!strict
--!optimize 2
local jecs = require("@jecs")

type Context = { [jecs.Entity<any>]: jecs.Entity<any> }

local function ecs_ensure_entity(world: jecs.World, id: jecs.Entity<any>, ctx: Context): jecs.Entity<any>
	local ser_id = id

	local deser_id = ctx[ser_id]
	if not deser_id then
		if not world:exists(ser_id)
			or (world:contains(ser_id) and not world:get(ser_id, jecs.Name))
		then
			deser_id = world:entity(id)
		else
			if world:contains(ser_id)  then
				if world:has(ser_id, jecs.Name) then
					deser_id = ser_id
				else
					deser_id = world:entity(ser_id)
				end
			else
				if world:exists(ser_id) then
					deser_id = world:entity()
				else
					deser_id = world:entity(ser_id)
				end
			end
		end
		ctx[ser_id] = deser_id
	end

	return deser_id
end

local function ecs_deser_pairs(world: jecs.World, rel: jecs.Entity<any>, tgt: jecs.Entity<any>, ctx: Context)
	rel = ecs_ensure_entity(world, rel, ctx)
	tgt = ecs_ensure_entity(world, tgt, ctx)

	return jecs.pair(rel, tgt)
end

return {
	ecs_ensure_entity = ecs_ensure_entity,
	ecs_deser_pairs = ecs_deser_pairs,
}
