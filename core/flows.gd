class_name HiveFlows
extends RefCounted
## Uncontained filth: whatever is loose in a cell rather than inside a pipe. Three fields,
## each moved by a few local rules, all computed into delta arrays so the result does not
## depend on the order cells are visited.
##
##   effluent  falls through voids, spreads level across a floor, seeps slowly through it
##   refuse    falls through voids, piles up, slumps when a pile is too steep, rots
##   smog      spreads, sinks (fast through voids, slowly through floors), vents at the skin
##
## Nothing is created here except by rot converting refuse into effluent and smog, and
## nothing leaves except smog through the outer skin (counted in hive.removed).

const EPS := 0.00001


static func step(hv: Hive) -> void:
	var w := hv.w
	var d := hv.d
	var h := hv.h
	var layer := hv.layer
	var c := hv.cfg
	var spill: float = c["effluent_spill"]
	var spread: float = c["effluent_spread"]
	var seep: float = c["effluent_seep"]
	var hold: float = c["refuse_hold"]
	var repose: float = c["refuse_repose"]
	var topple: float = c["refuse_topple"]
	var rot_rate: float = c["refuse_rot"]
	var s_spread: float = c["smog_spread"]
	var s_open: float = c["smog_sink_open"]
	var s_slab: float = c["smog_sink_slab"]
	var s_vent: float = c["smog_vent"]
	var g_rate: float = c["grime_rate"]
	var g_r: float = c["grime_refuse"]
	var g_e: float = c["grime_effluent"]
	var g_s: float = c["grime_smog"]
	var g_half: float = c["grime_half"]

	var slab := hv.slab
	var eff := hv.effluent
	var refu := hv.refuse
	var smog := hv.smog
	var grime := hv.grime
	var de := hv.d_eff
	var dr := hv.d_ref
	var ds := hv.d_smog
	de.fill(0.0)
	dr.fill(0.0)
	ds.fill(0.0)
	var vented := 0.0

	hv.find_top()
	var decks := maxi(hv.top, hv.loose_top) + 1
	var w1 := w - 1
	var d1 := d - 1
	var i := -1
	for y in decks:
		var above := y > 0
		for z in d:
			for x in w:
				i += 1
				var e := eff[i]
				var r := refu[i]
				var s := smog[i]
				var open := above and slab[i] == 0
				if e > EPS or r > EPS or s > EPS:
					if open:
						# Nothing to stand on: liquids and solids drop a deck.
						de[i] -= e
						de[i - layer] += e
						dr[i] -= r
						dr[i - layer] += r
					else:
						if above and e > EPS:
							var sp := e * seep * (0.2 + grime[i])
							de[i - layer] += sp
							de[i] -= sp
						if r > EPS:
							var rot := r * rot_rate
							de[i] += rot * 0.5
							ds[i] += rot * 0.5
							dr[i] -= rot
					if above and s > EPS:
						var out := s * (s_open if open else s_slab)
						ds[i - layer] += out
						# The outer skin: only smog gets out, and not from the sump deck.
						var sides := int(x == 0) + int(x == w1) + int(z == 0) + int(z == d1)
						if sides > 0:
							var v := s * s_vent * float(sides)
							out += v
							vented += v
						ds[i] -= out
				# Sideways, once per shared edge: towards +x, then towards +z.
				for k in 2:
					var j := i + 1
					if k == 0:
						if x == w1:
							continue
					else:
						if z == d1:
							continue
						j = i + w
					var ej := eff[j]
					var rj := refu[j]
					var sj := smog[j]
					if e <= EPS and r <= EPS and s <= EPS and ej <= EPS and rj <= EPS and sj <= EPS:
						continue
					var j_open := above and slab[j] == 0
					if not open:
						if not j_open:
							# Floor to floor: effluent levels out, refuse slumps if too steep.
							var f := (e - ej) * spread
							de[j] += f
							de[i] -= f
							var diff := r - rj
							if diff > repose:
								var f2 := (diff - repose) * topple
								dr[j] += f2
								dr[i] -= f2
							elif diff < -repose:
								var f2b := (diff + repose) * topple
								dr[j] += f2b
								dr[i] -= f2b
						else:
							# Over the edge into a void.
							var f4 := e * spill
							de[j] += f4
							de[i] -= f4
							if r > hold:
								var f5 := (r - hold) * topple
								dr[j] += f5
								dr[i] -= f5
					elif not j_open:
						var f6 := ej * spill
						de[i] += f6
						de[j] -= f6
						if rj > hold:
							var f7 := (rj - hold) * topple
							dr[i] += f7
							dr[j] -= f7
					var f3 := (s - sj) * s_spread
					ds[j] += f3
					ds[i] -= f3

	var highest := 0
	for j in decks * layer:
		var e2 := maxf(0.0, eff[j] + de[j])
		var r2 := maxf(0.0, refu[j] + dr[j])
		var s2 := maxf(0.0, smog[j] + ds[j])
		eff[j] = e2
		refu[j] = r2
		smog[j] = s2
		if e2 > EPS or r2 > EPS or s2 > EPS:
			highest = j
		if slab[j] == 1:
			var g := grime[j]
			if g < 1.0:
				var dirt := r2 * g_r + e2 * g_e + s2 * g_s
				if dirt > 0.0:
					grime[j] = minf(1.0, g + (1.0 - g) * g_rate * dirt / (dirt + g_half))
	@warning_ignore("integer_division")
	hv.loose_top = highest / layer
	hv.removed += vented
