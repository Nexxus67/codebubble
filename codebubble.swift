// codebubble: select code in an IDE -> comic speech bubble explains it (Haiku via your `claude` CLI).
// Build: swiftc -O codebubble.swift -o codebubble   Run: ./codebubble   Test: ./codebubble --demo 'code'
// Needs Accessibility permission for the terminal you run it from.
import Cocoa
import ApplicationServices

let workDir = NSHomeDirectory() + "/.codebubble" // fixed cwd: `claude --resume` only finds sessions from the same dir
let system = "You explain selected code snippets in at most 3 short plain sentences. You only see the snippet and a window title, never the rest of the project. If something can't be known from the snippet, say so instead of guessing."
let ides = ["com.microsoft.VSCode", "com.todesktop.", "dev.zed.Zed", "com.apple.dt.Xcode", "com.jetbrains."]

final class BubbleView: NSView {
    override func draw(_ r: NSRect) {
        let t = Bubble.tail
        let body = NSBezierPath(roundedRect: NSRect(x: 1.5, y: t, width: bounds.width - 3, height: bounds.height - t - 1.5), xRadius: 12, yRadius: 12)
        NSColor.white.setFill(); body.fill()
        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: 26, y: t)); tail.line(to: NSPoint(x: 14, y: 0)); tail.line(to: NSPoint(x: 44, y: t))
        NSColor.white.setFill(); tail.fill()
        NSColor.black.setStroke(); body.lineWidth = 2.5; body.stroke(); tail.lineWidth = 2.5; tail.stroke()
        let gap = NSBezierPath(); gap.move(to: NSPoint(x: 27.5, y: t)); gap.line(to: NSPoint(x: 42.5, y: t))
        NSColor.white.setStroke(); gap.lineWidth = 3.5; gap.stroke() // hides the body outline across the tail opening
    }
}

final class Bubble: NSPanel {
    static let w: CGFloat = 340, tail: CGFloat = 14
    let label = NSTextField(wrappingLabelWithString: "")
    let button = NSButton(title: "Do you want to ask more?", target: nil, action: nil)
    var onAsk: () -> Void = {}

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; level = .floating; hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let v = BubbleView(); contentView = v
        label.font = NSFont(name: "Comic Sans MS", size: 13) ?? .systemFont(ofSize: 13)
        label.textColor = .black
        button.bezelStyle = .rounded; button.target = self; button.action = #selector(ask)
        v.addSubview(label); v.addSubview(button)
    }
    @objc func ask() { onAsk() }

    func show(_ text: String, canAsk: Bool, at p: NSPoint) {
        label.stringValue = text; button.isEnabled = canAsk
        let lw = Bubble.w - 24, t = Bubble.tail
        let lh = ceil(label.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: lw, height: 10000)).height)
        let h = t + 12 + 26 + 8 + lh + 12
        button.frame = NSRect(x: 12, y: t + 12, width: lw, height: 26)
        label.frame = NSRect(x: 12, y: t + 12 + 26 + 8, width: lw, height: lh)
        // tail tip sits at (14,0) in view coords, so put it just above the cursor
        var o = NSPoint(x: p.x - 14, y: p.y + 6)
        if let s = NSScreen.screens.first(where: { $0.frame.contains(p) })?.visibleFrame {
            o.x = min(max(o.x, s.minX), s.maxX - Bubble.w); o.y = min(o.y, s.maxY - h)
        }
        setFrame(NSRect(origin: o, size: NSSize(width: Bubble.w, height: h)), display: true)
        contentView?.needsDisplay = true
        orderFrontRegardless()
    }
}

func attr(_ e: AXUIElement, _ k: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil
}

var primed = Set<pid_t>()
func selection() -> (String, String)? {
    guard let a = NSWorkspace.shared.frontmostApplication, let id = a.bundleIdentifier,
          ides.contains(where: { id.hasPrefix($0) }) else { return nil }
    let app = AXUIElementCreateApplication(a.processIdentifier)
    if primed.insert(a.processIdentifier).inserted { // Electron only exposes its AX tree when asked
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }
    guard let f = attr(app, kAXFocusedUIElementAttribute), let s = attr(f as! AXUIElement, kAXSelectedTextAttribute) as? String else { return nil }
    let title = (attr(app, kAXFocusedWindowAttribute).flatMap { attr($0 as! AXUIElement, kAXTitleAttribute) } as? String) ?? ""
    return (s, title)
}

func explain(_ text: String, title: String, done: @escaping (String, String?) -> Void) {
    DispatchQueue.global().async {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["claude", "-p", "--model", "haiku", "--output-format", "json", "--tools", "", "--strict-mcp-config",
                       "--disable-slash-commands", "--setting-sources", "", "--system-prompt", system]
        p.currentDirectoryURL = URL(fileURLWithPath: workDir)
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = (env["PATH"] ?? "") + ":\(NSHomeDirectory())/.local/bin:/opt/homebrew/bin:/usr/local/bin"
        p.environment = env
        let i = Pipe(), o = Pipe(); p.standardInput = i; p.standardOutput = o; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { done("Couldn't run `claude`: \(error.localizedDescription)", nil); return }
        i.fileHandleForWriting.write(Data("Window: \(title)\nSnippet:\n\(text)".utf8)); try? i.fileHandleForWriting.close()
        let data = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        done(j?["result"] as? String ?? "No answer. Is `claude` installed and logged in?", j?["session_id"] as? String)
    }
}

var shown: String?, pending: String?, since = Date(), sid: String?
var cache: [String: (String, String?)] = [:]
let bubble = Bubble()

func handle(_ t: String, _ title: String) {
    shown = t
    let at = NSEvent.mouseLocation
    if let c = cache[t] { sid = c.1; bubble.show(c.0, canAsk: c.1 != nil, at: at); return }
    sid = nil; bubble.show("Thinking…", canAsk: false, at: at)
    explain(String(t.prefix(4000)), title: title) { text, id in
        DispatchQueue.main.async {
            guard shown == t else { return } // selection moved on while waiting
            if id != nil { cache[t] = (text, id) }
            sid = id; bubble.show(text, canAsk: id != nil, at: at)
        }
    }
}

func tick() {
    let s = selection()
    let t = s?.0.trimmingCharacters(in: .whitespacesAndNewlines)
    let cur = (t?.count ?? 0) >= 15 ? t : nil // ignore tiny selections: each one costs a model call
    if cur != pending {
        pending = cur; since = Date()
        if cur == nil { bubble.orderOut(nil); shown = nil }
        return
    }
    if let c = cur, c != shown, Date().timeIntervalSince(since) >= 0.7 { handle(c, s!.1) }
}

bubble.onAsk = {
    guard let id = sid, id.range(of: "^[0-9a-f-]{36}$", options: .regularExpression) != nil else { return } // id goes into a shell string
    let q = Process(); q.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    q.arguments = ["-e", "tell application \"Terminal\"\nactivate\ndo script \"cd ~/.codebubble && claude --resume \(id) --model haiku\"\nend tell"]
    try? q.run()
}

try? FileManager.default.createDirectory(atPath: workDir, withIntermediateDirectories: true)
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let args = CommandLine.arguments
if args.count > 2, args[1] == "--demo" {
    handle(args[2], "demo")
} else {
    guard AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary) else {
        print("Grant Accessibility to this terminal (System Settings > Privacy & Security), then rerun."); exit(1)
    }
    Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { _ in tick() }
}
app.run()
