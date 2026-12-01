class_name HiveNetworks
extends RefCounted
## Contained flows: water going up trunks, sewage and refuse going down them. A trunk is a
## vertical run of trunk cells in one (x, z) column; it serves buildings within
## cfg.service_radius cells of it on each deck it passes (the last stretch of pipe is not
## modelled).
##
##   water   A run must start with a pump on the sump deck. A pump pushes water `lift` decks
##           above itself; a second pump inside that reach relays it further. The top decks
##           are served first. A cistern fills from spare flow and feeds every deck at or
##           below itself by gravity, pump or no pump.
##   sewage  Buildings discharge into a drop stack in reach. Flow adds up on the way down;
##           where it exceeds the stack's capacity the excess bursts out on that deck. The
##           bottom of the run is the outfall: reclaimers in reach treat what they can, the
##           rest is dumped on the deck below.
##   refuse  Chutes work like stacks, for solids.
##
## What finds no trunk stays where it was made, loose. That is the only way contained filth
## becomes uncontained filth, and HiveFlows takes it from there.


static func rebuild(hv: Hive) -> void:
	hv.runs_water = _runs(hv, [HiveDefs.ROLE_PUMP, HiveDefs.ROLE_RISER, HiveDefs.ROLE_CISTERN])
	hv.runs_sewage = _runs(hv, [HiveDefs.ROLE_STACK])
	hv.runs_refuse = _runs(hv, [HiveDefs.ROLE_CHUTE])
	hv.net_dirty = false


## Vertical runs of cells whose role is in `roles`, as Vector4i(x, z, y_bottom, y_top).
static func _runs(hv: Hive, roles: Array) -> Array[Vector4i]:
	var out: Array[Vector4i] = []
	for z in hv.d:
		for x in hv.w:
			var y := 0
			while y < hv.h:
				if roles.has(hv.role_at(hv.idx(x, y, z))):
					var y0 := y
					while y + 1 < hv.h and roles.has(hv.role_at(hv.idx(x, y + 1, z))):
						y += 1
					out.append(Vector4i(x, z, y0, y))
				y += 1
	return out


