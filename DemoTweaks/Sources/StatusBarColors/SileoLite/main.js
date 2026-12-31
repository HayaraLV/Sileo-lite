// Sileo-lite visual: native status-bar glyph colors on the Home Screen.
(() => {
  if (typeof sileo_statusbar_colors_apply !== "function") {
    log("Status Bar Colors: native bridge is unavailable in this build");
    return;
  }
  var applied = false;
  function stop() {
    if (!applied) return;
    applied = false;
    sileo_statusbar_colors_stop();
  }
  function apply() {
    stop();
    applied = sileo_statusbar_colors_apply({
      wifi: r_pref_str("wifi"),
      cellular: r_pref_str("cellular"),
      network: r_pref_str("network"),
      battery: r_pref_str("battery")
    });
    log("Status Bar Colors applied=" + applied);
  }
  apply();
  if (typeof on_cleanup === "function") on_cleanup(stop);
  if (typeof onPrefs === "function") onPrefs(apply);
})();
