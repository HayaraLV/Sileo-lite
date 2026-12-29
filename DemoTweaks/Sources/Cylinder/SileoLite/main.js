// Sileo-lite demo: native Cylinder transform on Home Screen icons.
(() => {
  if (typeof sileo_cylinder_apply !== "function") {
    log("Cylinder: native bridge is unavailable in this build");
    return;
  }
  var applied = sileo_cylinder_apply({
    rotation: r_pref_num("rotation"),
    reverse: r_pref_bool("reverse")
  });
  log("Cylinder applied=" + applied);
  if (applied && typeof on_cleanup === "function") {
    on_cleanup(function() { sileo_cylinder_stop(); });
  }
})();