static func step(hv: Hive) -> void:
	if hv.net_dirty:
		rebuild(hv)
	var df := hv.defs
	hv.find_top()
	var n := (hv.top + 1) * hv.layer
	var kind := hv.kind
	var need := hv.need
	var got := hv.got
	var radius := int(hv.cfg["service_radius"])
	need.fill(0.0)
	got.fill(0.0)

	# Demand, people and jobs.
	var pop := 0.0
	var jobs := 0.0
	for i in n:
		var k := kind[i]
		if k == 0:
			continue
		need[i] = df.water[k]
		pop += df.pop[k]
		jobs += df.workers[k]
	var labour := 1.0 if jobs <= 0.0 else minf(1.0, pop * float(hv.cfg["work_share"]) / jobs)

	# Water a reclaimer made last tick goes to its neighbours first.
	for i in n:
		if hv.reclaim_out[i] > 0.0:
			_serve(hv, i, hv.reclaim_out[i], radius)
			hv.reclaim_out[i] = 0.0

	hv.pressure.fill(0)
	var energy := 0.0
	for run in hv.runs_water:
		energy += _water_run(hv, run, radius)
	hv.energy = energy

	var demand := 0.0
	var served := 0.0
	for i in n:
		if need[i] > 0.0:
			hv.water_ok[i] = got[i] / need[i]
			demand += need[i]
			served += got[i]
		else:
			hv.water_ok[i] = 1.0

	# What every building makes this tick.
	var pend_s := hv.pend_s
	var pend_r := hv.pend_r
	pend_s.fill(0.0)
	pend_r.fill(0.0)
	var made := 0.0
	var goods := 0.0
	for i in n:
		var k := kind[i]
		if k == 0:
			continue
		var ok := hv.water_ok[i]
		var act := 1.0
		if df.role[k] == HiveDefs.ROLE_FACTORY:
			act = ok * labour
			goods += df.goods[k] * act
		# People still produce sewage without running water, only less of it.
		var s := df.sewage[k] * (0.3 + 0.7 * ok) * act
		var r := df.refuse[k] * act
		var sm := df.smog[k] * act
		pend_s[i] = s
		pend_r[i] = r
		if sm > 0.0:
			hv.smog[i] += sm
		made += s + r + sm
	hv.produced += made
	hv.goods_total += goods

	hv.rc_used.fill(0.0)
	for run in hv.runs_sewage:
		_drain_run(hv, run, radius, pend_s, hv.effluent, true)
	for run in hv.runs_refuse:
		_drain_run(hv, run, radius, pend_r, hv.refuse, false)

	# No trunk in reach, or no room in it: it lands where it was made.
	var spilled := 0.0
	for i in n:
		if pend_s[i] > 0.0:
			hv.effluent[i] += pend_s[i]
			spilled += pend_s[i]
		if pend_r[i] > 0.0:
			hv.refuse[i] += pend_r[i]
			spilled += pend_r[i]

	# Reclaimers with capacity to spare skim the effluent standing around them.
	for i in n:
		var k := kind[i]
		if k == 0 or df.role[k] != HiveDefs.ROLE_RECLAIMER:
			continue
		var room := df.capacity[k] - hv.rc_used[i]
		if room <= 0.0:
			continue
		var x := hv.cell_x(i)
		var z := hv.cell_z(i)
		var base := i - x - z * hv.w
		for dz in range(-1, 2):
			var zz := z + dz
			if zz < 0 or zz >= hv.d:
				continue
			for dx in range(-1, 2):
				var xx := x + dx
				if xx < 0 or xx >= hv.w:
					continue
				var j := base + zz * hv.w + xx
				var take := minf(hv.effluent[j], room)
				if take > 0.0:
					hv.effluent[j] -= take
					hv.rc_used[i] += take
					hv.reclaim_out[i] += take * df.yield_[k]
					hv.removed += take
					room -= take

	hv.stats = {
		"pop": pop, "jobs": jobs, "labour": labour, "water_demand": demand,
		"water_served": served, "energy": energy, "goods": goods, "made": made,
		"spilled": spilled,
	}


## Hand `amount` of water to consumers within `radius` of cell `ci` on its deck. Returns what
## is left over.
static func _serve(hv: Hive, ci: int, amount: float, radius: int) -> float:
	var x := hv.cell_x(ci)
	var z := hv.cell_z(ci)
	var base := ci - x - z * hv.w
	var need := hv.need
	var got := hv.got
	for dz in range(-radius, radius + 1):
		var zz := z + dz
		if zz < 0 or zz >= hv.d:
			continue
		for dx in range(-radius, radius + 1):
			var xx := x + dx
			if xx < 0 or xx >= hv.w:
				continue
			var j := base + zz * hv.w + xx
			var lack := need[j] - got[j]
			if lack > 0.0:
				var g := minf(lack, amount)
				got[j] += g
				amount -= g
				if amount <= 0.0:
					return 0.0
	return amount


## Take up to `room` of pending discharge from buildings within `radius` of cell `ci`.
static func _collect(hv: Hive, ci: int, room: float, radius: int, pend: PackedFloat32Array) -> float:
	var x := hv.cell_x(ci)
	var z := hv.cell_z(ci)
	var base := ci - x - z * hv.w
	var taken := 0.0
	for dz in range(-radius, radius + 1):
		var zz := z + dz
		if zz < 0 or zz >= hv.d:
			continue
		for dx in range(-radius, radius + 1):
			var xx := x + dx
			if xx < 0 or xx >= hv.w:
				continue
			var j := base + zz * hv.w + xx
			if pend[j] > 0.0:
				var t := minf(pend[j], room - taken)
				pend[j] -= t
				taken += t
				if taken >= room:
					return taken
	return taken


