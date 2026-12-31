// Sileo-lite demo: Gravity, backed by the newer Larp-iOS native core.
// Modes:
//   tilt  — fixed gravity plus 20 Hz CoreMotion tilt/shake responses
//   fall  — one-way falling physics; disable the toggle to restore icons
//   shake — armed mode: first shake drops icons, next shake restores them
(() => {
  if (typeof sileo_gravity_apply !== "function") {
    log("Gravity: native visual bridge is unavailable in this build");
    return;
  }
  var applied = false;
  function stop() {
    if (!applied) return;
    applied = false;
    sileo_gravity_stop();
  }
  function apply() {
    stop();
    var mode = r_pref_str("mode") || "tilt";
    applied = sileo_gravity_apply({
      mode: mode,
      strength: r_pref_num("strength"),
      bounce: r_pref_num("bounce")
    });
    log("Gravity mode=" + mode + " applied=" + applied);
    if (applied && mode === "shake") {
      log("Gravity shake mode armed: shake the phone to drop/restore icons");
    }
  }
  apply();
  if (typeof on_cleanup === "function") on_cleanup(stop);
  if (typeof onPrefs === "function") onPrefs(apply);
})();
