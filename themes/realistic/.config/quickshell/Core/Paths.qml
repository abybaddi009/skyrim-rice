pragma Singleton
import QtQuick
import Quickshell

QtObject {
    readonly property string shellDir: String(Quickshell.shellDir).replace(/\/+$/, "")
    readonly property string home: String(Quickshell.env("HOME") || "")
    readonly property string configHome: String(Quickshell.env("XDG_CONFIG_HOME") || (home + "/.config")).replace(/\/+$/, "")
    readonly property string cacheHome: String(Quickshell.env("XDG_CACHE_HOME") || (home + "/.cache")).replace(/\/+$/, "")

    // Repo runs use the config inside the checkout; installed runs use the
    // copies under ~/.config/quickshell with assets under ~/.config/skyrim-rice.
    readonly property bool repoRun: shellDir.endsWith("/themes/realistic/.config/quickshell")
    readonly property string repoRoot: repoRun
        ? shellDir.slice(0, shellDir.length - "/themes/realistic/.config/quickshell".length)
        : ""

    readonly property string storeRoot: configHome + "/skyrim-rice"
    readonly property string themeRoot: repoRun
        ? repoRoot + "/themes/realistic"
        : storeRoot + "/themes/realistic"
    readonly property string assetsRoot: themeRoot + "/assets"
    readonly property string scriptsRoot: repoRun ? repoRoot + "/scripts" : storeRoot + "/scripts"
    readonly property string holdsJson: repoRun
        ? (repoRoot + "/assets/holds.json")
        : (storeRoot + "/holds.json")
    readonly property string overridesJson: storeRoot + "/wallpaper-overrides.json"
    readonly property string cacheRoot: cacheHome + "/skyrim-rice"
    readonly property string waybarRoot: themeRoot + "/.config/waybar"
    readonly property string waybarIconsRoot: waybarRoot + "/icons"
    readonly property string lockframesDir: storeRoot + "/lockframes"
    readonly property string lockAssetsDir: asset("lock")
    readonly property string lockWordwall: asset("lock/wordwall.png")

    function asset(rel) {
        return assetsRoot + "/" + rel
    }

    function script(rel) {
        return scriptsRoot + "/" + rel
    }

    function waybarFile(rel) {
        return waybarRoot + "/" + rel
    }

    function waybarIcon(name) {
        return waybarIconsRoot + "/" + name
    }

    function lockComposite(scene) {
        return lockAssetsDir + "/lock-" + String(scene) + ".png"
    }

    function fileUrl(path) {
        return path.indexOf("file://") === 0 ? path : "file://" + path
    }
}
