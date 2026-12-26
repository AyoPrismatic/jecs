--!strict
--!optimize 2
local jecs = require("@jecs")

export type entry = {
	set: { jecs.Entity }?,
	values: { any }?,
	removed: { jecs.Entity }?,
	pair: true,
	relation: jecs.Entity<any>,
	target: jecs.Entity<any>,
} | {
	set: { jecs.Entity }?,
	values: { any }?,
	removed: { jecs.Entity }?,
	pair: false?,
}

export type snapshot = { [string]: entry }

return {}
