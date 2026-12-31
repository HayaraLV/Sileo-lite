// Sileo-lite original visual: a floating icon on the SpringBoard screen.
// The icon PNG and Core Animation setup live in the app's native bridge, so
// the effect remains visible while Sileo-lite is backgrounded.
(() => {
  if (typeof sileo_icon_orbit_apply !== "function") {
    log("Sileo Orbit: native visual bridge is unavailable in this build");
    return;
  }
  var applied = false;
  function stop() {
    if (!applied) return;
    applied = false;
    sileo_icon_orbit_stop();
  }
  function apply() {
    stop();
    applied = sileo_icon_orbit_apply({
      speed: r_pref_num("speed"),
      size: r_pref_num("size"),
      range: r_pref_num("range"),
      customPNG: r_pref_str("customPNG")
    });
    log("Sileo Orbit applied=" + applied);
  }
  apply();
  if (typeof on_cleanup === "function") on_cleanup(stop);
  if (typeof onPrefs === "function") onPrefs(apply);
})();
