// OpenTTD Dynamic Cargo Dispatcher - GameScript metadata.
class DCDInfo extends GSInfo {
    function GetAuthor() { return "lowkokwhye"; }
    function GetName() { return "Dynamic Cargo Dispatcher"; }
    function GetShortName() { return "DCD1"; }
    function GetDescription() { return "Redirects compatible trains to stations with cargo backlogs or low freight ratings; preserves original orders."; }
    function GetVersion() { return 11; }
    function MinVersionToLoad() { return 1; }
    function GetDate() { return "2026-12-07"; }
    function GetAPIVersion() { return "15"; }
    function GetURL() { return "https://github.com/lowkokwhye/openttd-dynamic-cargo-dispatcher"; }
    function CreateInstance() { return "DynamicCargoDispatcher"; }
    function GetSettings() {
        AddSetting({name="pickup_skip", description="Intelligent pickup skipping", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="pickup_min", description="Minimum incoming shared-order trains", min_value=2, max_value=20, default_value=3, flags=CONFIG_INGAME});
        AddSetting({name="pickup_buffer", description="Pickup capacity buffer (%)", min_value=0, max_value=100, default_value=20, flags=CONFIG_INGAME});
        AddSetting({name="pickup_interval", description="Pickup scan interval (days)", min_value=1, max_value=90, default_value=1, flags=CONFIG_INGAME});
        AddSetting({name="pickup_distance", description="Maximum incoming train distance (tiles)", min_value=10, max_value=2000, default_value=250, flags=CONFIG_INGAME});
        AddSetting({name="company_id", description="Company to manage (0 = first company)", min_value=0, max_value=14, default_value=0, flags=CONFIG_INGAME});
        AddSetting({name="trigger_mode", description="Dispatch trigger (0=Rating, 1=Waiting, 2=Either, 3=Both)", min_value=0, max_value=3, default_value=1, flags=CONFIG_INGAME});
        AddSetting({name="wait_coal", description="Coal minimum cargo waiting", min_value=1, max_value=1000000, default_value=2040, flags=CONFIG_INGAME});
        AddSetting({name="wait_steel", description="Steel minimum cargo waiting", min_value=1, max_value=1000000, default_value=2040, flags=CONFIG_INGAME});
        AddSetting({name="wait_grain", description="Grain minimum cargo waiting", min_value=1, max_value=1000000, default_value=2040, flags=CONFIG_INGAME});
        AddSetting({name="wait_iron_ore", description="Iron Ore minimum cargo waiting", min_value=1, max_value=1000000, default_value=2040, flags=CONFIG_INGAME});
        AddSetting({name="wait_wood", description="Wood minimum cargo waiting", min_value=1, max_value=1000000, default_value=2040, flags=CONFIG_INGAME});
        AddSetting({name="wait_goods", description="Goods minimum cargo waiting", min_value=1, max_value=1000000, default_value=2040, flags=CONFIG_INGAME});
        AddSetting({name="wait_oil", description="Oil minimum cargo waiting", min_value=1, max_value=1000000, default_value=2040, flags=CONFIG_INGAME});
        AddSetting({name="wait_livestock", description="Livestock minimum cargo waiting", min_value=1, max_value=1000000, default_value=2040, flags=CONFIG_INGAME});
        AddSetting({name="original_only", description="Restrict dispatch to original station orders", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="failed_cooldown", description="90-day failed dispatch cooldown", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="rating", description="Dispatch when station cargo rating is below (%)", min_value=1, max_value=99, default_value=70, flags=CONFIG_INGAME});
        AddSetting({name="interval", description="Scan interval (calendar days)", min_value=1, max_value=90, default_value=7, flags=CONFIG_INGAME});
        AddSetting({name="distance", description="Maximum Manhattan dispatch distance (tiles)", min_value=10, max_value=2000, default_value=250, flags=CONFIG_INGAME});
        AddSetting({name="max_load", description="Maximum train load for redirection (%)", min_value=0, max_value=100, default_value=50, flags=CONFIG_INGAME});
        AddSetting({name="nearest", description="Choose nearest suitable train", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="restore", description="Remove temporary order after collection", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="allow_shared", description="Allow trains with shared orders", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="restore_shared", description="Restore shared orders after dispatch", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="diagnostics", description="Detailed diagnostic logging", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="dry_run", description="Diagnostic only (no order changes)", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="coal", description="Monitor Coal", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="steel", description="Monitor Steel", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="grain", description="Monitor Grain", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="iron_ore", description="Monitor Iron Ore", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="wood", description="Monitor Wood", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="goods", description="Monitor Goods", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="oil", description="Monitor Oil", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
        AddSetting({name="livestock", description="Monitor Livestock", default_value=1, flags=CONFIG_BOOLEAN | CONFIG_INGAME});
    }
}
RegisterGS(DCDInfo());
