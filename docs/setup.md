# Wiring a pool

[English quick start](../README.md) · [Русская инструкция](../README.ru.md)

![Physical placement, master side view and worker top view](wiring.svg)

## Shopping list

| Part | N machines | Four machines |
|---|---:|---:|
| Powered OpenOS computer with GPU, Screen, Keyboard and writable HDD | 1 | 1 |
| Transposer | N + 1 | 5 |
| Ender Chest from EnderStorage | N + 1 | 5 |
| Diamond Chest from Iron Chests | 1 | 1 |
| GregTech Input Bus, one per machine | N | 4 |
| OC Cable | route as needed | route as needed |
| ME Interface or manual feed | optional | optional |

Start with a working OpenOS computer. A Tier 3 CPU and an 80×25 or larger display are convenient. The component limit depends on hardware and pack settings. If the computer fails to boot after adding a branch, disconnect that branch and check component capacity. No Adapter, network card or Internet Card is required at runtime.

## Place blocks

Use world directions from F3. Each inventory touches the Transposer directly. Relative to the Transposer at (0,0,0), the offsets below are (X,Y,Z). The viewing direction of the player does not change the side numbers.

| Node | Up (1) (0,+1,0) | West (4) (−1,0,0) | South (3) (0,0,+1) | East (5) (+1,0,0) |
|---|---|---|---|---|
| Master | Diamond Chest | Ender Chest | free | OC Cable |
| Worker | free | Input Bus | Ender Chest | OC Cable |

1. Connect the computer, Screen, Keyboard and power. Connect the master and every worker with OC Cable on any free side. Keep all chunks loaded.
2. Point ME Interface outputs at the Diamond Chest. Pause the feed for commissioning.
3. Set the master and all worker Ender Chests to one unused frequency and owner. Test with a single item before starting the program. It should appear in every chest. Remove it. Empty all Input Buses of unrelated ingredients.
4. Each worker sits immediately east of its Input Bus. Make the bus accessible for insertion and extraction on that side. Check covers and filters. Configure the same circuit, heat, power, fluid availability and recipes across the entire pool.
5. Collect products independently from Output Buses. This program only handles inputs.

## Two production lines

```mermaid
flowchart TD
  A[ME Interface] --> B[Diamond Chest]
  B --> C[EBF master]
  C --> D[Red Red Red]
  D <--> E[Worker 1 and EBF input]
  D <--> F[Worker 2 and EBF input]
  E --> G[Hot ingot output collection]
  F --> G
  G --> H[Separate freezer Diamond Chest]
  H --> I[Freezer master]
  I --> J[Blue Blue Blue]
  J <--> K[Worker 1 and freezer input]
  J <--> L[Worker 2 and freezer input]
```

This diagram shows item flow. Use two independent OC networks and two computers. Supply your own filtered transport for hot ingots between lines. Never share the EnderStorage frequency with another consumer. Colors are examples. The freezer layout is a proposed use for compatible one-item recipes and needs testing in your world.

## Diagnose before enabling AE2

In the OpenOS shell run `lua`, then paste these lines separately. This only reads inventory names.

```lua
c = require("component")
for id in c.list("transposer",true) do local p=c.proxy(id) for _,i in ipairs({1,3,4}) do local ok,n=pcall(p.getInventoryName,i) print(id:sub(1,8),i,ok and n or "-") end end
```

| Symptom | Check |
|---|---|
| MISSING / MULTIPLE | Exactly one master must report tile.IronChest above and tile.enderchest west. |
| Missing worker | Look for tile.enderchest south and gt.blockmachines west. Many GT blocks share that name. Check the physical block. |
| EMPTY while smelting | Input Bus contents are waiting items. The controller may already be processing a recipe. |
| BLOCKED | Check space, sided access, filters and the configured queue cap. A later poll clears the temporary block. |
| No redistribution | Empty both central buffers. Default spread must be at least four. Wait for polling and cooldown. Check extraction. |
| Shared slot changed | Stop all writers. Inspect both channels and slot 1 before restart. Restore stranded items manually if channels differ. Transfers are sequential and have no rollback. |
| High Reads | Sparse bulk results trigger exact per-slot reads. Compare a sustained batch with idle cycles separately. |

## Settings and counters

Edit C at the top of main.lua. Defaults are limit 256 per bus, batch 64, maxMoves 64 per cycle, pollBudget 2 workers per regular pass. New workers are primed immediately. scan is 10 seconds plus component events. inputActive and inputIdle are target intervals in seconds. Set rebalance=false for incoming distribution only. To minimize movement, increase rebalanceMinDelta or rebalanceCooldown. The cache can lag while machines consume items.

Delivered and Items/s count ordinary deliveries, including retries from shared storage. Stolen counts items delivered during redistribution. Steals counts successful receiver calls. Sent includes both paths. Took and Gave count redistribution receipts and extractions. Reads counts inventory read operations, not every OC call. Cycle excludes discovery, display and sleep. Statistics reset on restart. Logs rotate at about 128 KiB in /home/balancer15/balancer.log.
