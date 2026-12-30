import AppKit
import SwiftUI

// MARK: Hardware backlight (private framework; the slider is hidden if unsupported)
enum Backlight {
    typealias GetFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    typealias SetFn = @convention(c) (CGDirectDisplayID, Float) -> Int32
    static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    static func get(_ d: CGDirectDisplayID) -> Double? {
        guard let p = dlsym(lib, "DisplayServicesGetBrightness") else { return nil }
        var v: Float = 0
        return unsafeBitCast(p, to: GetFn.self)(d, &v) == 0 ? Double(v) : nil
    }
    static func set(_ d: CGDirectDisplayID, _ v: Double) {
        guard let p = dlsym(lib, "DisplayServicesSetBrightness") else { return }
        _ = unsafeBitCast(p, to: SetFn.self)(d, Float(v))
    }
}

// MARK: State
final class Model: ObservableObject {
    @Published var h: Double { didSet { save() } }
    @Published var s: Double { didSet { save() } }
    @Published var b: Double { didSet { save() } }
    @Published var showPanel = true
    @Published var backlight: Double?
    var display: CGDirectDisplayID = CGMainDisplayID()
    var originalBacklight: Double?

    init() {
        let d = UserDefaults.standard
        h = d.object(forKey: "h") as? Double ?? 0.58
        s = d.object(forKey: "s") as? Double ?? 0.75
        b = d.object(forKey: "b") as? Double ?? 1
    }
    func save() {
        let d = UserDefaults.standard
        d.set(h, forKey: "h"); d.set(s, forKey: "s"); d.set(b, forKey: "b")
    }
    var rgb: [Int] {
        let i = floor(h * 6), f = h * 6 - i
        let p = b * (1 - s), q = b * (1 - f * s), t = b * (1 - (1 - f) * s)
        let c: [Double]
        switch Int(i) % 6 {
        case 0: c = [b, t, p]
        case 1: c = [q, b, p]
        case 2: c = [p, b, t]
        case 3: c = [p, q, b]
        case 4: c = [t, p, b]
        default: c = [b, p, q]
        }
        return c.map { Int(($0 * 255).rounded()) }
    }
    var hex: String { rgb.map { String(format: "%02X", $0) }.joined() }
    var color: Color {
        let c = rgb.map { Double($0) / 255 }
        return Color(.sRGB, red: c[0], green: c[1], blue: c[2])
    }
    func set(rgb v: [Int]) {
        let c = v.map { Double(min(255, max(0, $0))) / 255 }
        let mx = c.max()!, d = mx - c.min()!
        if d > 0 {   // greys keep the previous hue
            var x: Double
            if mx == c[0] { x = (c[1] - c[2]) / d }
            else if mx == c[1] { x = (c[2] - c[0]) / d + 2 }
            else { x = (c[0] - c[1]) / d + 4 }
            if x < 0 { x += 6 }
            h = x / 6
        }
        s = mx > 0 ? d / mx : 0
        b = mx
    }
    @discardableResult func set(hex text: String) -> Bool {
        var t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        if t.count == 3 { t = t.map { "\($0)\($0)" }.joined() }
        guard t.count == 6, t.allSatisfy(\.isHexDigit), let n = Int(t, radix: 16) else { return false }
        set(rgb: [n >> 16, n >> 8 & 255, n & 255])
        return true
    }
    func setBacklight(_ v: Double) { backlight = v; Backlight.set(display, v) }
}

// MARK: Views
struct Track: View {
    let label: String, text: String, colors: [Color]
    let value: Double
    let set: (Double) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Text(label); Spacer(); Text(text).monospacedDigit().foregroundStyle(.secondary) }
                .font(.system(size: 12, weight: .medium))
            GeometryReader { g in
                let w = g.size.width - 22
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.2)))
                    Circle().strokeBorder(.white, lineWidth: 3).frame(width: 22, height: 22)
                        .shadow(color: .black.opacity(0.5), radius: 2).offset(x: value * w)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    set(min(1, max(0, ($0.location.x - 11) / w)))
                })
            }
            .frame(height: 22)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label).accessibilityValue(text)
        .accessibilityAdjustableAction { set(min(1, max(0, value + ($0 == .increment ? 0.05 : -0.05)))) }
    }
}

struct Field: View {
    let label: String, current: String, width: CGFloat
    let commit: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool
    var body: some View {
        VStack(spacing: 4) {
            TextField("", text: $text).textFieldStyle(.plain).multilineTextAlignment(.center)
                .font(.system(size: 13, design: .monospaced)).focused($focused)
                .frame(width: width, height: 28)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))
                .onSubmit { commit(text); text = current; focused = false }
                .accessibilityLabel(label)
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .onAppear { text = current }
        .onChange(of: current) { v in text = v }
        .onChange(of: focused) { f in if !f { commit(text); text = current } }
    }
}

