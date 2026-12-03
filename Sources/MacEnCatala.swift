import AppKit
import SwiftUI

struct Candidate: Identifiable {
    let name: String
    let id: String
    let status: String
    var selectable: Bool { status == "Candidata a canviar" }
}

struct CommandResult {
    let code: Int32
    let output: String
}

enum Engine {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let state = home.appendingPathComponent("Library/Application Support/Mac en català/Beta")
    static let bundles = Bundle.main.resourceURL!
    static let unix = FileManager.default
    static let python = [
        "/Library/Developer/CommandLineTools/usr/bin/python3",
        "/Applications/Xcode.app/Contents/Developer/usr/bin/python3",
        "/opt/homebrew/bin/python3"
    ].first { FileManager.default.isExecutableFile(atPath: $0) }
    static let systemScript = bundles.appendingPathComponent("perapp_ca.py").path
    static let appsScript = bundles.appendingPathComponent("apps-en-catala.sh").path

    static func run(_ path: String, _ arguments: [String]) -> CommandResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = arguments
        p.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HOME": home.path, "LC_ALL": "en_US.UTF-8",
                         "PYTHONDONTWRITEBYTECODE": "1"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do {
            try p.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return CommandResult(code: p.terminationStatus, output: String(decoding: data, as: UTF8.self))
        } catch { return CommandResult(code: 1, output: error.localizedDescription) }
    }

    static func system(_ operation: String) -> CommandResult {
        guard let python else {
            return CommandResult(code: 1, output: "No s’ha trobat Python 3. La fase d’interfície requereix les eines de línia d’ordres d’Xcode, Xcode o Python 3 de Homebrew. La fase d’aplicacions no.")
        }
        return run(python, [systemScript, operation])
    }

    static func apps(_ args: [String]) -> CommandResult {
        run("/bin/bash", [appsScript] + args)
    }

    static func parse(_ output: String) -> [Candidate] {
        output.split(separator: "\n").compactMap { row -> Candidate? in
            let fields = row.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 3 else { return nil }
            let name = String(fields[0])
            return Candidate(name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name,
                             id: String(fields[1]), status: String(fields[2]))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func readLanguage(_ args: [String]) -> String? {
        let r = run("/usr/bin/defaults", ["read"] + args)
        guard r.code == 0 else { return nil }
        return r.output.split(separator: "\n")
            .map { $0.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"(),"))) }
            .first { !$0.isEmpty }
    }

    static func backups() -> [URL] {
        let dir = state.appendingPathComponent("Aplicacions", isDirectory: true)
        let files = (try? unix.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey])) ?? []
        return files.filter {
                let v = try? $0.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                return $0.lastPathComponent.hasPrefix("idioma.") && v?.isRegularFile == true && v?.isSymbolicLink == false
            }
            .sorted {
                let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return a > b
            }
    }

    static var systemBackup: Bool {
        unix.fileExists(atPath: state.appendingPathComponent("Interfície/state.json").path)
    }

    static func restoreLastApps() -> CommandResult {
        guard let backup = backups().first else { return CommandResult(code: 1, output: "No hi ha cap tanda d’aquesta app per desfer.") }
        let r = apps(["--restore", backup.path])
        guard r.code == 0 else { return r }
        do {
            try unix.moveItem(at: backup, to: backup.deletingLastPathComponent().appendingPathComponent("revertit-" + backup.lastPathComponent))
            return r
        } catch { return CommandResult(code: 1, output: r.output + "\nNo s’ha pogut arxivar la còpia: " + error.localizedDescription) }
    }
}

final class Model: ObservableObject {
    @Published var candidates: [Candidate] = []
    @Published var selected = Set<String>()
    @Published var mac = "…"
    @Published var siri = "…"
    @Published var busy = false
    @Published var log = "Encara no s’ha aplicat cap canvi."
    @Published var failed = false
    @Published var hasSystemBackup = false
    @Published var hasAppBackup = false
    var launched = false
    var sameSpanish: Bool { mac.hasPrefix("es-") && mac == siri }

