// Sileo-lite visual: AniTime lock-screen character clock.
// Native implementation comes from Larp's AnimeClock.h / FlexClock artwork.
(() => {
  if (typeof sileo_anitime_apply !== "function") {
    log("AniTime: native visual bridge is unavailable in this build");
    return;
  }
  var applied = false;
  function stop() {
    if (!applied) return;
    applied = false;
    sileo_anitime_stop();
  }
  function apply() {
    stop();
    var tint = r_pref_bool("tintEnabled") ? r_pref_str("tint") : "";
    applied = sileo_anitime_apply({
      animated: r_pref_bool("animated"),
      height: r_pref_num("height"),
      offset: r_pref_num("offset"),
      tint: tint,
      seconds: r_pref_bool("seconds")
    });
    log("AniTime applied=" + applied + " animated=" + r_pref_bool("animated") +
        " seconds=" + r_pref_bool("seconds"));
  }
  apply();
  if (typeof on_cleanup === "function") on_cleanup(stop);
  if (typeof onPrefs === "function") onPrefs(apply);
})();