struct Root: View {
    @ObservedObject var m: Model
    let presets = ["FFFFFF", "FFD6A1", "FF0000", "FF8000", "FFE600", "00FF00", "00E5FF", "0000FF", "FF00FF", "000000"]
    func hsb(_ h: Double, _ s: Double, _ b: Double) -> Color { Color(hue: h, saturation: s, brightness: b) }
    func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    var body: some View {
        ZStack(alignment: .bottom) {
            m.color.ignoresSafeArea().contentShape(Rectangle())
                .onTapGesture { NSApp.keyWindow?.makeFirstResponder(nil); m.showPanel.toggle() }
            if m.showPanel { panel.padding(.bottom, 48).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.18), value: m.showPanel)
    }

    var panel: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                Field(label: "Hex", current: "#" + m.hex, width: 92) { m.set(hex: $0) }
                ForEach(0..<3, id: \.self) { i in
                    Field(label: ["R", "G", "B"][i], current: "\(m.rgb[i])", width: 48) { t in
                        guard let n = Int(t), n != m.rgb[i] else { return }
                        var c = m.rgb; c[i] = n; m.set(rgb: c)
                    }
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.padding(.bottom, 16)
            }
            Track(label: "Hue", text: "\(Int((m.h * 360).rounded()))°",
                  colors: (0...12).map { hsb(Double($0) / 12, 1, 1) }, value: m.h) { m.h = $0 }
            Track(label: "Saturation", text: pct(m.s),
                  colors: [hsb(m.h, 0, m.b), hsb(m.h, 1, m.b)], value: m.s) { m.s = $0 }
            Track(label: "Color brightness", text: pct(m.b),
                  colors: [.black, hsb(m.h, m.s, 1)], value: m.b) { m.b = $0 }
            if let l = m.backlight {
                Track(label: "Screen brightness", text: pct(l),
                      colors: [Color(white: 0.15), Color(white: 0.9)], value: l) { m.setBacklight($0) }
            }
            HStack {
                ForEach(presets, id: \.self) { p in
                    let n = Int(p, radix: 16)!
                    Button { m.set(hex: p) } label: {
                        Circle().fill(Color(.sRGB, red: Double(n >> 16) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255))
                            .overlay(Circle().strokeBorder(.white.opacity(0.35))).frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain).accessibilityLabel("#" + p)
                    if p != presets.last { Spacer(minLength: 0) }
                }
            }
            Text("Click the color or press Space to hide this  ·  ↑ ↓ brightness  ·  ⌘Q quit")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(20).frame(width: 420)
        .background(Color(white: 0.11).opacity(0.94), in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.3), radius: 24, y: 8)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: App
final class FillWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }
}

final class Delegate: NSObject, NSApplicationDelegate {
    let m = Model()
    var window: FillWindow!
    var awake: NSObjectProtocol?

    func applicationDidFinishLaunching(_ n: Notification) {
        let menu = NSMenu(), item = NSMenuItem(), sub = NSMenu()
        sub.addItem(withTitle: "Hide Color Fill", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        sub.addItem(withTitle: "Quit Color Fill", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = sub; menu.addItem(item)
        let editItem = NSMenuItem(), edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit; menu.addItem(editItem)
        NSApp.mainMenu = menu

        let screen = NSScreen.main ?? NSScreen.screens[0]
        window = FillWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.colorSpace = .sRGB
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Root(m: m))
        fit(screen)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
        NSApp.presentationOptions = [.hideDock, .hideMenuBar]
        NSApp.activate(ignoringOtherApps: true)
        awake = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Showing color")

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, let s = self.window.screen ?? NSScreen.main else { return }
            self.restoreBacklight(); self.fit(s)
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [m, weak self] e in
            if self?.window.firstResponder is NSTextView || e.modifierFlags.contains(.command) { return e }
            switch e.keyCode {
            case 49, 53: m.showPanel.toggle()
                NSCursor.setHiddenUntilMouseMoves(!m.showPanel)
            case 126: m.b = min(1, m.b + 0.02)
            case 125: m.b = max(0, m.b - 0.02)
            default: return e
            }
            return nil
        }
    }
    func fit(_ s: NSScreen) {
        window.setFrame(s.frame, display: true)
        m.display = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? CGMainDisplayID()
        m.backlight = Backlight.get(m.display)
        m.originalBacklight = m.backlight
    }
    func restoreBacklight() {
        if let o = m.originalBacklight, let c = m.backlight, o != c { Backlight.set(m.display, o) }
    }
    func applicationWillTerminate(_ n: Notification) { restoreBacklight() }
}

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
