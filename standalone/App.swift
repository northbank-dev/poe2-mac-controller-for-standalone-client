// PoE2 Controller (standalone): a guided starter for the standalone Path of Exile 2 client.
// Three steps in one window: find the game, connect a controller, play. Built by `make standalone`.
// The look is dark with brass and a serif, in the mood of the game. It uses no artwork, logo or font of the game.
import AppKit
import GameController
import SwiftUI

// MARK: - Look

enum Ink {
    static let soot = Color(red: 0.047, green: 0.039, blue: 0.035)       // window
    static let hearth = Color(red: 0.125, green: 0.090, blue: 0.071)     // raised surface
    static let seam = Color(red: 0.255, green: 0.200, blue: 0.153)       // lines
    static let bone = Color(red: 0.820, green: 0.780, blue: 0.700)       // text
    static let ash = Color(red: 0.639, green: 0.553, blue: 0.427)        // quiet text (a38d6d)
    static let brass = Color(red: 0.875, green: 0.812, blue: 0.600)      // parchment gold (dfcf99)
    static let ember = Color(red: 0.686, green: 0.376, blue: 0.145)      // unique orange (af6025)
    static let blood = Color(red: 0.431, green: 0.102, blue: 0.071)      // deep red
    static let verdigris = Color(red: 0.365, green: 0.655, blue: 0.565)  // done
    static let rust = Color(red: 0.800, green: 0.420, blue: 0.330)       // problem
}

struct BrassButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold, design: .serif).smallCaps())
            .foregroundColor(Ink.brass.opacity(enabled ? 1 : 0.45))
            .padding(.horizontal, 28)
            .frame(minHeight: 44)
            .background(
                Rectangle()
                    .fill(LinearGradient(colors: [Ink.blood, Ink.blood.opacity(0.62)], startPoint: .top, endPoint: .bottom))
                    .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.35))
            .overlay(Rectangle().stroke(Ink.ash.opacity(enabled ? 0.9 : 0.3), lineWidth: 1))
            .overlay(Rectangle().stroke(Ink.soot, lineWidth: 1).padding(2))
    }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(Ink.bone.opacity(configuration.isPressed ? 0.6 : 1))
            .padding(.horizontal, 14)
            .frame(minHeight: 32)
            .background(RoundedRectangle(cornerRadius: 3).stroke(Ink.seam, lineWidth: 1))
            .contentShape(Rectangle())
    }
}

// MARK: - State

enum GameCheck: Equatable { case unknown, checking, supported, unsupported }
enum LaunchState: Equatable { case idle, starting, active, inactive(String), failed(String) }

final class Model: ObservableObject {
    @Published var gamePath: String?
    @Published var gameCheck: GameCheck = .unknown
    @Published var controllerName: String?
    @Published var pressCount = 0
    @Published var accepted: Bool { didSet { UserDefaults.standard.set(accepted, forKey: "acceptedRisk2") } }
    @Published var launch: LaunchState = .idle

