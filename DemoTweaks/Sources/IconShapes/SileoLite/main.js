// Sileo-lite demo: icon masks via native CALayer masks in SpringBoard.
(() => {
  if (typeof sileo_icon_shapes_apply !== "function") {
    log("Icon Shapes: native bridge is unavailable in this build");
    return;
  }
  var shapes = { circle: 0, heart: 1, tripleDrop: 2, square: 3, custom: 4 };
  var applied = false;
  function stop() {
    if (!applied) return;
    applied = false;
    sileo_icon_shapes_stop();
  }
  function apply() {
    stop();
    var shapeName = r_pref_str("shape") || "circle";
    var selected = shapes[shapeName];
    if (selected === undefined) selected = 0;
    var customMask = shapeName === "custom" ? r_pref_str("customMask") : "";
    applied = sileo_icon_shapes_apply({ shape: selected, customMask: customMask });
    log("Icon Shapes " + shapeName + " applied=" + applied);
  }
  apply();
  if (typeof on_cleanup === "function") on_cleanup(stop);
  if (typeof onPrefs === "function") onPrefs(apply);
})();
