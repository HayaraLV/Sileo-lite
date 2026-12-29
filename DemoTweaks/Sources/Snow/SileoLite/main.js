// Sileo-lite demo: Home Screen snowfall. The CAEmitterLayer runs natively in
// SpringBoard, so the effect stays visible while Sileo-lite is backgrounded.
(() => {
  if (typeof sileo_snow_apply !== "function") {
    log("Snow: native snow bridge is unavailable in this build");
    return;
  }
  var applied = sileo_snow_apply({
    density: r_pref_num("density"),
    size: r_pref_num("size"),
    speed: r_pref_num("speed"),
    fillScreen: r_pref_bool("fillScreen")
  });
  log("Snow applied=" + applied);
  if (applied && typeof on_cleanup === "function") {
    on_cleanup(function() { sileo_snow_stop(); });
  }
})();
