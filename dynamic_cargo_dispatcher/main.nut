// Dynamic Cargo Dispatcher v0.1.0
// Intended for OpenTTD 15+, Squirrel GameScript API.
// Safety: one company, no shared orders, valid delivery destination required.
// No guaranteed track connectivity: a successful order insertion is not pathfinding.

class DynamicCargoDispatcher extends GSController {
    active = null;
    pending = null;
    last_scan = -1;

    constructor() {
        this.active = [];
        this.pending = [];
        this.last_scan = -1;
    }

    function Save() {
        return { active = this.active, pending = this.pending, last_scan = this.last_scan };
    }

    function Load(version, data) {
        if ("active" in data) this.active = data.active;
        if ("pending" in data) this.pending = data.pending;
        if ("last_scan" in data) this.last_scan = data.last_scan;
    }

    function Start() {
        GSLog.Info("Dynamic Cargo Dispatcher started. One company is managed at a time.");
        while (true) {
            local company = GSController.GetSetting("company_id");
            if (GSCompany.ResolveCompanyID(company) != GSCompany.COMPANY_INVALID) {
                {
                    local mode = GSCompanyMode(company);
                    this.CheckActive(company);
                    this.CheckPending(company);
                    local day = GSDate.GetCurrentDate();
                    local interval = GSController.GetSetting("interval");
                    if (day < this.last_scan || this.last_scan < 0 || day - this.last_scan >= interval) {
                        this.last_scan = day;
                        this.Scan(company);
                    }
                }
            }
            GSController.Sleep(74);
        }
    }

    function EnabledCargo(label) {
        if (label == "COAL") return GSController.GetSetting("coal") == 1;
        if (label == "STEL") return GSController.GetSetting("steel") == 1;
        if (label == "GRAI") return GSController.GetSetting("grain") == 1;
        if (label == "IORE") return GSController.GetSetting("iron_ore") == 1;
        if (label == "WOOD") return GSController.GetSetting("wood") == 1;
        if (label == "GOOD") return GSController.GetSetting("goods") == 1;
        if (label == "OIL_") return GSController.GetSetting("oil") == 1;
        if (label == "LVST") return GSController.GetSetting("livestock") == 1;
        return false;
    }

    function IsBusy(company, vehicle) {
        foreach (a in this.active) if (a.company == company && a.vehicle == vehicle) return true;
        foreach (p in this.pending) if (p.company == company && p.vehicle == vehicle) return true;
        return false;
    }

    function IsTargeted(company, station, cargo) {
        foreach (a in this.active)
            if (a.company == company && a.station == station && a.cargo == cargo) return true;
        foreach (p in this.pending)
            if (p.company == company && p.station == station && p.cargo == cargo) return true;
        return false;
    }

    function HasAnyLoad(vehicle) {
        local cargoes = GSCargoList();
        for (local c = cargoes.Begin(); !cargoes.IsEnd(); c = cargoes.Next()) {
            if (GSVehicle.GetCargoLoad(vehicle, c) > 0) return true;
        }
        return false;
    }

    // A serviceable receiving station must already be part of the train's orders.
    // This avoids inventing delivery destinations and losing transported cargo.
    function HasDeliveryOrder(vehicle, source, cargo) {
        local count = GSOrder.GetOrderCount(vehicle);
        for (local i = 0; i < count; i++) {
            if (!GSOrder.IsGotoStationOrder(vehicle, i)) continue;
            local tile = GSOrder.GetOrderDestination(vehicle, i);
            if (!GSMap.IsValidTile(tile)) continue;
            local station = GSStation.GetStationID(tile);
            if (station == source || !GSStation.IsValidStation(station)) continue;
            local accepts = GSCargoList_StationAccepting(station);
            if (accepts.HasItem(cargo)) return true;
        }
        return false;
    }

    function GetRailStationTile(station) {
        local tiles = GSTileList_StationType(station, GSStation.STATION_TRAIN);
        for (local tile = tiles.Begin(); !tiles.IsEnd(); tile = tiles.Next()) {
            if (GSRail.IsRailStationTile(tile)) return tile;
        }
        return GSMap.TILE_INVALID;
    }

