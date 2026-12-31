// Sileo-lite demo: Home Screen snowfall. The CAEmitterLayer runs natively in
// SpringBoard, so the effect stays visible while Sileo-lite is backgrounded.
(() => {
  if (typeof sileo_snow_apply !== "function") {
    log("Snow: native snow bridge is unavailable in this build");
    return;
  }
  var applied = false;
  function stop() {
    if (!applied) return;
    applied = false;
    sileo_snow_stop();
  }
  function apply() {
    stop();
    applied = sileo_snow_apply({
      density: r_pref_num("density"),
      size: r_pref_num("size"),
      speed: r_pref_num("speed"),
      fillScreen: r_pref_bool("fillScreen")
    });
    log("Snow applied=" + applied);
  }
  apply();
  if (typeof on_cleanup === "function") on_cleanup(stop);
  if (typeof onPrefs === "function") onPrefs(apply);
})();
