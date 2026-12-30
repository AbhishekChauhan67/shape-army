extends Node
## Headless numbers. Run through tools/godot.sh, for example:
##   tools/godot.sh 60 --headless res://tests/benchmark.tscn -- perf
##   tools/godot.sh 60 --headless res://tests/benchmark.tscn -- matchups infantry spearman
## `perf` should run alone; `matchups` can run one process per few classes.

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("matchups"):
		matchups(args.slice(1) if args.size() > 1 else PackedStringArray(UnitFactory.ids()))
	else:
		perf()
	get_tree().quit()


func perf() -> void:
	print("Simulation cost in ms per tick (budget at 1x speed: 33 ms, at 3x: 11 ms)")
	for n in [100, 300, 500, 800]:
		var sim := BattleSim.new(1)
		var rng := RandomNumberGenerator.new()
		for team in 2:
			EnemyController.deploy(sim, team, EnemyStrategy.compose_count(n / 2, "hard", rng), "hard", "march")
		sim.record_events = true
		sim.start()
		var times: Array[float] = []
		var began := Time.get_ticks_msec()
		while sim.winner == -1 and Time.get_ticks_msec() - began < 6000:
			var t := Time.get_ticks_usec()
			sim.step()
			times.append((Time.get_ticks_usec() - t) / 1000.0)
			sim.events.clear()
		times.sort()
		var sum := 0.0
		for t in times:
			sum += t
		print("%d units: avg %.2f  p95 %.2f  max %.2f   (%.0fs battle, winner %d, left %s)" % [n, sum / times.size(), times[int(times.size() * .95)], times[-1], sim.time, sim.winner, sim.alive])
		sim.dispose()


## Average margin of each row class against every other, 600 gold a side.
## +60 means the row class wins with 60% of its army's health left.
func matchups(rows: PackedStringArray) -> void:
	for a in rows:
		var row := "%-13s" % a
		for b in UnitFactory.ids():
			var margin := 0.0
			for s in 2 if a != b else 0:
				var sim := BattleSim.new(s)
				var army := func(id): return {id: int(600.0 / UnitFactory.get_data(id).cost)}
				EnemyController.deploy(sim, s % 2, army.call(a), "normal", "march")
				EnemyController.deploy(sim, 1 - s % 2, army.call(b), "normal", "march")
				sim.start()
				while sim.winner == -1 and sim.time < 150:
					sim.step()
				var hp := [0.0, 0.0]
				var top := [0.0, 0.0]
				for u in sim.units:
					hp[u.team] += u.hp
					top[u.team] += u.max_hp
				margin += hp[s % 2] / top[s % 2] - hp[1 - s % 2] / top[1 - s % 2]
				sim.dispose()
			row += " %s:%4s" % [b.left(4), "--" if a == b else "%+d" % int(margin * 50)]
		print(row)