    function FindTrain(company, station, cargo, station_tile) {
        local best = null;
        local best_dist = 2147483647;
        local trains = GSVehicleList();
        for (local v = trains.Begin(); !trains.IsEnd(); v = trains.Next()) {
            if (!GSVehicle.IsPrimaryVehicle(v) || GSVehicle.GetVehicleType(v) != GSVehicle.VT_RAIL) continue;
            if (GSVehicle.HasSharedOrders(v) || this.IsBusy(company, v)) continue;
            if (GSOrder.GetOrderCount(v) < 1 || GSVehicle.GetCapacity(v, cargo) <= 0) continue;
            local tile = GSVehicle.GetLocation(v);
            if (!GSMap.IsValidTile(tile)) continue;
            local dist = GSMap.DistanceManhattan(tile, station_tile);
            if (dist > GSController.GetSetting("distance")) continue;
            local eng = GSVehicle.GetEngineType(v);
            local railtype = GSRail.GetRailType(station_tile);
            if (!GSEngine.CanRunOnRail(eng, railtype) || !GSEngine.HasPowerOnRail(eng, railtype)) continue;
            if (!this.HasDeliveryOrder(v, station, cargo)) continue;
            if (GSController.GetSetting("empty_only") == 1 && this.HasAnyLoad(v)) continue;
            if (best == null || (GSController.GetSetting("nearest") == 1 && dist < best_dist)) {
                best = v;
                best_dist = dist;
            }
        }
        return best;
    }

    function Scan(company) {
        local target = null;
        local ratings = [];
        local stations = GSStationList(GSStation.STATION_TRAIN);
        local cargoes = GSCargoList();
        local cutoff = GSController.GetSetting("rating");
        for (local s = stations.Begin(); !stations.IsEnd(); s = stations.Next()) {
            if (!GSStation.IsValidStation(s)) continue;
            for (local c = cargoes.Begin(); !cargoes.IsEnd(); c = cargoes.Next()) {
                if (!this.EnabledCargo(GSCargo.GetCargoLabel(c))) continue;
                if (!GSStation.HasCargoRating(s, c)) continue;
                local rating = GSStation.GetCargoRating(s, c);
                if (rating < 0 || rating >= cutoff || GSStation.GetCargoWaiting(s, c) <= 0) continue;
                if (this.IsTargeted(company, s, c)) continue;
                ratings.append({station=s, cargo=c, rating=rating});
            }
        }
        ratings.sort(function(a, b) {
            if (a.rating < b.rating) return -1;
            if (a.rating > b.rating) return 1;
            return 0;
        });
        // At most one new assignment per scan. Re-evaluate before adding more.
        foreach (r in ratings) {
            local station_tile = this.GetRailStationTile(r.station);
            if (!GSMap.IsValidTile(station_tile)) continue;
            local train = this.FindTrain(company, r.station, r.cargo, station_tile);
            if (train == null) continue;
            if (this.HasAnyLoad(train)) {
                // User permits loaded trains to be considered, but not to unload
                // at a potentially incompatible pickup station. Defer reroute.
                this.pending.append({company=company, vehicle=train, station=r.station,
                    cargo=r.cargo, tile=station_tile, date=GSDate.GetCurrentDate()});
                GSLog.Info(format("Queued loaded train %d for station %d (rating %d%%)", train, r.station, r.rating));
            } else {
                this.Dispatch(company, train, r.station, r.cargo, station_tile);
            }
            return;
        }
    }

