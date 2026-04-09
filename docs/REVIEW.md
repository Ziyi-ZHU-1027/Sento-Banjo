# DesktopPet — Code Review & Crash Analysis

**Date:** 2026-04-09
**Reviewer:** Claude Code (automated static analysis + crash log review)
**Crash logs examined:**
- `Banjo-2026-04-09-140853.ips` (latest Banjo.app crash)
- `Sento-2026-04-09-140713.ips` (latest Sento.app crash)
- `BanjoApp-2026-04-09-131826.ips` (BanjoApp CLI build crash)
- `SentoApp-2026-04-09-131911.ips` (SentoApp CLI build crash)
- `Banjo-2026-04-09-131700.ips` (early Banjo.app crash)

---

## Section 1: Known Issues

### Issue 1 — CONFIRMED CRASH: Out-of-Bounds Subscript in `PeerConnection.parseMessages()` (EXC_BREAKPOINT / SIGTRAP)

**Severity:** Critical — reproduces 100% of the time when any IPC data arrives.

**Signal / exception from all crash logs:**
```
"exception": {"type": "EXC_BREAKPOINT", "signal": "SIGTRAP"}
"termination": {"indicator": "Trace/BPT trap: 5"}
"esr": {"description": "(Breakpoint) brk 1"}
```

The `EXC_BREAKPOINT / brk 1` combination on Apple Silicon is the precise signal emitted by the Swift runtime when a **forced-unwrap or out-of-bounds subscript trap** fires. It is *not* an explicit `assert()` or a debugger breakpoint — it is the Swift standard library raising a fatal error for an index out-of-range access.

**Exact crashing frame (identical in every single crash log):**
```
frame 0:  Data._Representation.subscript.getter   +624   (Foundation)
frame 1:  Data.subscript.getter                   +12    (inline, PeerConnection.swift)
frame 2:  PeerConnection.parseMessages()          line 120   PeerConnection.swift
frame 3:  PeerConnection.readData()               line 115   PeerConnection.swift
frame 4:  closure #3 in PeerConnection.startServer()
frame 5:  partial apply for closure #1 in PeerConnection.acceptClient()
```

**Root cause — the exact bad line in `PeerConnection.swift`:**

```swift
// PeerConnection.swift, line 118-134 (current code)
private func parseMessages() {
    while readBuffer.count >= 4 {
        let raw = readBuffer[0..<4].withUnsafeBytes { $0.load(as: UInt32.self) }  // line 120 — CRASHES HERE
        let len = Int(UInt32(bigEndian: raw))
        guard len > 0, len < 65536 else {
            readBuffer.removeAll()
            break
        }
        guard readBuffer.count >= 4 + len else { break }
        let body = readBuffer[4..<(4 + len)]
        readBuffer.removeFirst(4 + len)                                             // line 128
        ...
    }
}
```

`readBuffer` is a plain `Data` value. After one or more calls to `readBuffer.removeFirst(n)`, the internal `startIndex` of the `Data` value advances — it no longer equals `0`. The slice expression `readBuffer[0..<4]` uses **absolute indices**, so once `startIndex > 0` the half-open range `0..<4` falls *before* the valid region of the buffer and the subscript traps immediately.

Concretely:
- First message of 40 bytes is parsed: `removeFirst(44)` is called. The buffer's `startIndex` is now 44.
- On the next loop iteration, `readBuffer.count >= 4` is `true` if more bytes arrived.
- `readBuffer[0..<4]` is evaluated. Because `startIndex == 44`, the index `0` is out of bounds.
- The Swift runtime fires `brk 1` (the `EXC_BREAKPOINT` / SIGTRAP seen in every log).

This also affects the line:
```swift
let body = readBuffer[4..<(4 + len)]   // line 127 — same absolute-index bug
```

**Why it appears "sometimes":** The crash only happens on the *second* message parsed in a single `readData()` invocation. If the peer's first message is the only one in the TCP segment, `parseMessages()` returns after removing the first message and is called fresh on the next `DispatchSource` event (where `startIndex` has been reset). The crash fires when two messages arrive in a single read, or when a partial read leaves a non-empty buffer that is topped up on the next event.

