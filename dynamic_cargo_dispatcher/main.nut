// Dynamic Cargo Dispatcher v0.3.1
// Intended for OpenTTD 15+, Squirrel GameScript API.
// Safety: one company, isolated shared orders, valid delivery destination required.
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
        // Old queued assignments are discarded and rescanned under the new policy.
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

    function EligibleLoad(vehicle, cargo) {
        local capacity = GSVehicle.GetCapacity(vehicle, cargo);
        local load = GSVehicle.GetCargoLoad(vehicle, cargo);
        if (capacity <= 0 || load >= capacity || load * 100 > capacity * GSController.GetSetting("max_load")) return false;
        local cargoes = GSCargoList();
        for (local c = cargoes.Begin(); !cargoes.IsEnd(); c = cargoes.Next()) {
            // Single-cargo consists only: prevent loading unrelated cargo at pickup.
            if (c != cargo && (GSVehicle.GetCargoLoad(vehicle, c) > 0 || GSVehicle.GetCapacity(vehicle, c) > 0)) return false;
        }
        return true;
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

    function LogFormat(pattern, ...) {
        local result = "";
        local arg = 0;
        for (local i = 0; i < pattern.len(); i++) {
            local ch = pattern.slice(i, i + 1);
            if (ch == "%" && i + 1 < pattern.len()) {
                local next = pattern.slice(i + 1, i + 2);
                if (next == "%") { result += "%"; i++; continue; }
                if ((next == "d" || next == "s") && arg < vargv.len()) {
                    local value = vargv[arg++];
                    result += value == null ? "(null)" : value.tostring();
                    i++;
                    continue;
                }
            }
            result += ch;
        }
        return result;
    }

    function Debug(message) {
        if (GSController.GetSetting("diagnostics") == 1) GSLog.Info(message);
    }

    function SameOrders(a, b) {
        if (GSOrder.GetOrderCount(a) != GSOrder.GetOrderCount(b)) return false;
        for (local i = 0; i < GSOrder.GetOrderCount(a); i++) {
            // Conditional orders are excluded from automatic rejoining.
            if (GSOrder.IsConditionalOrder(a, i) || GSOrder.IsConditionalOrder(b, i)) return false;
            if (GSOrder.GetOrderDestination(a, i) != GSOrder.GetOrderDestination(b, i)
                || GSOrder.GetOrderFlags(a, i) != GSOrder.GetOrderFlags(b, i)) return false;
        }
        return true;
    }

    function Rejoin(a) {
        if (!("peers" in a) || !a.rejoin) return true;
        foreach (peer in a.peers) {
            if (!GSVehicle.IsValidVehicle(peer) || this.IsBusy(a.company, peer)) continue;
            if (!this.SameOrders(a.vehicle, peer)) continue;
            if (GSOrder.ShareOrders(a.vehicle, peer)) {
                GSOrder.SkipToOrder(a.vehicle, a.original);
                GSLog.Info(this.LogFormat("Train %d rejoined shared orders with train %d", a.vehicle, peer));
                return true;
            }
        }
        GSLog.Warning(this.LogFormat("Train %d retained private original orders: no safe shared-order peer", a.vehicle));
        return true;
    }

    function FindTrain(company, station, cargo, station_tile) {
        local best = null;
        local best_dist = 2147483647;
        local trains = GSVehicleList();
        local eligible = 0;
        local rejected = {busy=0, shared=0, capacity=0, distance=0, rail=0, delivery=0, load=0};
        for (local v = trains.Begin(); !trains.IsEnd(); v = trains.Next()) {
            if (!GSVehicle.IsPrimaryVehicle(v) || GSVehicle.GetVehicleType(v) != GSVehicle.VT_RAIL) continue;
            if (this.IsBusy(company, v)) { rejected.busy++; continue; }
            if (GSVehicle.HasSharedOrders(v) && GSController.GetSetting("allow_shared") == 0) { rejected.shared++; continue; }
            if (GSOrder.GetOrderCount(v) < 1 || GSVehicle.GetCapacity(v, cargo) <= 0) { rejected.capacity++; continue; }
            local tile = GSVehicle.GetLocation(v);
            if (!GSMap.IsValidTile(tile)) continue;
            local dist = GSMap.DistanceManhattan(tile, station_tile);
            if (dist > GSController.GetSetting("distance")) { rejected.distance++; continue; }
            local eng = GSVehicle.GetEngineType(v);
            local railtype = GSRail.GetRailType(station_tile);
            if (!GSEngine.CanRunOnRail(eng, railtype) || !GSEngine.HasPowerOnRail(eng, railtype)) { rejected.rail++; continue; }
            if (!this.HasDeliveryOrder(v, station, cargo)) { rejected.delivery++; continue; }
            if (!this.EligibleLoad(v, cargo)) { rejected.load++; continue; }
            eligible++;
            if (best == null || (GSController.GetSetting("nearest") == 1 && dist < best_dist)) {
                best = v;
                best_dist = dist;
            }
        }
        this.Debug(this.LogFormat("Station %d cargo %s: eligible=%d rejected busy=%d shared=%d capacity/orders=%d distance=%d rail=%d delivery=%d load/mixed=%d", station, GSCargo.GetCargoLabel(cargo), eligible, rejected.busy, rejected.shared, rejected.capacity, rejected.distance, rejected.rail, rejected.delivery, rejected.load));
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
        this.Debug(this.LogFormat("Scan: %d rail stations, %d low-rating cargo targets, %d active dispatches", stations.Count(), ratings.len(), this.active.len()));
        ratings.sort(function(a, b) {
            if (a.rating < b.rating) return -1;
            if (a.rating > b.rating) return 1;
            return 0;
        });
        // At most one new assignment per scan. Re-evaluate before adding more.
        foreach (r in ratings) {
            this.Debug(this.LogFormat("Target %s (%d): %s rating %d%%", GSStation.GetName(r.station), r.station, GSCargo.GetCargoLabel(r.cargo), r.rating));
            local station_tile = this.GetRailStationTile(r.station);
            if (!GSMap.IsValidTile(station_tile)) continue;
            local train = this.FindTrain(company, r.station, r.cargo, station_tile);
            if (train == null) continue;
            if (this.Dispatch(company, train, r.station, r.cargo, station_tile)) return;
        }
    }

    function Dispatch(company, train, station, cargo, station_tile) {
        if (!GSVehicle.IsValidVehicle(train)) return false;
        if (GSVehicle.HasSharedOrders(train) && GSController.GetSetting("allow_shared") == 0) return false;
        if (!GSCargo.IsValidCargo(cargo) || !this.EligibleLoad(train, cargo) || !GSStation.IsValidStation(station)) return false;
        if (!this.HasDeliveryOrder(train, station, cargo)) return false;
        if (!GSMap.IsValidTile(station_tile) || !GSRail.IsRailStationTile(station_tile)) return false;
        if (GSStation.GetStationID(station_tile) != station) return false;
        if (this.IsBusy(company, train)) return false;
        local count = GSOrder.GetOrderCount(train);
        if (count < 1) return false;
        local original = GSOrder.ResolveOrderPosition(train, GSOrder.ORDER_CURRENT);
        if (original < 0 || original >= count) original = 0;
        local peers = [];
        local rejoin = GSController.GetSetting("restore_shared") == 1;
        if (GSVehicle.HasSharedOrders(train)) {
            local group = GSVehicleList_SharedOrders(train);
            for (local p = group.Begin(); !group.IsEnd(); p = group.Next()) {
                if (p != train) peers.append(p);
            }
            if (peers.len() == 0) return false;
            for (local i = 0; i < count; i++) if (GSOrder.IsConditionalOrder(train, i)) return false;
            if (!GSOrder.UnshareOrders(train)) return false;
            if (GSVehicle.HasSharedOrders(train)) return false;
            GSLog.Info(this.LogFormat("Train %d temporarily separated from shared orders", train));
        }
        // Append, then skip to the new order. The existing order sequence is untouched.
        local initial_load = GSVehicle.GetCargoLoad(train, cargo);
        if (!GSOrder.AppendOrder(train, station_tile, GSOrder.OF_NON_STOP_INTERMEDIATE | GSOrder.OF_NO_UNLOAD | GSOrder.OF_FULL_LOAD_ANY)) {
            GSLog.Warning(this.LogFormat("Cannot append order: train %d to station %d", train, station));
            this.Rejoin({company=company, vehicle=train, peers=peers, rejoin=true, original=original});
            return false;
        }
        this.active.append({company=company, vehicle=train, station=station,
            cargo=cargo, tile=station_tile, base_count=count, original=original, initial_load=initial_load, peers=peers, rejoin=rejoin,
            date=GSDate.GetCurrentDate()});
        if (!GSOrder.SkipToOrder(train, count)) {
            GSLog.Warning(this.LogFormat("Could not activate temporary order for train %d; rolling back", train));
            if (this.Restore(this.active[this.active.len()-1], true)) this.active.remove(this.active.len()-1);
            return false;
        }
        GSLog.Info(this.LogFormat("Dispatched train %d to station %d to pick up cargo %d", train, station, cargo));
        return true;
    }


    function Restore(a, force) {
        local train = a.vehicle;
        if (!GSVehicle.IsValidVehicle(train)) return true;
        if (GSVehicle.HasSharedOrders(train)) return false;
        // Only remove our own last order if the sequence is still intact.
        local count = GSOrder.GetOrderCount(train);
        if (count != a.base_count + 1) {
            GSLog.Warning(this.LogFormat("Orders changed for train %d: manual review required", train));
            return false;
        }
        if (!GSOrder.IsGotoStationOrder(train, a.base_count)
            || GSOrder.GetOrderDestination(train, a.base_count) != a.tile) {
            GSLog.Warning(this.LogFormat("Last order changed for train %d: manual review required", train));
            return false;
        }
        if (GSController.GetSetting("restore") == 0 && !force) {
            // Retain the extra order as a regular scheduled stop, but leave pickup now.
            return GSOrder.SkipToOrder(train, a.original);
        }
        if (!GSOrder.SkipToOrder(train, a.original)) return false;
        if (!GSOrder.RemoveOrder(train, a.base_count)) return false;
        return this.Rejoin(a);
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
            local initial = ("initial_load" in a) ? a.initial_load : 0;
            local picked_up = valid_cargo && GSVehicle.GetCargoLoad(a.vehicle, a.cargo) > initial;
            local expired = elapsed >= 28 || elapsed < 0 || !GSStation.IsValidStation(a.station) || !valid_cargo;
            if (!picked_up && !expired) continue;
            if (this.Restore(a, expired)) {
                GSLog.Info(this.LogFormat("Train %d dispatch ended (cargo collected: %d)", a.vehicle, picked_up ? 1 : 0));
                this.active.remove(i);
            }
        }
    }
}
