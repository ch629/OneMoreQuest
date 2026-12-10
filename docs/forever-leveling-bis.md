# Forever Leveling BiS integration

## API and behavior

The verified official ForeverLevelingBiS v1.14.0 package exposes API version 5; its published API documents version 4
and later as compatible. `GetGain(link, line)` compares the reward link against configured gear (equipped,
best carried, or equipment set), returning a raw score difference or nil and a loading flag, **not a percentage**.
The integration passes no carried-item options and uses `UPGRADE_GAIN`. `GetSpecLines()` supplies main and off-spec
lines; `OnChanged` reports equipment, level, spec and weight changes.
Off-spec reward tooltips use the provider's formatted line label when available, with a generic fallback.

The optional integration evaluates quests in the log, available quest rows and rewards, and the final chain prize.
It respects reward spoilers and its own switch, and ranks choices
separately from guaranteed rewards. Each group prefers main-spec upgrades; otherwise each item uses its largest eligible
gain across off-spec lines. The largest choice gain wins, with the earliest choice breaking ties; a single selectable
upgrade keeps its upgrade mark but has no best marker. An unresolved choice score or slot defers the winner, without
blocking independently settled guaranteed rewards. FLB's quest-specific and off-spec switches are not exposed by its
documented API, so exact parity with those settings is not claimed.

Quest-specific links are preferred. For a quest outside the log, if the game supplies only an item ID, the loaded base
item link is used. This link cannot reveal an unknown random suffix, so its upgrade mark is an estimate and the actual
reward may score differently. Active quests never fall back to a base link.

Missing spec lines, reward slots, IDs or links are unknown, not non-upgrades; incomplete reward lists never become
definitive. Missing items use the deduplicated loader. Settled results are cached per quest; pending snapshots
are kept only for event comparisons, not reused as scores. Quest and item events invalidate affected results. Successful
item arrivals also retry pending scores after FLB handles the event, because comparison gear may have loaded. FLB
callbacks recheck through the guarded provider and redraw only on a displayed change; disabled callbacks are inert.
When spec lines are not ready, a pending snapshot lets a later callback refresh the display.
Pooled reward icons clear upgrade decoration on reuse without disturbing borders, clicks or tooltips.

## Optional real-provider simulator smoke

`sim/scenarios/optional/flb-real.lua` runs the installed ForeverLevelingBiS v1.14.0 (API v5), not a fake provider.
It is outside the top-level scenario directory, so the normal `bun run test` simulator suite does not run it.
Install the official v1.14.0 package as `ForeverLevelingBiS` alongside `QuestieDB` in AddonSim's configured AddOns
folder. Configure a separate AddonSim home with that folder as `addonsRoot` (and the usual working game/interface
setup), then from this repository run:

```sh
ADDONSIM_HOME=/path/to/isolated-addonsim-home bun addonsim test sim/scenarios/optional/flb-real.lua
```

`test` starts a fresh game without using the shared daemon. The scenario fails if the API v5 provider is missing.
It checks real FLB scores and spec icons, OMQ's best-choice label, and recalculation after equipping an item.
Quest 183's two choices are supplied by the scenario through simulated quest reward APIs, and item information,
equipment, events and UI are AddonSim's simulated game APIs. This is not a live-client check or proof that the real
quest has those rewards; exact scores depend on this FLB version and simulator data. Use the game checklist as well.

## Manual game checklist

With and without ForeverLevelingBiS, inspect active and available quests and final chain prizes with guaranteed and choice gear; check main and off-spec
upgrades and their score differences. Change gear, level, spec and weights, wait for uncached items, and switch the
integration off and on, reorder off-spec lines, and test a delayed login/API. Confirm hidden rewards stay hidden,
missing reward data does not choose a winner and opening another quest leaves no stale highlights. Compare available
random-stat rewards with their actual quest-specific links once accepted.
