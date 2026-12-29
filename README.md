# GTNH OC Balancer

**Spread incoming items across GregTech Input Buses and move waiting items out of overloaded machines.** One OpenOS computer runs the pool. Add a Transposer branch to join automatically. No Adapter or UUID pairing required.

[Русская инструкция](README.ru.md) · [Wiring and troubleshooting](docs/setup.md) · [Three Lua files](balancer15/) · [Report a bug](https://github.com/Hell077/gtnh-oc-balancer/issues/new?template=bug.md)

![Four queues before and after a redistribution, with physical wiring for both nodes](docs/wiring.svg)

A round-robin distributor can leave items waiting in one bus while others empty. This script also checks the existing queues. With four stationary buses holding **0 / 0 / 0 / 64**, it extracts 48 items once and sends 16 to each of the three receivers. Four successful transfer calls suffice for a single stack. Five new items split **2 / 1 / 1 / 1**.

**Status** · Community project for GT New Horizons 2.9.3. The earlier v1.7 was exercised in-game on four Electric Blast Furnaces. This 1.7.1 build primes every newly discovered worker before dispatch and checks pending shared slots. Tested with simulated devices. Vacuum Freezer is a suggested second pool, pending in-game verification.

## Before you build

Use a dedicated pool of machines that can each process **one input item independently**. Match circuit settings, voltage, heat and available fluids. The scheduler measures queue depth. An empty bus can belong to a running furnace.

- Multi-ingredient recipes and recipes consuming several units per operation can split incorrectly. Supply fluids and collect outputs separately.
- Keep tools, molds, catalysts and physical circuits out of the feed. Only redistribution skips the specific item ID `gregtech:gt.integrated_circuit`. Zero-size ghost stacks are ignored. Slot checks compare name, damage and label, not full NBT.
- Reserve the entire EnderStorage channel. Shared slot 1 is the staging slot. Other writers, incorrect frequencies or simultaneous changes may stop the script or move the wrong items. Inspect before restarting.

## Build the pool

For N machines use **N + 1 Transposers**, **N + 1 Ender Chests** from EnderStorage, a Diamond Chest from Iron Chests, N Input Buses and one powered OpenOS computer with a screen, keyboard, GPU and writable disk. Check the component budget and keep the chunks loaded.

| Relative to each Transposer | Up (1) | West (4) | South (3) |
|---|---|---|---|
| One master | Diamond Chest | Ender Chest | free |
| Each worker | free | Input Bus | Ender Chest |

Use F3 world directions. Place each inventory flush against its Transposer. Run OC Cable from one computer to every Transposer on any free face. Use one unused frequency and owner across all Ender Chests in the pool. Confirm a test item is visible everywhere and remove it. Feed the Diamond Chest manually or from an ME Interface.

For a Vacuum Freezer line, repeat with a **different channel, computer and OC network**. See the [two-pool flow diagram and side checks](docs/setup.md).

## Install on OpenOS

Stop the old process with Ctrl+C and back up existing files first. The directory name is retained for existing installations. Run one command at a time on a fresh install with an Internet Card and permitted access to raw.githubusercontent.com.

```sh
mkdir /home/balancer15
cd /home/balancer15
wget https://raw.githubusercontent.com/Hell077/gtnh-oc-balancer/main/balancer15/hardware.lua hardware.lua
wget https://raw.githubusercontent.com/Hell077/gtnh-oc-balancer/main/balancer15/dashboard.lua dashboard.lua
wget https://raw.githubusercontent.com/Hell077/gtnh-oc-balancer/main/balancer15/main.lua main.lua
lua /home/balancer15/main.lua
```

**Offline installation** · Copy [hardware.lua](balancer15/hardware.lua), [dashboard.lua](balancer15/dashboard.lua) and [main.lua](balancer15/main.lua) into /home/balancer15 using a Floppy Disk or the OpenOS editor. For example, run `edit /home/balancer15/main.lua`, paste the raw file, save with Ctrl+S and close with Ctrl+W. Repeat for all three files. No Internet Card is needed afterwards.

## Verify before connecting AE2

1. Pause consumption and external input. Leave inventory access enabled. Start with empty queues and both central chests empty. Check for one master and four workers.
2. Place 64 Oak Wood in one Input Bus. Wait for polling and redistribution. Expect 16 per bus, **Stolen +48** and **Steals +3**. Remove the test items.
3. Drop five items in the Diamond Chest. Expect a 2 / 1 / 1 / 1 split. Clear test items before enabling production.

## Scheduling and verification

Incoming batches raise the shortest queues first. A rotating poll refreshes cached counts. When both central buffers are empty, the planner computes global targets, assigns remainders to larger queues first and transfers excess through the shared slot. Default spread threshold is four items. Capacity, the 64-call budget, refused transfers and ongoing consumption may require more passes. Set `rebalance=false` in main.lua to disable reverse transfers.

Run `lua tests/run.lua` or `texlua tests/run.lua` from the repository root on a development computer. The [simulation](tests/run.lua) covers startup, both slot bases, sparse arrays, redistribution, circuit exclusion, partial and blocked transfers, queue limits, duplicate masters and hot plug. It cannot measure server TPS or verify mod-specific sided access.

Feedback from larger pools is welcome. Include the pack version, bus type, machine count, before/after queues and any log excerpt. This is an independent player project.
