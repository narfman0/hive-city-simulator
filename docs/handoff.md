# Handoff

State on 2026-12-01: milestone 0 (the spike) is built and passes its checks. Nobody has
played it by hand yet. That is the next thing, and it is the owner's call: milestone 0 is the
gate in `docs/plan.md`.

## What is there

**Sim (`core/`).** A 24 x 24 footprint, up to 12 decks, 8 m cells.

- Loose filth: effluent, refuse and smog that fall through voids, pool, seep, slump, rot and
  vent. Cells soak up grime, which never washes off.
- Water trunks: pump lift (4 decks), relay pumps, cisterns that feed downhill for free, top
  decks served first.
- Drop stacks and chutes: flow adds up going down and bursts out where a section is too
  narrow; reclaimers at the foot turn sewage into water.
- Structure: column load paths summed top-down, transfer penalty, corrosion from grime,
  column failure, slabs and buildings falling as rubble, cascades.
- `HiveScenario.starter(seed)`: a sump and five built decks with an open shaft, three water
  trunks, two stacks, one chute, one reclaimer, about 1,440 buildings. Deliberately
  under-plumbed, and one top-deck column is too light.

**View and game (`view/`, `game/`).** Deck camera (decks above the focus hidden, open shafts
look down into the lower hive), outside view, grime drawn from per-deck state textures,
lamps, haze sheets, a sump surface that rises, overlays for stench, water, sewage and
structure, build tools for floor and every building kind, bulldoze, a HUD.

**Art.** 29 Synty models from five packs (SciFi City, SciFi Worlds, Apocalypse, Cyber City,
Construction), listed in `data/kit.json`, fetched from the asset server, never committed.
Cooked glTFs from the server import into Godot as they are, textures included; the fetch
script applies the same three material patches skirmish uses.

## How it was checked

- `tools/check.sh`: 124 sim checks in 5 files (`ALL PASS`) and a headless smoke of the real
  game scene (`SMOKE OK`), no script errors. The smoke drives every overlay, deck changes
  and the outside view, builds a new deck with the player's tools (column, floor, hab), then
  bulldozes the column and confirms the floor falls and the view follows.
- `tools/report.gd`: the starter hive for 2,400 ticks. Books balance (made minus removed
  equals what is lying about, off by 0.0002%). Grime by deck, top to sump: 30, 44, 47, 52,
  52, 73%. Column load: 7..76% on deck 4 (the light one is the 76), 55..82% at the base.
  Water reaches 14% of the top deck, 39% of deck 4 and none of deck 2: the top drinks first.
- `tools/shots.sh`: twelve pictures rendered on the CPU and looked at. They show the stacked
  hab blocks, trunks, heaps, muck on unserved floor, rust on the old low deck, the lower
  hive through the shaft, the sump lake, the four overlays, and the no-art fallback.

## What was not checked

- **Playing it.** This host has no display. Camera feel, mouse picking, drag-painting, the
  HUD buttons under a real pointer and frame rate on a GPU are all unverified. The smoke
  calls the tool functions directly; it does not send input events.
- **Frame rate.** Only the CPU renderer was measured: 20 to 60 s a frame at 1280 x 720, on a
  machine with a load average of 50 to 80. It says nothing about a GPU.
- **16x speed.** A tick took 15 to 25 ms under that load. The game runs at most 4 ticks a
  frame, so 16x will fall behind before 4x does.

## Questions for the owner after playing

1. Does the deck camera feel right? Is stepping decks with the ones above hidden a good way
   to see inside, or does it need a cutaway, ghosted upper decks, or something else?
2. Is watching it rot interesting with no goals at all?
3. Scale: 8 m cells, 10 m decks, one building per cell. Too coarse, too fine?
4. Does the Synty look carry the grime, or does it need custom pieces sooner than planned?

## Known gaps and placeholders

- People, jobs and goods are counters with no behaviour: nobody moves in, leaves, starves
  or riots. There is no money and no tithe. (Milestone 1.)
- The sump only ever fills. Reclaimers are its sole drain, and a flooded sump does nothing
  to the sim. The lake's height in the view is a picture of the amount
  (`HiveView.SUMP_PER_METRE`), not a simulated level.
- No power, heat, air supply, lifts or vermin.
- Water a reclaimer makes beyond what its neighbours need is thrown away.
- Demolishing a column drops what it held on the next tick, with no warning to the player.
- The stench overlay is close to one colour across a deck by tick 1,200: loose filth evens
  out within a deck, so the overlay tells decks apart better than quarters.
- Nothing on the starter's upper decks is near structural failure, so the structure overlay
  is almost all green there; the light column reads orange.
- The outside skin is a plain wall per deck. No roof, no windows.
- No sound, no saving.
- `AGENTS.md` does not exist: the write needed an approval that timed out. Its content
  (layer rules, commands, machine notes) is in `README.md` for now.

## Decisions made while building, open to change

- Water priority is top deck first. It fits the theme and makes the low decks dry; it could
  become a policy the player sets.
- Tests derive their expected numbers from `data/*.json`, so the data can be retuned freely.
- The starter stays standing if left alone for at least 4,800 ticks; the weak column is
  there so a careless extra deck brings a corner down.

## Next (milestone 1, in order)

1. Play milestone 0 and settle the four questions above.
2. Start small: a new-game scenario of one deck above the sump, built by hand.
3. People with needs: move in when there is water and work, leave or die when there is not.
4. Money: build costs, upkeep, income from goods. Then the tithe, with win and lose.
5. Give the sump a level with consequences, and a pump or outfall to fight it.
6. A warning before a demolition or a new deck overloads something.
