import Foundation

/// Bundled acknowledgements. Nothing on the credits screen is fetched from
/// Sileo's servers: the original team endpoint is intentionally not used.
enum SileoCredits {
    static let developer = "HayaraLV"

    private static func entry(_ profile: String, author: String, role: String, link: String) -> GithubSocial {
        GithubSocial(githubProfile: profile, author: author, role: role,
                     twitter: URL(string: link) ?? URL(string: "https://github.com/\(profile)")!)
    }

    static let socials: [GithubSocial] = [
        entry("HayaraLV", author: "HayaraLV", role: "Developer of Sileo-lite",
              link: "https://github.com/HayaraLV"),
        entry("Sileo", author: "Sileo Team & contributors",
              role: "Original UIKit interface, XIBs, storyboard and resources",
              link: "https://github.com/Sileo/Sileo"),
        entry("Ping-2o", author: "Ping-2o",
              role: "lara-f2: kernel R/W, signed profiles and RemoteCall lifecycle",
              link: "https://github.com/Ping-2o/lara-f2"),
        entry("rooootdev", author: "rooootdev & lara contributors",
              role: "Upstream lara: kernel R/W, RemoteCall and JavaScript runtime",
              link: "https://github.com/rooootdev/lara"),
        entry("MinePlayer16", author: "MinePlayer16",
              role: "JavaScript tweak engine (QuickLoader / RepoTweaks) contributions",
              link: "https://github.com/MinePlayer16"),
        entry("Revealer-team", author: "Terminus / Revealer Team",
              role: "Compiler-clone transport and profile field semantics",
              link: "https://github.com/Revealer-team/Terminus"),
        entry("opa334", author: "Lars Fröder (opa334)",
              role: "ChOma and XPF kernel discovery primitives",
              link: "https://github.com/opa334/ChOma"),
        entry("alfiecg24", author: "Alfie CG",
              role: "libgrabkernel2 kernelcache extraction",
              link: "https://github.com/alfiecg24/libgrabkernel2"),
        entry("Siguza", author: "Siguza",
              role: "libkrw kernel read/write API conventions",
              link: "https://github.com/Siguza/libkrw"),
        entry("kolbicz", author: "kolbicz & Cyanide contributors",
              role: "Cyanide feature/UI ports and JavaScript tweak tooling",
              link: "https://github.com/kolbicz/Cyanide"),
        entry("Lumid-Off", author: "Larp-iOS / Larp contributors",
              role: "Native visual core: Gravity 2, Snow, Icon Shapes, Status Clock, Status Bar Colors, Island Glow and AnimeClock",
              link: "https://github.com/Lumid-Off/Larp-iOS"),
        entry("tr3tol", author: "tr3tol / FlexClock",
              role: "Anime character clock artwork and AniTime GIF digits",
              link: "https://github.com/tr3tol/FlexClock"),
        entry("yandevelop", author: "yandevelop",
              role: "AniTime name and original animated lock-screen clock concept",
              link: "https://github.com/yandevelop/AniTime"),
        entry("RomashkaTea", author: "RomashkaTea",
              role: "Fluidity animation tweak logic",
              link: "https://github.com/RomashkaTea/Fluidity"),
        entry("ryannair05", author: "Ryan Nair & contributors",
              role: "Cylinder-Reborn upstream code (retired from Sileo-lite build 13) and bundled Lua effects",
              link: "https://github.com/ryannair05/Cylinder-Reborn"),
        entry("lua", author: "Lua.org / PUC-Rio",
              role: "Embedded Lua 5.5.1",
              link: "https://github.com/lua/lua"),
        entry("RootHide", author: "RootHide",
              role: "RootHideManagerApp",
              link: "https://github.com/RootHide"),
        entry("elihwyma", author: "elihwyma",
              role: "Evander, LNZTreeView, Onboarding and the LNPopupController fork",
              link: "https://github.com/elihwyma"),
        entry("LeoNatan", author: "LeoNatan",
              role: "Original LNPopupController",
              link: "https://github.com/LeoNatan/LNPopupController"),
        entry("hbang", author: "hbang",
              role: "Alderis colour picker",
              link: "https://github.com/hbang/Alderis"),
        entry("evgenyneu", author: "evgenyneu",
              role: "Cosmos star rating view",
              link: "https://github.com/evgenyneu/Cosmos"),
        entry("SwipeCellKit", author: "SwipeCellKit contributors",
              role: "SwipeCellKit swipe actions",
              link: "https://github.com/SwipeCellKit/SwipeCellKit"),
        entry("johnxnguyen", author: "johnxnguyen",
              role: "Down Markdown rendering",
              link: "https://github.com/johnxnguyen/Down"),
        entry("michaeleisel", author: "michaeleisel",
              role: "ZippyJSON JSON parser",
              link: "https://github.com/michaeleisel/ZippyJSON"),
        entry("RepositoryStandards", author: "RepositoryStandards",
              role: "DepictionKit depiction views",
              link: "https://github.com/RepositoryStandards/DepictionKit"),
        entry("jquery", author: "jQuery Foundation & Esprima contributors",
              role: "Esprima 4.0.1 JavaScript parser (BSD-2-Clause)",
              link: "https://github.com/jquery/esprima"),
    ]