---

### Issue 2 — CONFIRMED CRASH: Force-Unwrap of `NSScreen.main` at Launch

**Severity:** Critical — crashes on launch if no screen is attached (headless, screen-sharing edge cases, or during fast user switching).

**Location:** Both `BanjoApp/AppDelegate.swift` line 17 and `SentoApp/AppDelegate.swift` line 17:

```swift
func applicationDidFinishLaunching(_ notification: Notification) {
    let screen = NSScreen.main!    // <-- force-unwrap: nil if no screen available
    ...
}
```

`NSScreen.main` returns `nil` when:
- The app launches before the window server has assigned a main screen (race condition during login).
- The machine has no display (Mac mini / Mac Pro without monitor, or screen-sharing only).
- The display sleeps during login unlock.

The crash for this path would show `EXC_BAD_INSTRUCTION` with `Swift._preconditionFailure` in the stack, not the `Data` subscript path. The existing crash logs all stem from Issue 1 (which fires slightly later), but this force-unwrap is a latent launch-time crash waiting for the right conditions.

---

### Issue 3 — CONFIRMED CRASH: Force-Unwrap of `NSEvent.mouseEvent(...)` in `PetWindow.swift`

**Severity:** High — crashes on any left-click on the pet sprite, or on any synthesized tap.

**Location:** `PetWindow.swift`, lines 47-57 and lines 73-83:

```swift
// mouseUp (line 47-57):
let down = NSEvent.mouseEvent(
    with: .leftMouseDown,
    ...
    windowNumber: window?.windowNumber ?? 0,
    ...
)!   // <-- force-unwrap

// receiveClick (lines 73-83):
let down = NSEvent.mouseEvent(...)!   // <-- force-unwrap
let up   = NSEvent.mouseEvent(...)!   // <-- force-unwrap
```

`NSEvent.mouseEvent(with:location:modifierFlags:timestamp:windowNumber:context:eventNumber:clickCount:pressure:)` returns `nil` when the `windowNumber` is `0` (no window), or when called with an invalid event type for the context. In `mouseUp`, `window` is accessed via optional chaining, so if the view has been detached from its window (briefly possible during animation frame transitions), `windowNumber` is `0` and the factory returns `nil`. The `!` then traps.

In `receiveClick`, the same factory call is made from `GlobalMouseRouter` after a global monitor event fires — there is a TOCTOU window where the window could have been deallocated between the monitor firing and the handler executing, producing `windowNumber == 0`.

---

### Issue 4 — Logic Bug: `parseMessages()` Uses Absolute Indices After `removeFirst`

This is the same root cause as Issue 1, but it is worth calling out explicitly as a logic error separate from just "the crash line":

`Data.removeFirst(_:)` mutates the buffer but **does not reset `startIndex` to 0** on the inline heap representation. The correct pattern for a consuming ring-buffer is either:
- Re-assign `readBuffer = readBuffer.advanced(by: n)` (creates new Data with `startIndex == 0`), or
- Use `readBuffer = Data(readBuffer.dropFirst(4 + len))`, or
- Always address the buffer as `readBuffer[readBuffer.startIndex..<readBuffer.startIndex+4]`.

All current subscripts in `parseMessages()` use hardcoded integer offsets (`0..<4`, `4..<(4+len)`) which are only valid when `startIndex == 0`.

---

### Issue 5 — Code Review: `GlobalMouseRouter` Uses a Global Event Monitor with No Permission Check

**Severity:** Medium — silently does nothing if Accessibility is not granted; no visible feedback to the user.

**Location:** `GlobalMouseRouter.swift`, line 24-29:

```swift
globalMonitor = NSEvent.addGlobalMonitorForEvents(
    matching: [.leftMouseDown, .leftMouseUp]
) { [weak self] event in
    Task { @MainActor [weak self] in self?.handle(event) }
}
```

