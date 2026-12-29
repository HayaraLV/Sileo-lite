// Sileo-lite visual: colored Dynamic Island shadow/glow.
(() => {
  if (typeof sileo_island_glow_apply !== "function") {
    log("Island Glow: native bridge is unavailable in this build");
    return;
  }
  var applied = sileo_island_glow_apply({
    color: r_pref_str("color"),
    radius: r_pref_num("radius"),
    opacity: r_pref_num("opacity"),
    keepVisible: r_pref_bool("keepVisible")
  });
  log("Island Glow applied=" + applied);
  if (applied && typeof on_cleanup === "function") {
    on_cleanup(function() { sileo_island_glow_stop(); });
  }
})();
