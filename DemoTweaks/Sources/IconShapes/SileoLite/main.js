// Sileo-lite demo: icon masks via native CALayer masks in SpringBoard.
(() => {
  if (typeof sileo_icon_shapes_apply !== "function") {
    log("Icon Shapes: native bridge is unavailable in this build");
    return;
  }
  var shapes = { circle: 0, heart: 1, tripleDrop: 2 };
  var selected = shapes[r_pref_str("shape")];
  if (selected === undefined) selected = 0;
  var applied = sileo_icon_shapes_apply({ shape: selected });
  log("Icon Shapes applied=" + applied);
  if (applied && typeof on_cleanup === "function") {
    on_cleanup(function() { sileo_icon_shapes_stop(); });
  }
})();
