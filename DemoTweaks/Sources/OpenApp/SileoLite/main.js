// Sileo-lite demo tweak. This is executed inside SpringBoard through
// JavaScriptCore + lara RemoteCall. It does not use a native injection loader.
(() => {
  var bundleID = r_pref_str("bundleID") || "com.apple.Preferences";
  var workspaceClass = r_class("LSApplicationWorkspace");
  if (workspaceClass === "0x0") {
    log("Demo Open App: LSApplicationWorkspace is unavailable");
    return;
  }
  var workspace = r_msg2_main(workspaceClass, "defaultWorkspace", "0x0", "0x0", "0x0", "0x0");
  if (workspace === "0x0") {
    log("Demo Open App: LSApplicationWorkspace.defaultWorkspace returned null");
    return;
  }
  var nsBundle = r_nsstr(bundleID);
  if (nsBundle === "0x0") {
    log("Demo Open App: could not allocate the bundle identifier");
    return;
  }
  try {
    if (!r_responds(workspace, "openApplicationWithBundleID:")) {
      log("Demo Open App: openApplicationWithBundleID: is not available");
      return;
    }
    var result = r_msg2_main(workspace, "openApplicationWithBundleID:", nsBundle, "0x0", "0x0", "0x0");
    log("Demo Open App: requested " + bundleID + " through SpringBoard RemoteCall (" + result + ")");
  } catch (error) {
    log("Demo Open App failed: " + error);
  } finally {
    r_msg2_main(nsBundle, "release", "0x0", "0x0", "0x0", "0x0");
  }
})();