    private let fm = FileManager.default
    private var dataDir: URL { fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/poe2-mac-controller") }
    private var logURL: URL { fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/poe2-mac-controller.log") }
    private var pathFile: URL { dataDir.appendingPathComponent("game-path.txt") }

    init() {
        accepted = UserDefaults.standard.bool(forKey: "acceptedRisk2")
        let saved = (try? String(contentsOf: pathFile, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        let home = fm.homeDirectoryForCurrentUser.path
        let candidates = [saved, "/Applications/Path of Exile 2.app", home + "/Applications/Path of Exile 2.app",
                          home + "/Library/Application Support/Path of Exile 2/Path of Exile 2.app"]
        if let hit = candidates.compactMap({ $0 }).first(where: { isGame($0) }) { setGame(hit) }
        watchControllers()
    }

    func isGame(_ path: String) -> Bool { fm.isExecutableFile(atPath: path + "/Contents/MacOS/Path of Exile 2") }

    func setGame(_ path: String) {
        gamePath = path
        launch = .idle
        gameCheck = .checking
        guard let verify = Bundle.main.url(forResource: "verify", withExtension: nil) else { gameCheck = .unknown; return }
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = verify
            p.arguments = [path + "/Contents/MacOS/Path of Exile 2"]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            var ok = false
            if (try? p.run()) != nil { p.waitUntilExit(); ok = p.terminationStatus == 0 }
            DispatchQueue.main.async { if self.gamePath == path { self.gameCheck = ok ? .supported : .unsupported } }
        }
    }

    func chooseGame() {
        let panel = NSOpenPanel()
        panel.message = "Choose your standalone Path of Exile 2 app, the one you normally start."
        panel.prompt = "Choose game"
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let path = url.path.hasSuffix("/") ? String(url.path.dropLast()) : url.path
        if isGame(path) { setGame(path) } else {
            let alert = NSAlert()
            alert.messageText = "That isn't the standalone Path of Exile 2 app"
            alert.informativeText = "Choose the app named \"Path of Exile 2\" that you downloaded from pathofexile2.com."
            alert.runModal()
        }
    }

    // Controllers: macOS reports them; a press on any button is echoed in the window.
    private func watchControllers() {
        GCController.shouldMonitorBackgroundEvents = true
        let nc = NotificationCenter.default
        nc.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in self?.refreshControllers() }
        nc.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in self?.refreshControllers() }
        refreshControllers()
    }

    private func refreshControllers() {
        let pads = GCController.controllers().filter { $0.extendedGamepad != nil }
        controllerName = pads.first.map { $0.vendorName ?? $0.productCategory }
        if pads.isEmpty { pressCount = 0 }
        for pad in pads {
            pad.extendedGamepad?.valueChangedHandler = { [weak self] _, element in
                guard let button = element as? GCControllerButtonInput, button.isPressed else { return }
                DispatchQueue.main.async { self?.pressCount += 1 }
            }
        }
    }

    func openBluetooth() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") { NSWorkspace.shared.open(url) }
    }

    // Start: put the library next to the settings, then open the game with it loaded, then read the tool's log.
    func start() {
        guard let game = gamePath, let source = Bundle.main.url(forResource: "libpoe2controller", withExtension: "dylib") else { return }
        launch = .starting
        let lib = dataDir.appendingPathComponent("libpoe2controller.dylib")
        do {
            try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
            if fm.fileExists(atPath: lib.path) { try fm.removeItem(at: lib) }
            try fm.copyItem(at: source, to: lib)
            removexattr(lib.path, "com.apple.quarantine", 0)
            let settings = dataDir.appendingPathComponent("settings.json")
            if !fm.fileExists(atPath: settings.path) {
                try "{\"enabled\": true, \"rumble\": false, \"panel_fix\": true, \"menu_icon\": true}\n".write(to: settings, atomically: true, encoding: .utf8)
            }
            try game.write(to: pathFile, atomically: true, encoding: .utf8)
        } catch {
            launch = .failed("Couldn't prepare the controller files: \(error.localizedDescription)")
            return
        }
        let before = ((try? fm.attributesOfItem(atPath: logURL.path))?[.size] as? UInt64) ?? 0
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-n", "-a", game, "--env", "DYLD_INSERT_LIBRARIES=" + lib.path]
        do { try p.run() } catch { launch = .failed("Couldn't start the game: \(error.localizedDescription)"); return }
        let log = logURL
        DispatchQueue.global(qos: .utility).async {
            var result: LaunchState = .inactive("The game started, but the controller part didn't report in. Check that the game opened, then try again.")
            for _ in 0..<60 {
                Thread.sleep(forTimeInterval: 1)
                guard let handle = try? FileHandle(forReadingFrom: log) else { continue }
                let size = handle.seekToEndOfFile()
                handle.seek(toFileOffset: size >= before ? before : 0)  // the tool starts its log over when it gets large
                let fresh = String(data: handle.readDataToEndOfFile(), encoding: .utf8) ?? ""
                try? handle.close()
                if fresh.contains("installed: controller backend") { result = .active; break }
                if fresh.contains("not installing") {
                    result = .inactive("This game version isn't supported yet. The game runs normally, without controller support.")
                    break
                }
                if fresh.contains("controller off (Settings)") { result = .inactive("Controller support is turned off in settings.json."); break }
            }
            DispatchQueue.main.async { self.launch = result }
        }
    }
}

