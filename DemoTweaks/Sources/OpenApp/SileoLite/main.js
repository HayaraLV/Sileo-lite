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
  if (!r_responds(application, "openURL:options:completionHandler:")) {
    log("Demo Open Settings: UIApplication.openURL:options:completionHandler: is unavailable");
    return;
  }
  var string = r_nsstr(target);
  if (string === "0x0") {
    log("Demo Open Settings: could not allocate the URL string");
    return;
  }
  var url = r_msg2_main(urlClass, "URLWithString:", string, "0x0", "0x0", "0x0");
  if (url === "0x0") {
    r_msg2_main(string, "release", "0x0", "0x0", "0x0", "0x0");
    log("Demo Open Settings: NSURL.URLWithString: returned null for " + target);
    return;
  }
  var options = r_msg2_main(r_class("NSDictionary"), "dictionary", "0x0", "0x0", "0x0", "0x0");
  if (options === "0x0") {
    r_msg2_main(string, "release", "0x0", "0x0", "0x0", "0x0");
    log("Demo Open Settings: could not create URL options");
    return;
  }
  try {
    r_msg2_main(application, "openURL:options:completionHandler:", url, options, "0x0", "0x0");
    log("Demo Open Settings: requested " + target + " via SpringBoard UIApplication.openURL:options:completionHandler:");
  } catch (error) {
    log("Demo Open Settings failed: " + error);
  } finally {
    r_msg2_main(string, "release", "0x0", "0x0", "0x0", "0x0");
  }
})();
