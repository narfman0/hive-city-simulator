# Hive City Simulator

A vertical city builder. You rule a hive: a stacked city where filth falls and everything
else has to be pumped up. Godot 4.7.1, GDScript.

- `docs/plan.md`: the design and the milestones.
- `docs/architecture.md`: how the code is laid out and what each layer may do.
- `docs/handoff.md`: where the work stands and what is next.

## Running it

```
tools/fetch_assets.sh          # the owner's Synty models, from his asset server (optional)
godot --headless --import      # after fetching, and after adding any class_name
godot                          # play (needs a display)
```

Without the models every building is a coloured box; the game runs either way.

Controls: WASD pan, Q/E turn, R/F tilt, wheel zoom, middle-drag orbit, right-drag pan,
PgUp/PgDn change deck, Tab outside view, Space pause, 1-5 overlays, Esc drop the tool.

## Checking it

```
tools/check.sh                                   # sim tests + headless smoke: CHECK PASS
godot --headless -s res://tools/report.gd        # what the sim says, deck by deck
tools/shots.sh                                   # pictures into shots/, rendered on the CPU
```

## Ground rules

- `core/` is the simulation: `RefCounted` only, deterministic, headless. It never touches
  `view/` or `game/`. `view/` reads the sim and never writes it.
- Every sim rule has checks in `tests/`. Expected numbers there are derived from `data/*.json`
  so retuning does not break them.
- Tuning lives in `data/`, not in code.
- Art is never committed: the Synty models are licensed to the owner, not the public.
  The MIT licence below covers the code, not those models.
- The setting is original. No Games Workshop names, factions or text.

## Licence

MIT: see `LICENSE`.