// MARK: - Views

enum StepState { case done, current, waiting }

struct StepRow<Content: View>: View {
    let number: Int
    let title: String
    let state: StepState
    let last: Bool
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(state == .done ? Ink.verdigris : Color.clear)
                    Circle().stroke(state == .done ? Ink.verdigris : (state == .current ? Ink.brass : Ink.seam), lineWidth: 1.5)
                    if state == .done {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundColor(Ink.soot)
                    } else {
                        Text("\(number)").font(.system(size: 16, weight: .medium, design: .serif))
                            .foregroundColor(state == .current ? Ink.brass : Ink.ash)
                    }
                }
                .frame(width: 32, height: 32)
                if !last { Rectangle().fill(Ink.seam).frame(width: 1.5).frame(maxHeight: .infinity) }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.system(size: 20, weight: .semibold, design: .serif).smallCaps())
                    .foregroundColor(state == .waiting ? Ink.ash : Ink.brass)
                    .frame(height: 32, alignment: .center)
                content
            }
            .padding(.bottom, last ? 0 : 26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
    }
}

struct PressEcho: View {
    let count: Int
    @State private var ring = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ZStack {
            Circle().stroke(Ink.brass.opacity(ring ? 0 : 0.9), lineWidth: 2).scaleEffect(ring ? 1.9 : 0.7)
            Image(systemName: "gamecontroller.fill").font(.system(size: 20)).foregroundColor(count > 0 ? Ink.brass : Ink.ash)
        }
        .frame(width: 44, height: 44)
        .onChange(of: count) { _ in
            guard !calm else { return }
            ring = false
            withAnimation(.easeOut(duration: 0.45)) { ring = true }
        }
        .accessibilityHidden(true)
    }
}

struct ContentView: View {
    @StateObject private var model = Model()