static func _water_run(hv: Hive, run: Vector4i, radius: int) -> float:
	var df := hv.defs
	var x := run.x
	var z := run.y
	var y0 := run.z
	var y1 := run.w
	# How much flow can reach each deck of the run (0 = dry). It never grows going up.
	var reach := PackedFloat32Array()
	reach.resize(y1 - y0 + 1)
	var head := -1
	var avail := 0.0
	for y in range(y0, y1 + 1):
		var i := hv.idx(x, y, z)
		var k := hv.kind[i]
		if df.role[k] == HiveDefs.ROLE_PUMP:
			if y == 0:
				head = int(df.lift[k])
				avail = df.capacity[k]
			elif head >= 0:
				head = int(df.lift[k])
				avail = minf(avail, df.capacity[k])
		if head >= 0:
			reach[y - y0] = avail
			hv.pressure[i] = 1
		head -= 1

	var served := 0.0
	var energy := 0.0
	for y in range(y1, y0 - 1, -1):
		var cap := reach[y - y0]
		if cap <= 0.0:
			continue
		var i := hv.idx(x, y, z)
		var room := cap - served
		if room > 0.0:
			var gave := room - _serve(hv, i, room, radius)
			served += gave
			energy += gave * float(y - y0)
		var k := hv.kind[i]
		if df.role[k] == HiveDefs.ROLE_CISTERN:
			var fill := minf(cap - served, df.store[k] - hv.store[i])
			if fill > 0.0:
				hv.store[i] += fill
				served += fill
				energy += fill * float(y - y0)

	# Cisterns feed downhill for free.
	for y in range(y1, y0 - 1, -1):
		var i := hv.idx(x, y, z)
		if df.role[hv.kind[i]] != HiveDefs.ROLE_CISTERN or hv.store[i] <= 0.0:
			continue
		for yy in range(y, y0 - 1, -1):
			hv.store[i] = _serve(hv, hv.idx(x, yy, z), hv.store[i], radius)
			if hv.store[i] <= 0.0:
				break

	for y in range(y0, y1 + 1):
		var cap := reach[y - y0]
		hv.flow_load[hv.idx(x, y, z)] = served / cap if cap > 0.0 else 0.0
	return energy


static func _drain_run(hv: Hive, run: Vector4i, radius: int, pend: PackedFloat32Array, pool: PackedFloat32Array, is_sewage: bool) -> void:
	var df := hv.defs
	var x := run.x
	var z := run.y
	var y0 := run.z
	var y1 := run.w
	var carry := 0.0
	for y in range(y1, y0 - 1, -1):
		var i := hv.idx(x, y, z)
		var cap := df.capacity[hv.kind[i]]
		var ratio := carry / cap
		if carry > cap:
			# More coming down than this section holds: it comes out here.
			pool[i] += carry - cap
			carry = cap
		var room := cap - carry
		if room > 0.0:
			carry += _collect(hv, i, room, radius, pend)
			ratio = maxf(ratio, carry / cap)
		hv.flow_load[i] = ratio

	var bottom := hv.idx(x, y0, z)
	if is_sewage and carry > 0.0:
		carry = _treat(hv, bottom, carry, radius)
	if carry > 0.0:
		if y0 > 0:
			pool[bottom - hv.layer] += carry
		else:
			pool[bottom] += carry


## Reclaimers within `radius` of the outfall treat what they have capacity for. Returns the
## sewage left untreated.
static func _treat(hv: Hive, ci: int, amount: float, radius: int) -> float:
	var df := hv.defs
	var x := hv.cell_x(ci)
	var z := hv.cell_z(ci)
	var base := ci - x - z * hv.w
	for dz in range(-radius, radius + 1):
		var zz := z + dz
		if zz < 0 or zz >= hv.d:
			continue
		for dx in range(-radius, radius + 1):
			var xx := x + dx
			if xx < 0 or xx >= hv.w:
				continue
			var j := base + zz * hv.w + xx
			var k := hv.kind[j]
			if k == 0 or df.role[k] != HiveDefs.ROLE_RECLAIMER:
				continue
			var t := minf(amount, df.capacity[k] - hv.rc_used[j])
			if t <= 0.0:
				continue
			hv.rc_used[j] += t
			hv.reclaim_out[j] += t * df.yield_[k]
			hv.removed += t
			amount -= t
			if amount <= 0.0:
				return 0.0
	return amount
