// Sileo-lite demo tweak: Gravity. Runs in JavaScriptCore and invokes the
// checked-in lara Gravity Lite core, which applies real UIKit physics
// behaviors to SpringBoard icons through RemoteCall.
(() => {
  if (typeof sileo_gravity_apply !== "function") {
    log("Gravity: native gravity bridge is unavailable in this build");
    return;
  }
  var options = {
    includeDock: r_pref_bool("includeDock"),
    allowsRotation: r_pref_bool("allowsRotation"),
    magnitude: r_pref_num("magnitude") || 1.0,
    bounce: r_pref_num("bounce"),
    friction: r_pref_num("friction"),
    resistance: r_pref_num("resistance"),
    angularResistance: r_pref_num("angularResistance"),
    explosionForce: 0.5
  };
  var applied = sileo_gravity_apply(options);
  log("Gravity " + (applied ? "applied" : "could not be applied"));
  if (!applied) return;
  if (typeof on_cleanup === "function") {
    on_cleanup(function() {
      var stopped = sileo_gravity_stop();
      log("Gravity " + (stopped ? "stopped; icon positions restored" : "stop failed"));
    });
  }
})();
