// Sileo-lite visual: native SpringBoard status-bar clock format.
(() => {
  if (typeof sileo_status_clock_apply !== "function") {
    log("Status Clock: native bridge is unavailable in this build");
    return;
  }
  var format = r_pref_str("format") || "HH:mm:ss";
  var applied = sileo_status_clock_apply({ format: format });
  log("Status Clock applied=" + applied + " format=" + format);
  if (applied && typeof on_cleanup === "function") {
    on_cleanup(function() { sileo_status_clock_stop(); });
  }
})();