    static let fullText = """
    SILEO-LITE — DEVELOPER & THANKS

    DEVELOPER
    HayaraLV — developer and maintainer of Sileo-lite.
    https://github.com/HayaraLV
    Support: all devices on iOS 27.0–27.2.1. Tested on iPhone 16 Pro and iPhone 14 Pro (both iOS 27.2.1).


    ORIGINAL INTERFACE
    The UIKit controllers, XIBs, storyboard and resources come from Sileo by the Sileo Team and contributors.
    https://github.com/Sileo/Sileo

    Sileo team and source contributors include CoolStar, Amy While, Skitty, Serena, Jamie Bishop and others.
    Only the interface was adapted to Sileo-lite. Sileo's package-manager backend is not part of this application.


    KERNEL R/W, REMOTECALL AND JAVASCRIPT RUNTIME
    lara-f2 — Ping-2o and contributors
    Fork maintainer Ping-2o: libkrw F2 backend integration, wide-VA/MTE pointer handling, profile-driven ANE templates, compiler-clone transport, lifecycle and respring fixes, signed device profiles.
    https://github.com/Ping-2o/lara-f2
    https://github.com/Ping-2o/ios-offsets-db
    lara-f2 is distributed under the GNU Affero General Public License v3.0.

    lara — rooootdev and contributors
    Main developer rooootdev; contributions from wh1te4ever (kernel-exploit helper), Duy Tran (RemoteCall improvements), AppInstalleriOS (offsets), jailbreak.party (dirtyZero), lunginspector (frontend), Jurre, neon (respring, zipmgr, passcode themes), Skadz (respring method), hxhlb, leminlimez (Cowabunga tweaks), 0xjohnny (OTA blocker), opa334 (ChOma/XPF) and AlfieCG (libgrabkernel2).
    https://github.com/rooootdev/lara

    JavaScript tweak engine — MinePlayer16
    JavaScriptCore tweak runner and the QuickLoader / RepoTweaks bridge used by the runtime come from lara's JavaScript engine, contributed by MinePlayer16.
    https://github.com/MinePlayer16

    Terminus / Revealer Team
    The compiler-clone transport and profile field semantics are adapted from Terminus. The derived code is under GPL-3.0.
    The Terminus demo's SpringBoard overlay window and Core Animation approach informed Sileo-lite's own Sileo Orbit implementation.
    Credits: 0xjohnny (ANE exploit), ecc521 (freed-page KASLR resolver), forcequit (RemoteCall), htrowii (ANE research), weezerOSINT and Zword (tooling), Alfie CG (libgrabkernel2), opa334 (ChOma/XPF/Dopamine), wh1te4ever and Siguza (libkrw).
    https://github.com/Revealer-team/Terminus

    Cyanide — kolbicz and contributors
    Feature and UI ports, including JavaScript tweak tooling, are adapted from Cyanide under AGPL-3.0.
    Credits: opa334 (ChOma/XPF), wh1te4ever, rooootdev/lara, kolbicz, d1y/cyanide-ios, hxhlb (iPad Dock), tomt000, rpetrich (Powercuff), Julio Verne (Gravity), leminlimez (Nugget) and the Cyanide contributors.
    https://github.com/kolbicz/Cyanide

    Larp-iOS / Larp contributors — native visual core
    Gravity 2 (CoreMotion/NSInvocation), Home Snow, Icon Shapes, Status Clock, Status Bar Colors, Island Glow, TweakLoader and AnimeClock are adapted from Larp-iOS. Experimental Icon Bounce and Cylinder code remains in the upstream tree but is retired from the Sileo-lite public tweak set and JS bridge as of build 13. The upstream AnimeClock implementation was inspired by FlexClock; the bundled digit GIFs are attributed below.
    https://github.com/Lumid-Off/Larp-iOS

    FlexClock — tr3tol
    AniTime uses the FlexClock anime digit GIF artwork. The artwork is not covered by the FlexClock source license and remains the property of its respective authors; the original GIF files and provenance are preserved. https://github.com/tr3tol/FlexClock
    Upstream source: GNU GPL v3.0. Artwork: tr3tol/FlexClock, commit d83bab703d5ea2b99c4cbbc574a1ad53b43e4d55.

    AniTime — yandevelop
    The AniTime name and original animated lock-screen character clock concept are credited to yandevelop. This implementation is based on Larp's AnimeClock core and FlexClock artwork. https://github.com/yandevelop/AniTime

    Fluidity — RomashkaTea
    Animation-speed tweak logic is adapted from Fluidity under GPL-3.0.
    https://github.com/RomashkaTea/Fluidity

    Cylinder-Reborn and Cylinder
    Upstream feature/tweak logic, bundled Lua effects and UI adapted from Cylinder-Reborn by Ryan Nair (ryannair05), originally Cylinder by Reed Weichler (rweichler), under MIT. The Cylinder demo was retired from the public Sileo-lite tweak set in build 13; this credit is kept for the retained upstream sources.
    Bundled script contributors: Beta382, JGTweaks, KnifeOfPi, Qaanol, ViktorX11, cylgom, gertab, r_idn and supermamon.
    Embedded Lua 5.5.1 is Copyright (c) 1994-2026 Lua.org, PUC-Rio, MIT.
    https://github.com/ryannair05/Cylinder-Reborn

    Additional engine libraries and references
    ChOma and XPF — Lars Fröder (opa334), MIT.
    libgrabkernel2 — Alfie CG, MIT.
    libkrw — Siguza and contributors.
    RootHideManagerApp — RootHide, MIT.
    The public CVE-2026-132412 writeup by willenborg.dev (https://willenborg.dev/blog/missed-a-spot/) is the reference for the KASLR slide technique used by the engine.
    ClearSword by TheRealClarity is credited by upstream lara as a style reference for exploitation documentation.

    License texts included with the lara source cover AGPL-3.0, GPL-3.0 and MIT components. RootHideManagerApp, ChOma, XPF and libgrabkernel2 notices are kept in the lara licenses directory.


    INTERFACE AND RUNTIME LIBRARIES
    Sileo Team and contributors — original Sileo UIKit interface.
    elihwyma — Evander networking, LNZTreeView, Onboarding and the Sileo fork of LNPopupController.
    LeoNatan — original LNPopupController.
    hbang — Alderis colour picker, Apache-2.0.
    evgenyneu — Cosmos star rating view.
    SwipeCellKit contributors — SwipeCellKit.
    johnxnguyen — Down Markdown rendering.
    michaeleisel — ZippyJSON parser.
    RepositoryStandards — DepictionKit.
    jQuery Foundation and Esprima contributors — Esprima 4.0.1, BSD-2-Clause.

    These libraries retain their own copyrights and licenses. Their full notices are distributed with their source packages.


    Sileo-lite is an independent project by HayaraLV. Third-party names and trademarks belong to their respective owners. No third-party project endorses Sileo-lite.
    """
}