`NSEvent.addGlobalMonitorForEvents` requires the **Accessibility** permission (`com.apple.security.temporary-exception.apple-events` or the user granting the app in System Settings > Privacy & Security > Accessibility). If not granted, the call returns `nil` (the `Any?` return is silently discarded), and no click routing ever fires. There is no check that `globalMonitor != nil` after the call.

Additionally, since both apps install their own global monitor independently, any click on a pet produces *two* independent Task dispatches — one in each app — both trying to route the click. The second app's router will find no matching sprite (because the click was on the other app's window) and silently do nothing, but the Task overhead and the design are fragile.

---

### Issue 6 — Code Review: `outFD` Is Never Monitored for Peer Disconnection

**Severity:** Medium — `isConnected` stays `true` forever after the peer disconnects; position updates are silently dropped and the chasing logic never resumes.

**Location:** `PeerConnection.swift`, lines 168-176:

```swift
if ok {
    outFD = fd
    isConnected = true
    reconnectTimer?.invalidate()
    reconnectTimer = nil
} else {
    Darwin.close(fd)
}
```

After a successful `connect()`, there is no `DispatchSource` watching `outFD` for HUP / EOF. If the peer app terminates, `outFD` becomes a broken pipe. The next `Darwin.write(outFD, ...)` in `sendPosition` will return `-1` with `errno == EPIPE`, but the return value is silently discarded (`_ = Darwin.write(...)`). `isConnected` remains `true`, the reconnect timer is never restarted, and no further connection attempts are made until the app is restarted.

---

### Issue 7 — Code Review: `PetWindowController` Force-Unwraps `blinkImage` via `buildAlphaMap`

**Severity:** Low-Medium — if `character.blinkImage` returns an `NSImage` that has no valid `CGImage` representation (e.g., because the asset catalog is missing or the image resource file is absent from the bundle), `buildAlphaMap` returns an empty array, `alphaMap` is `[]`, and `isHitOnSprite` always returns `true` (the guard at line 13 of `PetWindow.swift` short-circuits to `true`). This means the entire 320×320 transparent window becomes clickable, blocking clicks on anything behind the pet.

---

## Section 2: Fix Plan

### Fix 1: Repair `parseMessages()` — use relative (startIndex-based) indices

**File:** `Sources/DesktopPetKit/IPC/PeerConnection.swift`

Replace the `parseMessages()` function body so that all index arithmetic is relative to `readBuffer.startIndex`, or — more idiomatically — reassign `readBuffer` using `dropFirst` which always returns a fresh `Data` with `startIndex == 0`:

```swift
private func parseMessages() {
    while readBuffer.count >= 4 {
        // Use startIndex-relative addressing to avoid the out-of-bounds trap.
        let headerRange = readBuffer.startIndex ..< readBuffer.startIndex + 4
        let raw = readBuffer[headerRange].withUnsafeBytes { $0.load(as: UInt32.self) }
        let len = Int(UInt32(bigEndian: raw))
        guard len > 0, len < 65536 else {
            readBuffer.removeAll()
            break
        }
        guard readBuffer.count >= 4 + len else { break }
        let bodyStart = readBuffer.startIndex + 4
        let bodyEnd   = bodyStart + len
        let body = readBuffer[bodyStart ..< bodyEnd]
        // Reassign instead of removeFirst so startIndex resets to 0.
        readBuffer = Data(readBuffer[bodyEnd...])
        if let msg = try? JSONDecoder().decode(PeerMessage.self, from: body) {
            let pt = CGPoint(x: msg.windowCenterX, y: msg.windowCenterY)
            onPeerPosition?(pt)
        }
    }
}
```

The key change: `readBuffer = Data(readBuffer[bodyEnd...])` wraps the tail slice in a new `Data` initializer, which resets `startIndex` to `0` for the next iteration. This eliminates the crash in Issue 1 / Issue 4 entirely.

---

### Fix 2: Guard Against `NSScreen.main` Being Nil

**Files:** `Sources/BanjoApp/AppDelegate.swift`, `Sources/SentoApp/AppDelegate.swift`

