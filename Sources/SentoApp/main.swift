import AppKit

// If already running, quit the existing instance and exit
let runningApps = NSWorkspace.shared.runningApplications
let myBundleID = Bundle.main.bundleIdentifier ?? "com.desktoppet.sento"
let others = runningApps.filter {
    $0.bundleIdentifier == myBundleID &&
    $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
}
if !others.isEmpty {
    others.forEach { $0.terminate() }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
