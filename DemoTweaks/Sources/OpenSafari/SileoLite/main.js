// Sileo-lite demo tweak. This is executed inside SpringBoard through
// JavaScriptCore + lara RemoteCall. It does not use a native injection loader.
(() => {
  var bundleID = r_pref_str("bundleID") || "com.apple.mobilesafari";
  var controllerClass = r_class("SBApplicationController");
  var uiClass = r_class("SBUIController");
  if (controllerClass === "0x0" || uiClass === "0x0") {
    log("Demo Open Safari: SpringBoard application classes are unavailable");
    return;
  }
  var controller = r_msg2_main(controllerClass, "sharedInstance", "0x0", "0x0", "0x0", "0x0");
  var ui = r_msg2_main(uiClass, "sharedInstance", "0x0", "0x0", "0x0", "0x0");
  if (controller === "0x0" || ui === "0x0") {
    log("Demo Open Safari: SpringBoard application services returned null");
    return;
  }
  if (!r_responds(controller, "applicationWithBundleIdentifier:")) {
    log("Demo Open Safari: applicationWithBundleIdentifier: is unavailable");
    return;
  }
  if (!r_responds(ui, "activateApplication:") && !r_responds(ui, "activateApplicationFromSwitcher:")) {
    log("Demo Open Safari: no supported SpringBoard application activation selector");
    return;
  }
  var nsBundle = r_nsstr(bundleID);
  if (nsBundle === "0x0") {
    log("Demo Open Safari: could not allocate the bundle identifier");
    return;
  }
  try {
    var application = r_msg2_main(controller, "applicationWithBundleIdentifier:", nsBundle, "0x0", "0x0", "0x0");
    if (application === "0x0") {
      log("Demo Open Safari: application not found for " + bundleID);
      return;
    }
    var result = "0x0";
    if (r_responds(ui, "activateApplication:")) {
      result = r_msg2_main(ui, "activateApplication:", application, "0x0", "0x0", "0x0");
    } else if (r_responds(ui, "activateApplicationFromSwitcher:")) {
      result = r_msg2_main(ui, "activateApplicationFromSwitcher:", application, "0x0", "0x0", "0x0");
    }
    log("Demo Open Safari: activated " + bundleID + " through SpringBoard RemoteCall (" + result + ")");
  } catch (error) {
    log("Demo Open Safari failed: " + error);
  } finally {
    r_msg2_main(nsBundle, "release", "0x0", "0x0", "0x0", "0x0");
  }
})();