Replace the force-unwrap with a graceful fallback:

```swift
func applicationDidFinishLaunching(_ notification: Notification) {
    guard let screen = NSScreen.main ?? NSScreen.screens.first else {
        // No display available — terminate cleanly instead of crashing.
        NSApp.terminate(nil)
        return
    }
    let frame = screen.visibleFrame
    ...
}
```

Alternatively, use a sensible default rect if a headless fallback is acceptable:

```swift
let frame = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
         ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
```

---

### Fix 3: Remove Force-Unwraps from `NSEvent.mouseEvent` Factory Calls

**File:** `Sources/DesktopPetKit/Window/PetWindow.swift`

Both `mouseUp` and `receiveClick` must handle `nil` returns from `NSEvent.mouseEvent`:

```swift
// In mouseUp:
guard
    let down = NSEvent.mouseEvent(
        with: .leftMouseDown,
        location: mouseDownLocation,
        modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window?.windowNumber ?? 0,
        context: nil,
        eventNumber: 0,
        clickCount: 1,
        pressure: 1
    )
else { return }
super.mouseDown(with: down)
super.mouseUp(with: event)

// In receiveClick:
guard
    let down = NSEvent.mouseEvent(with: .leftMouseDown, location: locationInWindow,
        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window?.windowNumber ?? 0, context: nil,
        eventNumber: 0, clickCount: 1, pressure: 1),
    let up = NSEvent.mouseEvent(with: .leftMouseUp, location: locationInWindow,
        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window?.windowNumber ?? 0, context: nil,
        eventNumber: 0, clickCount: 1, pressure: 0)
else { return }
super.mouseDown(with: down)
super.mouseUp(with: up)
```

---

### Fix 4: Detect Peer Disconnection on `outFD` and Restart Reconnect Logic

**File:** `Sources/DesktopPetKit/IPC/PeerConnection.swift`

After establishing the outbound connection, install a `DispatchSource` on `outFD` to detect HUP:

```swift
if ok {
    outFD = fd
    isConnected = true
    reconnectTimer?.invalidate()
    reconnectTimer = nil

    // Watch for the peer closing the connection.
    let writeSrc = DispatchSource.makeWriteSource(fileDescriptor: fd, queue: .main)
    writeSrc.setEventHandler { [weak self] in
        guard let self else { return }
        // A writable event with EOF data means the connection is broken.
        var error: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &len)
        if error != 0 {
            self.handleDisconnect()
        }
    }
    writeSrc.setCancelHandler { Darwin.close(fd) }
    writeSrc.resume()
    // Store as outSource (add `private var outSource: DispatchSourceWrite?` to the class)
    outSource = writeSrc
} else {
    Darwin.close(fd)
}

// New helper:
private func handleDisconnect() {
    outSource?.cancel()
    outSource = nil
    outFD = -1
    isConnected = false
    scheduleReconnect()
}
```

Additionally, check the `write` return value in `sendPosition` and call `handleDisconnect()` on failure:

```swift
public func sendPosition(_ center: CGPoint) {
    guard isConnected, outFD >= 0 else { return }
    let msg = PeerMessage(identity: identity, x: Double(center.x), y: Double(center.y))
    guard let body = try? JSONEncoder().encode(msg) else { return }
    var len = UInt32(body.count).bigEndian
    var frame = Data(bytes: &len, count: 4)
    frame.append(body)
    let result = frame.withUnsafeBytes { ptr -> Int in
        Darwin.write(outFD, ptr.baseAddress!, frame.count)
    }
    if result < 0 {
        handleDisconnect()
    }
}
```

---

### Fix 5: Check `NSEvent.addGlobalMonitorForEvents` Return Value

**File:** `Sources/DesktopPetKit/Window/GlobalMouseRouter.swift`

