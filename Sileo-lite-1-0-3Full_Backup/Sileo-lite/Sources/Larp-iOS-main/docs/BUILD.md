# Building Larp

Requirements: macOS, full Xcode with an iPhoneOS SDK supporting the project, Python 3, and Apple's command-line tools selected for that Xcode installation. The release was built with Xcode 27.

```sh
./scripts/test-artwork.sh
./scripts/build-larp.sh
```

The build script compiles the `lara` scheme in Release configuration, packages `Payload/Larp.app`, verifies the bundle identifier and ZIP integrity, and writes an unsigned IPA plus SHA-256 to `build/`. Xcode output is in `build/xcodebuild.log`.

You may set `LARP_DERIVED_DATA` to a dedicated derived-data directory. The script replaces only its own `build/Package` staging folder and `build/Larp-unsigned.ipa`.

For Xcode builds, open `lara.xcodeproj` and select the `lara` scheme. Configure your own team and signing as appropriate. No certificates, provisioning profiles, team credentials or automatic signing tools are included.

The GitHub Actions workflow builds and uploads artifacts; it does not publish releases. Local build artifacts and device reports are excluded from the source snapshot.

Packaging uses a plain ZIP with explicit directory entries and excludes AppleDouble files (`._*`), `.DS_Store` and `__MACOSX`. It checks the app directory, Info.plist, executable name and executable permissions.
