# Hive City Simulator: plan

A vertical city builder. You rule a hive: one enormous stacked city that grows upward on its
own ruins. Working title; the setting and every name in it are original.

## The idea

Gravity is the class system. Clean air, water, power and money get pumped up. Everything
else falls: trash, sewage, smog, corpses, the unemployed. Filth and crime are not meters to
minimise as in a flat city builder; they are ecosystems the ruler manages and exploits.

You owe an escalating off-world tithe. You lose if you miss it, if the spire revolts, or if
the structure comes down.

## Pillars

1. **Everything flows down.** Each cell tracks refuse, effluent and smog (later heat and
   vermin). Waste moves by gravity through shafts, pipes and cracks until it pools in the
   sump.
2. **You build on your own ruins.** The hive only grows upward. The tidy districts of hour
   one are the buried, rotting underhive of hour ten.
3. **You do not control the gangs; you bargain with them.** They emerge where deprivation is
   high and enforcement thin, hold territory, run rackets and fight visible turf wars.
4. **Grime is rendered state.** Rust, stains, drips, heaps and haze are drawn from the sim's
   numbers. A district's look is its history.
5. **Degrees of separation.** You start on one deck above the sump, seeing everything
   first-hand. As the hive rises you rule through appointees. The camera always tells the
   truth; the numbers, which come from your agents, may not.

## The one rule for vertical systems

Going down is free, going up costs, and everything that travels vertically takes floor space
on every deck it passes through. Lower decks carry the trunks and columns for everything
above them, so they turn into cramped pipe-mazes without any scripting.

| System | Rule | The trade-off |
|---|---|---|
| Water | Pumps have a maximum lift; cost is volume times height. Past the limit: a relay pump. | One trunk is cheap and a single point of failure. Cisterns buffer and feed downhill free, but are heavy. |
| Sewage | Drop stacks are free to run but have a capacity, and flow adds up on the way down. | Stacks must widen as they descend or the lowest decks back up first. |
| Treatment | A reclamation plant turns sewage into water where it stands. | Treat locally (space, power, less pumping) or dump in the sump (cheap, until it rises). |
| Refuse | Chutes drop it; then burn, bury or recycle. | Burning gives power and smog, dumping feeds vermin and scavengers, recycling feeds factories. |
| Air and heat | Smog sinks, heat rises, clean air comes in through the skin. | Skin frontage is prime real estate; the deep core needs ducting. |
| Lifts | Shafts are the vertical roads, with capacity and travel time. | Vertical commutes are the traffic problem. |
| Structure | Every deck's weight must reach bedrock through continuous columns. Load adds up downward; a broken load path costs a transfer penalty; grime corrodes. | Heavy industry sinks, light rich districts rise, and the columns under your palace stand in territory you no longer control. |

The player designs trunks only (risers, stacks, chutes, columns, pumps, cisterns). The last
stretch of pipe within a district is automatic, by reach.

## Later systems

- **Population** as cohorts per hab block, with a few visible walkers. Needs: food, water,
  air, work, safety, distraction.
- **Economy:** scrap and ore feed factories, which feed the tithe. A black market runs
  alongside and takes a skim.
- **Gangs:** territory on a sector graph, rackets (protection, narcotics, fight pits, scrap).
  Levers: enforcers, patronage, purges, welding a sector shut, and a per-sector tolerance
  setting (crack down, police, look away, sanction). Turf wars resolve per sector and play
  out as staged vignettes, not per-fighter combat.
- **Agents and delegation:** wardens, magistrates and overseers with loyalty, greed and
  competence. Reports for delegated sectors arrive late or wrong; informants, inspections
  and audits buy accuracy back. Decisions coarsen as you rise: buildings early, policy and
  budgets later.
- **Crises:** plague, fires, brownout cascades, sump floods, vermin swarms, cult uprisings,
  tithe audits, noble intrigue.
- **Bribes (last):** gang offers to you, agents on the take, a personal purse beside the
  treasury, exposure, deliberately falsified reports. They slot onto sector tolerance and
  agent stats, which exist by then.

## Progression

| Stage | Where you are | What you know |
|---|---|---|
| Settlement | One deck, just above the sump | Everything, first-hand |
| Township | A few decks, first wardens | Accurate, but you start delegating |
| Hive | Districts run by appointees | Reports arrive late and rounded |
| Spire | You live at the top | The underhive is rumour |

## Presentation

Full 3D, low poly, Synty packs. A city-builder camera that orbits the focus deck, with the
decks above hidden; page up and down steps between decks; an outside view shows the whole
stack. Each system has one overlay.

## Milestones

| # | Build | Done when |
|---|---|---|
| 0 | Spike: Synty import, deck camera, falling filth in 3D, grime shader; one pump, one drop stack, one column line | Watching it rot is interesting on its own, and the deck camera feels right |
| 1 | Core loop on one deck: people, jobs, money, tithe | You can win and lose a 30-minute game |
| 2 | Many decks, building over old ones, decay, lifts | An underhive forms without being scripted |
| 3 | Gangs: emergence, territory, rackets, turf wars, sector tolerance | Ceding a sector is sometimes the right call |
| 4 | Agents and delegation: appointees, late and wrong reports | Checking in person is worth the trip |
| 5 | Crises and class tension | Runs diverge and failures cascade |
| 6 | Presentation, onboarding, content and balance | A stranger can play without help |
| 7 | Bribes | Taking the money is tempting and costs something |

Milestone 0 is the gate. See `docs/handoff.md` for where it stands.

## Risks

- **Seeing inside a stacked 3D city** is the hardest design problem. If the deck camera does
  not feel good, nothing else matters.
- **Unreliable reports can feel like bugs.** Reports need a visible age and source, and the
  player needs a way to catch a lying agent.
- **A plumbing game by accident.** Trunks only, one overlay per system, delegation later.
- **Tone.** Unrelenting misery is tiring; dark satire keeps it playable.
- **Gang AI scope.** Territory and rackets on a graph; fighter tactics are another game.
- **Kit limits.** Where the Synty packs lack a piece (shafts, sump, trunk sections) it is
  custom modelling.
- **Name.** "Hive city" reads as Games Workshop's. Check the title before any public release.