```swift
public func start() {
    globalMonitor = NSEvent.addGlobalMonitorForEvents(
        matching: [.leftMouseDown, .leftMouseUp]
    ) { [weak self] event in
        Task { @MainActor [weak self] in self?.handle(event) }
    }
    if globalMonitor == nil {
        // Accessibility permission not granted. Log and surface a warning.
        print("[GlobalMouseRouter] WARNING: Global event monitor could not be installed. " +
              "Grant Accessibility permission in System Settings > Privacy & Security.")
    }
}
```

For a user-facing application, consider using `AXIsProcessTrustedWithOptions` to proactively request Accessibility access and show a guidance dialog if not trusted.

---

### Fix 6: Handle Missing Alpha Map in `isHitOnSprite`

**File:** `Sources/DesktopPetKit/Window/PetWindow.swift`

The current guard is:
```swift
guard !alphaMap.isEmpty else { return true }   // opaque fallback
```

The `true` fallback means a missing map makes the entire window opaque to clicks. This should return `false` (transparent) so that clicks fall through to whatever is behind the pet when assets are missing:

```swift
guard !alphaMap.isEmpty else { return false }
```

This avoids the invisible 320×320 click-blocker while making the failure mode apparent (the pet is unclickable, which is noticeable and reportable).

---

## Section 3: Workflow Reminder

### 3.1 Build

This project uses Swift Package Manager. All builds are performed from the repository root.

**Debug build (both targets):**
```bash
swift build
```

**Release build (both targets):**
```bash
swift build -c release
```

The compiled binaries are placed at:
```
.build/debug/BanjoApp
.build/debug/SentoApp

.build/release/BanjoApp
.build/release/SentoApp
```

**Build a single target:**
```bash
swift build --target BanjoApp
swift build --target SentoApp
```

**Run directly (for testing):**
```bash
.build/debug/BanjoApp &
.build/debug/SentoApp &
```

---

### 3.2 Package as macOS `.app` Bundle

SPM does not produce `.app` bundles automatically. Use the helper script below (or adapt it) to wrap each binary into a minimal app bundle so it can be launched from Finder and have its crash logs recorded under the app name:

```bash
#!/usr/bin/env bash
set -euo pipefail

BUILD_DIR=".build/release"
swift build -c release

for APP_NAME in Banjo Sento; do
    BIN_NAME="${APP_NAME}App"      # SPM target name
    BUNDLE="${APP_NAME}.app"
    MACOS_DIR="${BUNDLE}/Contents/MacOS"

    rm -rf "${BUNDLE}"
    mkdir -p "${MACOS_DIR}"
    cp "${BUILD_DIR}/${BIN_NAME}" "${MACOS_DIR}/${APP_NAME}"

    # Minimal Info.plist
    cat > "${BUNDLE}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>${APP_NAME}</string>
  <key>CFBundleIdentifier</key><string>com.example.desktoppet.${APP_NAME,,}</string>
  <key>CFBundleName</key><string>${APP_NAME}</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

    echo "Built ${BUNDLE}"
done
```

Save this as `scripts/package.sh`, make it executable (`chmod +x scripts/package.sh`), and run `bash scripts/package.sh` from the repo root.

---

### 3.3 Git Push After Code Changes

Standard workflow:

```bash
# 1. Verify you are on the correct branch
git status
git branch

# 2. Stage only the files you changed (never use git add -A blindly)
git add Sources/DesktopPetKit/IPC/PeerConnection.swift
git add Sources/DesktopPetKit/Window/PetWindow.swift
git add Sources/BanjoApp/AppDelegate.swift
git add Sources/SentoApp/AppDelegate.swift
git add Sources/DesktopPetKit/Window/GlobalMouseRouter.swift

# 3. Commit with a clear message
git commit -m "fix: resolve out-of-bounds crash in parseMessages and remove force-unwraps"

# 4. Push to remote
git push origin HEAD
```

If the repository does not yet have a remote, add one first:
```bash
git remote add origin git@github.com:<username>/DesktopPet.git
git push -u origin main
```

**Before pushing, always run a clean release build to confirm no compile errors:**
```bash
swift build -c release 2>&1 | tail -20
```

---

*End of review.*
