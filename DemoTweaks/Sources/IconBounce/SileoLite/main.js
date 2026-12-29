// Sileo-lite demo: native Core Animation bounce on Home Screen icons.
(() => {
  if (typeof sileo_icon_bounce_apply !== "function") {
    log("Icon Bounce: native bridge is unavailable in this build");
    return;
  }
  var applied = sileo_icon_bounce_apply({ lift: r_pref_num("lift") });
  log("Icon Bounce applied=" + applied);
  if (applied && typeof on_cleanup === "function") {
    on_cleanup(function() { sileo_icon_bounce_stop(); });
  }
})();
