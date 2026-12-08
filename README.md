# OpenTTD Dynamic Cargo Dispatcher

A standalone OpenTTD **GameScript** that monitors freight cargo ratings at stations and temporarily redirects compatible trains when ratings fall below a configured threshold.

**Status: v0.4.1 experimental.** Not yet verified inside a running OpenTTD game. Use a copy of your save first. The built-in GameScript API allows order changes through `GSCompanyMode`, but cannot guarantee that a train can physically reach a station.

## Defaults

| Option | Value |
|---|---|
| Company | Company ID 0 (first company) |
| Rating threshold | Below 70% |
| Monitoring | Every 7 *calendar* in-game days |
| Maximum range | 250 Manhattan tiles |
| Supported cargo labels | COAL, STEL, GRAI, IORE, WOOD, GOOD, OIL_, LVST |
| Maximum train load for redirection | 50% (configurable 0–100%) |
| Nearest compatible train | Yes |
| Restore original orders | Yes |
| Allow shared orders | Yes |
| Restore shared orders | Yes |
| Detailed diagnostic logging | Yes |

Cargoes can be individually toggled in GameScript settings. Cargo sets using other NewGRF labels are intentionally not matched.

## Safety policy

- **Manages only the configured company.** Check its numerical OpenTTD company ID before enabling it.
- Shared-order trains are eligible by default. The selected train is unshared before editing orders. After removing the temporary stop, it rejoins a surviving original peer only if order destinations and flags match. Conditional-order routes are excluded from shared dispatch. If no safe peer remains, private original orders are retained.
- Redirects empty or partially loaded single-cargo trains at or below the configured load threshold. Fully loaded trains and mixed-cargo consists are excluded. Pickup orders prohibit unloading existing cargo.
- Only selects trains with capacity for the target cargo and at least one existing delivery order for a station accepting that cargo.
- Identifies a real rail platform tile, checks the engine can run with power on its rail type, and honours the distance limit.
- Appends a temporary full-load order and immediately skips to it, retaining the original order list. When cargo increases above the pre-dispatch load, the script skips back to the previous order and removes the temporary order.
- If collection never starts, restores orders after 28 calendar days.
- Saves active dispatch records with the savegame. If the player edits a train's orders while dispatched, the script does **not** blindly remove an unknown order; instead it logs a warning for manual review.
- At most **one new train assignment per 7-day scan** to avoid flooding a station.

**Limitations:** Distance and compatible rail type do not guarantee physical connectivity. Mixed-cargo consists, CargoDist routing, and player edits while a dispatch is active can affect results. An existing delivery station accepting a cargo is not proof that newly collected cargo will be deliverable from the diversion station. A train which can reach the station may remain there if the script is stopped; inspect orders before removing/disabling the GameScript. In timekeeping modes where calendar time is paused or slowed, use of `GSDate` means the scanning interval is also affected. Company ID 0 refers to the first internal company, which may not be the company you intend to manage.

## Upgrade from earlier versions

Old pending assignments are discarded and rescanned. Existing active records are retained. Finish active diversions before upgrading where possible.

## Install

1. Download the ZIP from [GitHub Actions](../../actions/workflows/package.yml) and extract it.
2. Put the **`dynamic_cargo_dispatcher` folder** (containing `info.nut` and `main.nut`) into your OpenTTD `game` directory, typically `Documents/OpenTTD/game`.
3. Start OpenTTD. In **AI/GameScript Settings**, select **Dynamic Cargo Dispatcher** and configure the company ID and settings.
4. Start a **new game** with the script selected. GameScripts generally cannot be added to an existing save through standard gameplay.

This is a GameScript, **not** a NewGRF. Keep your existing Maglev and road vehicle NewGRFs enabled separately.

## v0.4.1 hotfix

Uses direct string concatenation instead of format() or a variadic formatter. Internal GameScript version 5. Runtime validation is still required.

## Diagnostics

The debug window logs scan counts, target station names and ratings, eligible train counts, rejection counts by reason, and shared-order separation/restoration. Disable detailed logging for large fleets if necessary.

## Development

All script sources are in `dynamic_cargo_dispatcher/`. The GitHub workflow packages a ZIP preserving the directory hierarchy and runs basic static source checks, but does not simulate OpenTTD.

API docs: https://docs.openttd.org/gs-api/

## Licence

MIT.

## v0.4.1 safety hotfix

Diagnostic-only mode defaults to on and makes no order changes. CopyOrders replaces destructive UnshareOrders. Original order destinations and flags are checked; failed or legacy dispatch records are quarantined when active mode resumes. Previously deleted orders cannot be automatically recovered. Restore a pre-dispatch save. Runtime testing remains required.

## v0.4.1 pickup hotfix

Temporary pickups use load-if-possible, non-stop and no-unload instead of full-load, avoiding the engine restriction on full-load orders with unbunching routes. Logs include tile, order count and flags. Failed insertions quarantine the vehicle. The exact cause of ERR_UNKNOWN is not established. Diagnostic-only mode remains the default.

## v0.4.1 logging

Train names and internal IDs, station names, cargo names, load/capacity and net load change are logged. Net load change is an observed difference, not a guaranteed measurement of cargo collected at the target. Dispatch rules are unchanged.

## v0.4.1 cargo backlog dispatch

Internal version 9. Trigger modes: 0 rating only, 1 waiting only (default), 2 either, 3 both. All eight cargo thresholds default to 2040 units, inclusive, independently configurable. All modes prioritize largest waiting backlog, then lowest rating. Active station/cargo pairs cannot receive duplicate dispatches. Existing one-attempt-per-scan policy and diagnostic-only default remain. Waiting quantities are station totals, not destination-specific CargoDist quantities. Existing saves may retain prior settings. Runtime testing required.

## v0.4.1 route safety

Internal version 10. Original-station restriction and 90-calendar-day failed train/station/cargo cooldown default on. Restriction is checked during selection and immediately before dispatch. Existing active diversions outside their saved original orders are restored in live mode. Diagnostic-only mode still suspends all order changes. OpenTTD 15.2 exposes vehicle-lost events only to AI, not GameScripts; recovery uses the existing 28-day timeout and original-route validation, not direct lost detection. Original orders do not prove physical connectivity. Quarantine remains for unsafe rollback. Cooldowns persist in saves. Runtime testing required.

## v0.5.0 intelligent pickup skipping

Version 11. Defaults: enabled, minimum 3 incoming shared-order trains, 20% capacity buffer, daily scan, 250 Manhattan tiles. Conservative single-cargo classification rejects accepting stations, transfer/unload/no-load/pass-through orders, conditional/refit schedules, non-station next orders, stopped/loading/broken trains and active/quarantined trains. Only same current order position, station and cargo within a shared group count. One farthest train per group per scan can skip to the immediate next station order after rechecking retained capacity. Seven-day per-train skip/redispatch cooldown persists in saves. Dry run logs without changes. Distance and spare capacity are estimates, not route or arrival guarantees; CargoDist allocations and future production are not predicted. Static checks only; runtime testing required.
