// Sileo-lite demo tweak. Runs inside Sileo-lite with JavaScriptCore and asks
// SpringBoard's UIApplication to open a URL through lara RemoteCall.
(() => {
  var target = r_pref_str("url") || "App-Prefs:root=General";
  var applicationClass = r_class("UIApplication");
  var urlClass = r_class("NSURL");
  if (applicationClass === "0x0" || urlClass === "0x0") {
    log("Demo Open Settings: UIApplication or NSURL is unavailable");
    return;
  }
  var application = r_msg2_main(applicationClass, "sharedApplication", "0x0", "0x0", "0x0", "0x0");
  if (application === "0x0") {
    log("Demo Open Settings: UIApplication.sharedApplication returned null");
    return;
  }
  if (!r_responds(application, "openURL:")) {
    log("Demo Open Settings: UIApplication.openURL: is unavailable");
    return;
  }
  var candidates = [target, "App-Prefs:"];
  for (var index = 0; index < candidates.length; index++) {
    var candidate = candidates[index];
    if (!candidate) continue;
    var string = r_nsstr(candidate);
    if (string === "0x0") continue;
    var url = r_msg2_main(urlClass, "URLWithString:", string, "0x0", "0x0", "0x0");
    if (url === "0x0") {
      r_msg2_main(string, "release", "0x0", "0x0", "0x0", "0x0");
      continue;
    }
    var result = "0x0";
    try {
      result = r_msg2_main(application, "openURL:", url, "0x0", "0x0", "0x0");
    } catch (error) {
      log("Demo Open Settings failed: " + error);
    }
    r_msg2_main(string, "release", "0x0", "0x0", "0x0", "0x0");
    log("Demo Open Settings: openURL(" + candidate + ") returned " + result);
    if (result !== "0x0") return;
  }
})();