    func execute(_ work: @escaping () -> CommandResult, refreshApps: Bool = false) {
        guard !busy else { return }
        busy = true
        failed = false
        DispatchQueue.global(qos: .userInitiated).async {
            let result = work()
            let mac = Engine.readLanguage(["-g", "AppleLanguages"]) ?? "No detectat"
            let siri = Engine.readLanguage(["com.apple.assistant.backedup", "Session Language"]) ?? "No detectat"
            let hasSystem = Engine.systemBackup
            let hasApps = !Engine.backups().isEmpty
            let inventory = refreshApps ? Engine.apps(["--report"]) : nil
            let rows = inventory.map { Engine.parse($0.output) }
            DispatchQueue.main.async {
                self.mac = mac
                self.siri = siri
                self.hasSystemBackup = hasSystem
                self.hasAppBackup = hasApps
                if let rows, inventory?.code == 0 {
                    self.candidates = rows
                    self.selected.formIntersection(Set(rows.filter(\.selectable).map(\.id)))
                }
                self.failed = result.code != 0 || (inventory?.code ?? 0) != 0
                let output = result.output.isEmpty ? (inventory.map { "\(Engine.parse($0.output).count) aplicacions amb recursos en català." } ?? "") : result.output
                self.log = (inventory?.code ?? 0) != 0 ? output + "\nInventari: " + (inventory?.output ?? "") : output
                self.busy = false
            }
        }
    }

    func refresh() { execute({ CommandResult(code: 0, output: "") }, refreshApps: true) }
    func applySelection() {
        let ids = candidates.filter { $0.selectable && selected.contains($0.id) }.map(\.id)
        guard !ids.isEmpty else { return }
        execute({ Engine.apps(["--apply"] + ids) }, refreshApps: true)
    }
}