    private var gameReady: Bool { model.gamePath != nil }
    private var padReady: Bool { model.controllerName != nil }
    private var owner: String { projectURL?.pathComponents.dropFirst().first ?? "the author" }
    private var projectURL: URL? { (Bundle.main.object(forInfoDictionaryKey: "PCProjectURL") as? String).flatMap { URL(string: $0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Says what it is before anything else: not the game's own launcher.
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11))
                Text("Unofficial fan tool. Not made or endorsed by Grinding Gear Games.").font(.system(size: 12, weight: .semibold))
                Spacer()
            }
            .foregroundColor(Ink.soot)
            .padding(.horizontal, 34).padding(.vertical, 8)
            .background(Ink.ember)

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Path of Exile 2, with a controller").font(.system(size: 29, weight: .semibold, design: .serif).smallCaps()).foregroundColor(Ink.brass)
                    Text("For the standalone Mac client. Set up once, then start the game from this window every time.")
                        .font(.system(size: 13)).foregroundColor(Ink.ash).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, 30)

                StepRow(number: 1, title: "Find the game", state: gameReady ? .done : .current, last: false) { gameStep }
                StepRow(number: 2, title: "Connect your controller", state: padReady ? .done : (gameReady ? .current : .waiting), last: false) { padStep }
                StepRow(number: 3, title: "Play", state: model.launch == .active ? .done : (gameReady ? .current : .waiting), last: true) { playStep }

                Rectangle().fill(Ink.seam).frame(height: 1).padding(.top, 28).padding(.bottom, 14)
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Did it get you playing? Star it on GitHub so more Mac players find it.")
                            .font(.system(size: 12)).foregroundColor(Ink.bone).fixedSize(horizontal: false, vertical: true)
                        if let url = projectURL {
                            Link("Made by \(owner). Source, help and risks on GitHub.", destination: url)
                                .font(.system(size: 12, weight: .medium)).foregroundColor(Ink.ash).lineLimit(1)
                        }
                    }
                    Spacer()
                    if let url = projectURL {
                        Button { NSWorkspace.shared.open(url) } label: { Label("Star on GitHub", systemImage: "star.fill") }
                            .buttonStyle(QuietButton())
                    }
                }
            }
            .padding(.horizontal, 34).padding(.top, 28).padding(.bottom, 18)
        }
        .frame(width: 580)
        .background(
            LinearGradient(colors: [Ink.hearth, Ink.soot], startPoint: .top, endPoint: .center))
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var gameStep: some View {
        if let path = model.gamePath {
            Text(path).font(.system(size: 12)).foregroundColor(Ink.ash).lineLimit(1).truncationMode(.middle)
            HStack(spacing: 12) {
                switch model.gameCheck {
                case .checking: Text("Checking the game version…").font(.system(size: 13)).foregroundColor(Ink.ash)
                case .supported: Text("This game version is supported.").font(.system(size: 13)).foregroundColor(Ink.verdigris)
                case .unsupported:
                    Text("This game version isn't supported yet. The game will start without controller support.")
                        .font(.system(size: 13)).foregroundColor(Ink.rust).fixedSize(horizontal: false, vertical: true)
                case .unknown: EmptyView()
                }
                Spacer()
                Button("Change", action: model.chooseGame).buttonStyle(QuietButton())
            }
        } else {
            Text("Choose the Path of Exile 2 app you downloaded from pathofexile2.com.")
                .font(.system(size: 13)).foregroundColor(Ink.ash).fixedSize(horizontal: false, vertical: true)
            Button("Choose game…", action: model.chooseGame).buttonStyle(BrassButton())
        }
    }

    @ViewBuilder private var padStep: some View {
        if let name = model.controllerName {
            HStack(spacing: 14) {
                PressEcho(count: model.pressCount)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.system(size: 14, weight: .medium)).foregroundColor(Ink.bone)
                    Text(model.pressCount > 0 ? "Button press received." : "Press any button to test it.")
                        .font(.system(size: 13)).foregroundColor(model.pressCount > 0 ? Ink.verdigris : Ink.ash)
                }
            }
        } else {
            Text("No controller found. Pair it in Bluetooth settings, or plug it in with a cable. Xbox, PlayStation and Switch Pro controllers work.")
                .font(.system(size: 13)).foregroundColor(Ink.ash).fixedSize(horizontal: false, vertical: true)
            Button("Open Bluetooth settings", action: model.openBluetooth).buttonStyle(QuietButton())
        }
    }

    @ViewBuilder private var playStep: some View {
        Toggle(isOn: $model.accepted) {
            Text("I understand this is unofficial and against the game's rules. The studio's policy says using tools like this results in account termination.")
                .font(.system(size: 13)).foregroundColor(Ink.bone).fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.checkbox)
        .disabled(!gameReady)
        Link("Read the studio's third-party policy", destination: URL(string: "https://www.pathofexile.com/developer/docs#policy")!)
            .font(.system(size: 12, weight: .medium)).foregroundColor(Ink.ash)
        HStack(spacing: 14) {
            Button(model.launch == .starting ? "Starting…" : "Start game", action: model.start)
                .buttonStyle(BrassButton())
                .disabled(!gameReady || !model.accepted || model.launch == .starting)
                .keyboardShortcut(.defaultAction)
            switch model.launch {
            case .active:
                Text("Controller support is active. Press a button in the game.").font(.system(size: 13)).foregroundColor(Ink.verdigris)
                    .fixedSize(horizontal: false, vertical: true)
            case .inactive(let why), .failed(let why):
                Text(why).font(.system(size: 13)).foregroundColor(Ink.rust).fixedSize(horizontal: false, vertical: true)
            case .starting:
                Text("Waiting for the game to load the controller part.").font(.system(size: 13)).foregroundColor(Ink.ash)
            case .idle:
                if gameReady && !padReady {
                    Text("You can start now and connect the controller later.").font(.system(size: 13)).foregroundColor(Ink.ash)
                }
            }
        }
    }
}

@main
struct PoE2ControllerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        WindowGroup("PoE2 Controller (unofficial)") { ContentView() }
            .windowResizability(.contentSize)
            .commands { CommandGroup(replacing: .newItem) {} }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        NSApp.activate(ignoringOtherApps: true)
    }
}
