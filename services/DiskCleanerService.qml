pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Reclaimable disk space for the Disk Cleaner panel.
 *
 * scripts/diskCleaner/cleaner.py measures each category (package cache, AUR
 * build folders, Docker, developer caches, Trash, ...) and cleans the ones
 * asked for. Categories are grouped into three tiers by what deleting them
 * costs: "safe" leftovers nothing uses, caches that "rebuild" on next use, and
 * things to "look" at first. System categories run in one pkexec call, so the
 * password is asked once.
 */
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/diskCleaner/cleaner.py")

    // What each category is, in the cleaner's ids. A category the scan does not
    // return is absent or empty on this machine and is not shown.
    readonly property var meta: ({
            "aur": { label: "AUR build folders", tier: "safe", icon: "construction" },
            "pacman": { label: "Package cache", tier: "safe", icon: "deployed_code" },
            "coredumps": { label: "Crash dumps", tier: "safe", icon: "bug_report" },
            "journal": { label: "Systemd journal", tier: "safe", icon: "receipt_long" },
            "thumbnails": { label: "Thumbnails", tier: "safe", icon: "image" },
            "docker-build": { label: "Docker build cache", tier: "rebuild", icon: "build" },
            "docker-images": { label: "Unused Docker images", tier: "rebuild", icon: "layers" },
            "pnpm": { label: "pnpm store", tier: "rebuild", icon: "code" },
            "npm": { label: "npm cache", tier: "rebuild", icon: "code" },
            "go-build": { label: "Go build cache", tier: "rebuild", icon: "code" },
            "firefox": { label: "Firefox cache", tier: "rebuild", icon: "public" },
            "trash": { label: "Trash", tier: "look", icon: "delete" },
            "orphans": { label: "Orphaned packages", tier: "look", icon: "package_2" }
        })

    readonly property var tiers: [
        {
            key: "safe",
            title: "Old files and logs",
            description: "Clears cached files and diagnostics. Installed apps stay in place.",
            icon: "verified"
        },
        {
            key: "rebuild",
            title: "App and build caches",
            description: "Apps may need to download files or rebuild caches on next use.",
            icon: "update"
        },
        {
            key: "look",
            title: "Review carefully",
            description: "Check for files or packages you still need before removing them.",
            icon: "visibility"
        }
    ]

    property bool scanning: false
    property bool cleaning: false
    readonly property bool busy: root.scanning || root.cleaning
    property bool scanned: false
    property string error: ""

    property real diskUsed: 0
    property real diskTotal: 0
    // [{ id, label, tier, icon, size, count, unit, root, items: [{ name, meta, size }], more }]
    property var categories: []
    // Category id → will be cleaned. Safe leftovers start switched on.
    property var selection: ({})

    readonly property var selectedCategories: root.categories.filter(c => root.selection[c.id])
    readonly property real selectedBytes: root.selectedCategories.reduce((sum, c) => sum + c.size, 0)
    readonly property int selectedRootCount: root.selectedCategories.filter(c => c.root).length

    signal finished(string message, string warning)

    function categoriesIn(tier: string): var {
        return root.categories.filter(c => c.tier === tier).sort((a, b) => b.size - a.size);
    }

    function setSelected(id: string, on: bool): void {
        const next = Object.assign({}, root.selection);
        next[id] = on;
        root.selection = next;
    }

    function setTierSelected(tier: string, on: bool): void {
        const next = Object.assign({}, root.selection);
        for (const c of root.categoriesIn(tier))
            next[c.id] = on;
        root.selection = next;
    }

    function scan(): void {
        if (root.busy)
            return;
        root.error = "";
        root.scanning = true;
        scanProc.running = true;
    }

    function scanFailed(): void {
        root.error = cleanRun.active ? "Could not verify the cleanup" : "The scan didn't finish";
        cleanRun.active = false;
    }

    // Cleans the selected categories: system ones first, behind one password
    // prompt, then the user's own. Rescans afterwards and reports the space freed.
    function clean(): void {
        if (root.busy || root.error || root.selectedBytes <= 0)
            return;
        cleanRun.before = root.diskUsed;
        cleanRun.userIds = root.selectedCategories.filter(c => !c.root).map(c => c.id);
        cleanRun.rootIds = root.selectedCategories.filter(c => c.root).map(c => c.id);
        cleanRun.rootSkipped = false;
        cleanRun.failed = false;
        cleanRun.active = true;
        root.cleaning = true;
        if (cleanRun.rootIds.length > 0) {
            rootProc.command = ["pkexec", "/usr/bin/python3", root.script, "clean-root", ...cleanRun.rootIds];
            rootProc.running = true;
        } else {
            root.cleanUser();
        }
    }

    function cleanUser(): void {
        if (cleanRun.userIds.length > 0) {
            userProc.command = ["python3", root.script, "clean", ...cleanRun.userIds];
            userProc.running = true;
        } else {
            root.cleanDone();
        }
    }

    function cleanDone(): void {
        root.cleaning = false;
        root.scan();
    }

    function formatBytes(bytes: real): string {
        if (bytes < 1024)
            return `${bytes} B`;
        const gib = bytes / 1024 / 1024 / 1024;
        if (gib >= 1)
            return `${gib.toFixed(1)} GiB`;
        const mib = bytes / 1024 / 1024;
        return mib >= 1 ? `${Math.round(mib)} MiB` : `${Math.round(bytes / 1024)} KiB`;
    }

    QtObject {
        id: cleanRun

        property bool active: false
        property real before: 0
        property var userIds: []
        property var rootIds: []
        property bool rootSkipped: false
        property bool failed: false
    }

    Process {
        id: scanProc

        command: ["python3", root.script, "scan"]
        stdout: StdioCollector {
            onStreamFinished: {
                let result;
                try {
                    result = JSON.parse(this.text);
                } catch (error) {
                    root.scanFailed();
                    return;
                }
                const firstScan = !root.scanned;
                root.diskUsed = result.disk.used;
                root.diskTotal = result.disk.total;
                root.categories = result.categories.filter(c => root.meta[c.id]).map(c => Object.assign({}, c, root.meta[c.id]));
                const next = {};
                for (const c of root.categories)
                    next[c.id] = firstScan ? c.tier === "safe" : (root.selection[c.id] ?? c.tier === "safe");
                root.selection = next;
                root.scanned = true;

                if (cleanRun.active) {
                    cleanRun.active = false;
                    const freed = Math.max(0, cleanRun.before - root.diskUsed);
                    const done = freed > 0 ? `Freed ${root.formatBytes(freed)}` : "No space freed";
                    if (cleanRun.failed)
                        root.finished(done, "Some items could not be removed.");
                    else if (cleanRun.rootSkipped)
                        root.finished(cleanRun.userIds.length ? done : "Cleanup canceled", "System items were skipped.");
                    else
                        root.finished(done, "");
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("[DiskCleaner]", line)
        }
        onExited: exitCode => {
            root.scanning = false;
            if (exitCode !== 0 && !root.error)
                root.scanFailed();
        }
    }

    Process {
        id: rootProc

        stderr: SplitParser {
            onRead: line => console.warn("[DiskCleaner]", line)
        }
        // 126: the password prompt was dismissed; 127: not authorised.
        onExited: exitCode => {
            cleanRun.rootSkipped = exitCode === 126 || exitCode === 127;
            cleanRun.failed = exitCode !== 0 && !cleanRun.rootSkipped;
            root.cleanUser();
        }
    }

    Process {
        id: userProc

        stderr: SplitParser {
            onRead: line => console.warn("[DiskCleaner]", line)
        }
        onExited: exitCode => {
            if (exitCode !== 0)
                cleanRun.failed = true;
            root.cleanDone();
        }
    }
}