    function Dispatch(company, train, station, cargo, station_tile) {
        if (!GSVehicle.IsValidVehicle(train) || GSVehicle.HasSharedOrders(train)) return false;
        if (this.HasAnyLoad(train) || !GSStation.IsValidStation(station)) return false;
        if (!GSMap.IsValidTile(station_tile) || !GSRail.IsRailStationTile(station_tile)) return false;
        if (GSStation.GetStationID(station_tile) != station) return false;
        if (this.IsBusy(company, train)) return false;
        local count = GSOrder.GetOrderCount(train);
        if (count < 1) return false;
        local original = GSOrder.ResolveOrderPosition(train, GSOrder.ORDER_CURRENT);
        if (original < 0 || original >= count) original = 0;
        // Append, then skip to the new order. The existing order sequence is untouched.
        if (!GSOrder.AppendOrder(train, station_tile, GSOrder.OF_FULL_LOAD_ANY)) {
            GSLog.Warning(format("Cannot append order: train %d to station %d", train, station));
            return false;
        }
        this.active.append({company=company, vehicle=train, station=station,
            cargo=cargo, tile=station_tile, base_count=count, original=original,
            date=GSDate.GetCurrentDate()});
        if (!GSOrder.SkipToOrder(train, count)) {
            GSLog.Warning(format("Could not activate temporary order for train %d; rolling back", train));
            this.Restore(this.active[this.active.len()-1], true);
            this.active.remove(this.active.len()-1);
            return false;
        }
        GSLog.Info(format("Dispatched train %d to station %d to pick up cargo %d", train, station, cargo));
        return true;
    }

    function CheckPending(company) {
        for (local i = this.pending.len()-1; i >= 0; i--) {
            local p = this.pending[i];
            if (p.company != company) continue;
            if (!GSVehicle.IsValidVehicle(p.vehicle) || !GSStation.IsValidStation(p.station)
                || !GSCargo.IsValidCargo(p.cargo) || GSVehicle.HasSharedOrders(p.vehicle)
                || GSDate.GetCurrentDate() - p.date > 60) {
                this.pending.remove(i);
                continue;
            }
            if (this.HasAnyLoad(p.vehicle)) continue;
            if (!GSStation.HasCargoRating(p.station, p.cargo)
                || GSStation.GetCargoRating(p.station, p.cargo) >= GSController.GetSetting("rating")) {
                this.pending.remove(i);
                continue;
            }
            // Clear pending marker before Dispatch checks busy state.
            this.pending.remove(i);
            this.Dispatch(company, p.vehicle, p.station, p.cargo, p.tile);
        }
    }

    function Restore(a, force) {
        local train = a.vehicle;
        if (!GSVehicle.IsValidVehicle(train)) return true;
        // Only remove our own last order if the sequence is still intact.
        local count = GSOrder.GetOrderCount(train);
        if (count != a.base_count + 1) {
            GSLog.Warning(format("Orders changed for train %d: manual review required", train));
            return false;
        }
        if (!GSOrder.IsGotoStationOrder(train, a.base_count)
            || GSOrder.GetOrderDestination(train, a.base_count) != a.tile) {
            GSLog.Warning(format("Last order changed for train %d: manual review required", train));
            return false;
        }
        if (GSController.GetSetting("restore") == 0 && !force) {
            // Retain the extra order as a regular scheduled stop, but leave pickup now.
            return GSOrder.SkipToOrder(train, a.original);
        }
        if (!GSOrder.SkipToOrder(train, a.original)) return false;
        if (!GSOrder.RemoveOrder(train, a.base_count)) return false;
        return true;
    }

    function CheckActive(company) {
        for (local i = this.active.len()-1; i >= 0; i--) {
            local a = this.active[i];
            if (a.company != company) continue;
            if (!GSVehicle.IsValidVehicle(a.vehicle)) {
                this.active.remove(i);
                continue;
            }
            local elapsed = GSDate.GetCurrentDate() - a.date;
            local valid_cargo = GSCargo.IsValidCargo(a.cargo);
            local picked_up = valid_cargo && GSVehicle.GetCargoLoad(a.vehicle, a.cargo) > 0;
            local expired = elapsed >= 28 || elapsed < 0 || !GSStation.IsValidStation(a.station) || !valid_cargo;
            if (!picked_up && !expired) continue;
            if (this.Restore(a, expired)) {
                GSLog.Info(format("Train %d dispatch ended (cargo collected: %d)", a.vehicle, picked_up ? 1 : 0));
                this.active.remove(i);
            }
        }
    }
}
