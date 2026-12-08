#!/usr/bin/env python3
"""Lightweight packaging/static checks. This is NOT an OpenTTD runtime test."""
from pathlib import Path
import re
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PKG = ROOT / "dynamic_cargo_dispatcher"
INFO = (PKG / "info.nut").read_text(encoding="utf-8")
MAIN = (PKG / "main.nut").read_text(encoding="utf-8")

def balanced(source):
    pairs = {")": "(", "]": "[", "}": "{"}
    opens = set("([{")
    stack = []
    quote = None
    escaped = False
    line_comment = False
    block_comment = False
    i = 0
    while i < len(source):
        ch = source[i]
        nx = source[i + 1] if i + 1 < len(source) else ""
        if line_comment:
            if ch == "\n": line_comment = False
        elif block_comment:
            if ch == "*" and nx == "/":
                block_comment = False
                i += 1
        elif quote is not None:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == quote:
                quote = None
        elif ch == "/" and nx == "/":
            line_comment = True
            i += 1
        elif ch == "/" and nx == "*":
            block_comment = True
            i += 1
        elif ch in ('"', "'"):
            quote = ch
        elif ch in opens:
            stack.append(ch)
        elif ch in pairs:
            assert stack and stack.pop() == pairs[ch], "Mismatched delimiters"
        i += 1
    assert quote is None and not stack and not block_comment, "Unclosed delimiter/comment/string"

balanced(INFO)
balanced(MAIN)
assert 'RegisterGS(DCDInfo());' in INFO
assert re.search(r'GetShortName\(\).*?"DCD1"', INFO)
assert 'GetAPIVersion() { return "15"; }' in INFO
for setting, default in {
    "pickup_skip": "1", "pickup_min": "3", "pickup_buffer": "20", "pickup_interval": "1", "pickup_distance": "250", "original_only": "1", "failed_cooldown": "1", "trigger_mode": "1", "wait_coal": "2040", "wait_steel": "2040", "wait_grain": "2040", "wait_iron_ore": "2040", "wait_wood": "2040", "wait_goods": "2040", "wait_oil": "2040", "wait_livestock": "2040", "company_id": "0", "rating": "70", "interval": "7", "distance": "250",
    "dry_run": "1", "allow_shared": "1", "restore_shared": "1", "diagnostics": "1", "max_load": "50", "nearest": "1", "restore": "1",
    "coal": "1", "steel": "1", "grain": "1", "iron_ore": "1",
    "wood": "1", "goods": "1", "oil": "1", "livestock": "1",
}.items():
    pattern = r'name="' + re.escape(setting) + r'".*?default_value=' + default + r'\b'
    assert re.search(pattern, INFO), f"Missing/default mismatched: {setting}"
for symbol in [
    'GSCompanyMode(', 'GSStation.GetCargoRating(', 'GSStation.HasCargoRating(',
    'GSOrder.AppendOrder(', 'GSOrder.SkipToOrder(', 'GSOrder.RemoveOrder(',
    'GSVehicle.HasSharedOrders(', 'function Save()', 'function Load(',
    'GSTileList_StationType(', 'function EligibleLoad(', 'GSOrder.CopyOrders(', 'GSOrder.ShareOrders(', 'GSVehicleList_SharedOrders(', 'function SameOrders(',
]:
    assert symbol in MAIN, f"Missing: {symbol}"
assert "GSOrder.AreOrderFlagsValid(" in MAIN
assert "GSOrder.OF_NO_UNLOAD" in MAIN
assert "load * 100 > capacity *" in MAIN
assert "GetCargoLoad(a.vehicle, a.cargo) > initial" in MAIN
assert "GSController.Sleep(" in MAIN
assert not re.search(r"\bformat\(", MAIN), "Unsupported format builtin"
assert "LogFormat(" not in MAIN
print("PASS: metadata, all defaults, critical calls, and structural delimiter checks")

out = ROOT / "dynamic-cargo-dispatcher-v0.5.0.zip"
with zipfile.ZipFile(out, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    for path in [PKG / "info.nut", PKG / "main.nut", ROOT / "README.md", ROOT / "LICENSE"]:
        zf.write(path, path.relative_to(ROOT).as_posix())
print(f"Package: {out.name} ({out.stat().st_size} bytes)")

assert "GSVehicle.GetName(" in MAIN
assert "net load change=" in MAIN

assert "waiting >= this.WaitingThreshold(" in MAIN
assert "a.waiting > b.waiting" in MAIN
assert "this.IsTargeted(company, station, cargo)" in MAIN

assert "this.HasOriginalStop(v, station)" in MAIN
assert "this.HasOriginalStop(train, station)" in MAIN
assert "this.SnapshotHasStop(a)" in MAIN
assert "now - f.date < 90" in MAIN
assert "this.RecordFailure(" in MAIN

for symbol in ["function PickupCandidate(", "function OptimisePickup(", "GSOrder.IsRefitOrder(", "GSOrder.IsCurrentOrderPartOfOrderList(", "GSVehicle.GetState(", "GSOrder.SkipToOrder(candidate.vehicle,candidate.next)", "this.RecentSkip(company, train)"]:
    assert symbol in MAIN, symbol
