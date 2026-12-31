// Sileo-lite visual: native SpringBoard status-bar clock format.
(() => {
  if (typeof sileo_status_clock_apply !== "function") {
    log("Status Clock: native bridge is unavailable in this build");
    return;
  }
  var applied = false;
  function stop() {
    if (!applied) return;
    applied = false;
    sileo_status_clock_stop();
  }
  function apply() {
    stop();
    var format = r_pref_str("format") || "HH:mm:ss";
    applied = sileo_status_clock_apply({ format: format });
    log("Status Clock applied=" + applied + " format=" + format);
  }
  apply();
  if (typeof on_cleanup === "function") on_cleanup(stop);
  if (typeof onPrefs === "function") onPrefs(apply);
})();