struct MainView: View {
    @ObservedObject var model: Model
    @State var query = ""
    @State var confirm: String? = nil
    @State var confirmVisible = false
    func ask(_ operation: String) { confirm = operation; confirmVisible = true }
    var filtered: [Candidate] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return q.isEmpty ? model.candidates : model.candidates.filter { $0.name.localizedStandardContains(q) || $0.id.localizedStandardContains(q) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Mac en català").font(.largeTitle.bold())
                    Text("Interfície en català amb macOS i Siri en castellà").foregroundStyle(.secondary)
                }
                Spacer()
                Text("BETA").font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.orange.opacity(0.2), in: Capsule())
            }
            GroupBox("1. Interfície de macOS") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("macOS: \(model.mac)   ·   Siri: \(model.siri)")
                        .font(.subheadline.monospaced())
                    if !model.sameSpanish {
                        Text("Per aplicar el pedaç, configura macOS i Siri en la mateixa variant del castellà als Ajustos del Sistema.")
                            .foregroundStyle(.secondary)
                    }
                    Text("Configura els components compatibles del sistema. No modifica Configuració del Sistema, no tradueix textos nous i no activa Apple Intelligence. Tanca la sessió quan hagis desat la feina.")
                        .font(.caption).foregroundStyle(.secondary)
                    if Engine.python == nil {
                        Text("Falta Python 3 per a aquesta fase. L’inventari d’apps no el necessita.").font(.caption).foregroundStyle(.secondary)
                    }
                    HStack {
                        Button("Previsualitza") { model.execute({ Engine.system("dry-run") }) }
                            .disabled(model.busy || Engine.python == nil)
                        Button("Posa la interfície en català") { ask("system") }
                            .disabled(model.busy || !model.sameSpanish || Engine.python == nil)
                        Spacer()
                        Button("Desfés la interfície") { ask("undoSystem") }
                            .disabled(model.busy || !model.hasSystemBackup || Engine.python == nil)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            GroupBox("2. Aplicacions que ofereixen català") {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        TextField("Cerca una aplicació", text: $query)
                        Button("Actualitza") { model.refresh() }.disabled(model.busy)
                    }
                    List(filtered) { item in
                        HStack(spacing: 12) {
                            Toggle(isOn: Binding(get: { model.selected.contains(item.id) }, set: {
                                if $0 { model.selected.insert(item.id) } else { model.selected.remove(item.id) }
                            })) { Text(item.name).lineLimit(1) }
                            .toggleStyle(.checkbox)
                            .disabled(!item.selectable || model.busy)
                            .help(item.id)
                            Spacer()
                            Text(item.status).font(.caption).foregroundStyle(.secondary)
                        }
                    }.frame(minHeight: 125, idealHeight: 225)
                    HStack {
                        Text("\(model.selected.count) seleccionades").foregroundStyle(.secondary)
                        Button("Neteja la selecció") { model.selected.removeAll() }.disabled(model.busy || model.selected.isEmpty)
                        Spacer()
                        Button("Desfés l’última tanda") { ask("undoApps") }
                            .disabled(model.busy || !model.hasAppBackup)
                        Button("Aplica la selecció") { ask("apps") }
                            .buttonStyle(.borderedProminent)
                            .disabled(model.busy || model.selected.isEmpty)
                    }
                }
            }
            HStack {
                Text(model.failed ? "Operació incompleta" : "Resultat").font(.caption.bold())
                if model.busy { ProgressView().controlSize(.small); Text("Comprovant…").font(.caption) }
                Spacer()
            }
            ScrollView {
                Text(model.log).textSelection(.enabled).font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 52)
        }
        .padding(22)
        .frame(minWidth: 700, minHeight: 650)
        .alert("Confirma el canvi", isPresented: $confirmVisible) {
            Button("Cancel·la", role: .cancel) { confirm = nil }
            Button("Continua") {
                let operation = confirm
                confirm = nil
                switch operation {
                case "system":
                    guard model.sameSpanish else { return }
                    model.execute({ Engine.system("all") })
                case "undoSystem": model.execute({ Engine.system("revert") })
                case "apps": model.applySelection()
                case "undoApps": model.execute({ Engine.restoreLastApps() }, refreshApps: true)
                default: break
                }
            }
        } message: {
            Text(confirm == "system" ? "Es guardaran les preferències originals abans d’escriure. No es tancarà la sessió automàticament." :
                    confirm == "apps" ? "Només es canviaran les apps marcades que no tenen un idioma triat. Tanca-les i torna-les a obrir per veure el canvi." :
                    "Només es desfaran els canvis guardats per aquesta beta. Es conservaran els ajustos modificats posteriorment.")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    let model = Model()
    let smoke = CommandLine.arguments.contains("--ui-smoke")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 755, height: 740),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable],
                           backing: .buffered, defer: false)
        win.title = "Mac en català"
        win.center()
        win.contentView = NSHostingView(rootView: Text("Mac en català · Beta").font(.title))
        win.makeKeyAndOrderFront(nil)
        if !smoke { NSApp.activate(ignoringOtherApps: true) }
        window = win

        let notice = NSAlert()
        notice.alertStyle = .warning
        notice.messageText = "Mac en català és una beta experimental"
        notice.informativeText = "Només hem fet proves limitades en un Mac. La compatibilitat no està garantida. Fes una còpia de seguretat abans de continuar i utilitza l’aplicació sota la teva responsabilitat. L’app permet desfer els seus canvis. No fa que Apple Intelligence funcioni en català."
        notice.addButton(withTitle: "Surt")
        notice.addButton(withTitle: "Accepta i continua")
        notice.beginSheetModal(for: win) { [weak self] response in
            guard let self else { return }
            if response == .alertSecondButtonReturn {
                win.contentView = NSHostingView(rootView: MainView(model: self.model))
                if self.smoke {
                    let report = Engine.apps(["--report"])
                    let rows = Engine.parse(report.output)
                    print("SMOKE inventory=\(rows.count); preflight=\(Engine.readLanguage(["-g", "AppleLanguages"]) ?? "UNKNOWN")")
                    fflush(stdout)
                    Darwin.exit(win.isVisible && report.code == 0 && !rows.isEmpty ? 0 : 51)
                }
                self.model.refresh()
            } else {
                if self.smoke { Darwin.exit(52) }
                NSApp.terminate(nil)
            }
        }
        if smoke {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                guard win.isVisible, win.attachedSheet === notice.window,
                      notice.buttons.map(\.title) == ["Surt", "Accepta i continua"],
                      !self.model.busy, self.model.candidates.isEmpty else { Darwin.exit(50) }
                print("SMOKE beta disclaimer visible before scan; consent required")
                fflush(stdout)
                win.endSheet(notice.window, returnCode: .alertSecondButtonReturn)
            }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model.busy ? .terminateCancel : .terminateNow
    }
}

if CommandLine.arguments.contains("--self-test") {
    let rows = Engine.parse("Notes.app\tcom.apple.Notes\tJa en català\nMail.app\tcom.apple.mail\tCandidata a canviar\naltres")
    guard rows.map(\.name) == ["Mail", "Notes"], rows[0].selectable, !rows[1].selectable else { Darwin.exit(42) }
    let report = Engine.apps(["--report"])
    let actual = Engine.parse(report.output)
    guard report.code == 0, !actual.isEmpty else { Darwin.exit(43) }
    print("Inventari real: \(actual.count) aplicacions; parser i previsualització verificats.")
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    let mainMenu = NSMenu()
    let item = NSMenuItem()
    let menu = NSMenu()
    menu.addItem(withTitle: "Surt de Mac en català", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    item.submenu = menu
    mainMenu.addItem(item)
    app.mainMenu = mainMenu
    app.run()
}
