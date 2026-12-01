# Architecture

Three layers. Each may use the ones above it in this list and nothing below.

| Layer | Dir | Rule |
|---|---|---|
| Sim | `core/` | `RefCounted` only, deterministic, headless. No nodes, no rendering, no global RNG. |
| View | `view/` | Draws a `Hive`. Reads the sim, never writes it. |
| Game | `game/` | Input, tools, HUD. The only layer that calls the sim's build functions for the player. |

`data/` holds tuning (`buildings.json`, `sim.json`) and the look (`kit.json`). `tests/` and
`tools/` are headless scripts.

## The sim

`Hive` (`core/hive.gd`) is a `w x d` footprint stacked `h` decks high. State is flat packed
arrays indexed `(y * d + z) * w + x`. Deck 0 is the sump: bedrock, always floored, always
supported. A cell above it either has a slab or is a void.

One building fills one cell. Kinds and their numbers are in `data/buildings.json`;
`HiveDefs` mirrors them into packed arrays indexed by kind id.

One tick (`Hive.step`), in order:

1. **`HiveNetworks`** (contained flows). Water goes up trunks: a run must start with a pump
   on the sump deck; a pump lifts `lift` decks; a pump inside that reach relays; the top
   decks are served first; cisterns fill from spare flow and feed downhill for free. Then
   every building makes sewage, refuse and smog. Sewage and refuse enter a drop stack or
   chute within `service_radius`; flow adds up going down; where it exceeds a section's
   capacity the excess bursts out on that deck; the foot of the run is the outfall, where
   reclaimers in reach treat what they can and the rest is dumped on the deck below.
   Whatever finds no trunk lands, loose, where it was made.
2. **`HiveFlows`** (loose filth). Effluent and refuse fall through voids. On a floor,
   effluent levels out and seeps slowly through (faster through a grimy floor); refuse piles,
   slumps when too steep and rots into effluent and smog; smog spreads, sinks and vents
   through the outer skin (not from the sump deck). Cells soak up grime from what stands on
   them. Grime never washes off.
3. **`HiveStructure`** (every `struct_every` ticks, or at once after a change). Each slab
   leans on its nearest columns on the deck below, within `span`. Loads sum from the top deck
   down. A column directly on another passes its load straight down; one resting on a slab
   passes it through the slab with `transfer_penalty`. Grime cuts capacity by up to
   `corrosion`. A column over capacity for `fail_passes` passes fails; slabs with nothing
   under them fall, with whatever stood on them, as rubble.

The books: `produced - removed == filth_total()` at all times (rubble counts as produced,
treated sewage and vented smog as removed). `state_hash()` fingerprints the state; the same
seed and the same calls give the same hash.

`hive.changed` lists cells whose slab or building changed, for the view to drain.
`hive.events` is the log of failures.

## The view

`HiveView` keeps one node per deck. Each deck owns two textures with one texel per cell:

- `state` (RGBAF): grime, effluent, refuse, smog, copied from the sim each tick.
- `overlay` (RGBA8): the colour of the active overlay.

Every material on a deck (floor slabs, buildings, walls, refuse heaps, haze sheets) samples
those by world position. So grime is not an asset or a per-object flag: a building in a
filthy quarter rots because the texel under it says so. Adding a new thing that should get
dirty means giving it the building shader.

Interior view shows the focus deck and all decks below it (open shafts look down into the
lower hive). Outside view shows the whole stack with its skin. Hidden decks are not synced.

Models come from `data/kit.json` through `HiveKit`, which fits each into its cell (`box`) or
stretches it floor to ceiling (`tall`, for trunks and columns). With no models present every
kind is a coloured box and heaps are blobs; the game must always run that way.

## Costs measured (see docs/handoff.md for when and how)

The sim is GDScript over packed arrays. Only decks up to the highest slab (or highest loose
filth) are visited. If it becomes the bottleneck, `HiveFlows.step` is the loop to move to a
GDExtension or a compute shader; its rules are local and already double-buffered.
