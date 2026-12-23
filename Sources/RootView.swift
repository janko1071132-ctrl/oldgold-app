import SwiftUI

/// The gray theme. The closer something is to the user, the lighter it gets.
enum Theme {
    static let background = Color(white: 0.11)
    static let bar = Color(white: 0.15)
    static let tile = Color(white: 0.20)
    static let hover = Color(white: 0.26)
    static let text = Color(white: 0.95)
    static let secondary = Color(white: 0.68)
}

enum TileSize: String, CaseIterable {
    case small = "Small", medium = "Medium", large = "Large"
    var width: CGFloat { self == .small ? 160 : self == .medium ? 210 : 270 }
}

enum Page: String, CaseIterable {
    case applications = "Applications", settings = "Settings"
    var symbol: String { self == .applications ? "square.grid.2x2" : "gearshape" }
}

struct RootView: View {
    @ObservedObject var library: Library
    @State private var page = Page.applications
    @State private var isMenuOpen = false
    @State private var isProfileOpen = false
    @State private var isLoginOpen = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            HStack(spacing: 0) {
                if isMenuOpen { sideMenu }
                VStack(spacing: 0) {
                    if let status = library.status { banner(status) }
                    ScrollView {
                        Group {
                            if page == .applications { ApplicationsView(library: library) } else { SettingsView() }
                        }
                        .padding(32)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            }
        }
        .foregroundColor(Theme.text)
        .background(Theme.background)
        .overlay(Rectangle().strokeBorder(Theme.text, lineWidth: 3).opacity(library.isDropTarget ? 1 : 0).allowsHitTesting(false))
        .sheet(isPresented: $isLoginOpen) { LoginView() }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button { isMenuOpen.toggle() } label: {
                Image(systemName: "line.3.horizontal").font(.system(size: 18)).frame(width: 36, height: 36).contentShape(Rectangle())
            }
            .accessibilityLabel("Menu")
            Text(page.rawValue).font(.system(size: 17))
            Spacer()
            Button { isProfileOpen.toggle() } label: {
                Image(systemName: "person.crop.circle.fill").font(.system(size: 28)).frame(width: 36, height: 36).contentShape(Rectangle())
            }
            .accessibilityLabel("Profile")
            .popover(isPresented: $isProfileOpen, arrowEdge: .bottom) {
                // Account, Settings and Log out belong here once there is an account to log in to.
                MenuRow(title: "Log in", symbol: "person") {
                    isProfileOpen = false
                    isLoginOpen = true
                }
                .padding(8)
                .frame(width: 180)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(Theme.bar)
    }

    private var sideMenu: some View {
        VStack(spacing: 4) {
            ForEach(Page.allCases, id: \.self) { item in
                MenuRow(title: item.rawValue, symbol: item.symbol, isSelected: item == page) {
                    page = item
                    isMenuOpen = false
                }
            }
            Spacer()
        }
        .padding(8)
        .frame(width: 208)
        .background(Theme.bar)
    }

    private func banner(_ status: String) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                if library.isBusy && library.progress == nil { ProgressView().controlSize(.small) }
                Text(status).font(.system(size: 13)).contextMenu { Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(status, forType: .string) } }.fixedSize(horizontal: false, vertical: true)
                Spacer()
                if let finish = library.finish { TimeLeftText(finish: finish) }
                if let progress = library.progress { Text("\(Int(progress * 100))%").font(.system(size: 13).monospacedDigit()) }
                if !library.isBusy {
                    Button { library.status = nil } label: {
                        Image(systemName: "xmark").frame(width: 24, height: 24).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close message")
                }
            }
            if let progress = library.progress { ProgressView(value: progress).accessibilityLabel("Installation") }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.tile)
    }
}

/// Keeps counting down between the reports, because signing reports nothing until it is done.
struct TimeLeftText: View {
    let finish: Date
    @State private var now = Date()

    var body: some View {
        Text(TimeLeft.text(finish.timeIntervalSince(now)))
            .font(.system(size: 13).monospacedDigit())
            .foregroundColor(Theme.secondary)
            .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { now = $0 }
    }
}

struct MenuRow: View {
    let title: String
    let symbol: String
    var isSelected = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 20)
                Text(title)
                Spacer()
            }
            .font(.system(size: 14))
            .padding(.horizontal, 8)
            .frame(height: 36)
            .background(isSelected || isHovered ? Theme.hover : .clear)
            .cornerRadius(6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

struct ApplicationsView: View {
    @ObservedObject var library: Library
    @AppStorage("tileSize") private var tileSize = TileSize.medium
    @State private var isEditing = false

    private var system: String {
        let v = library.host
        return "macOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            section("My Library", isEditable: true) {
                Tile(title: "Add Applications", caption: "Click or drop a file here", label: "Add Applications", action: library.chooseFile) {
                    Image(systemName: "plus").font(.system(size: 32, weight: .light))
                }
                ForEach(library.apps) { app in
                    Tile(title: app.name, caption: nil, label: "Open \(app.name)", action: { library.open(app) }) { icon(app.copy) }
                }
            }
            .disabled(library.isBusy)
            if !library.blocked.isEmpty {
                section("Installed, but too new for \(system)") {
                    ForEach(library.blocked, id: \.url) { app in
                        Tile(title: app.info.name, caption: "Click to unlock", label: "Unlock \(app.info.name)", action: { library.open(app.url) }) { icon(app.url) }
                    }
                }
                .disabled(library.isBusy)
            }
            if !library.suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 24) {
                    header("No longer supported on \(system)", note: "Download the Intel version, then drop the file here. Some may not work." +
                           (library.host.majorVersion == 12 ? " Older versions made for macOS 12 open without OldGold." : ""))
                    ForEach(categories, id: \.self) { category in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(category).font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.secondary).accessibilityAddTraits(.isHeader)
                            grid { ForEach(library.suggestions.filter { $0.category == category }, content: tile) }
                        }
                    }
                }
            }
        }
    }

    private var categories: [String] {
        library.suggestions.map(\.category).reduce(into: []) { if $0.last != $1 { $0.append($1) } }
    }

    private func tile(_ app: Suggestion) -> some View {
        let isOlder = library.host.majorVersion == 12 && app.forMonterey != nil
        return Tile(title: app.name, caption: isOlder ? "Older version for macOS 12" : "Needs macOS \(app.minimum)", label: "Download \(app.name)",
                    action: { app.link(for: library.host).map { _ = NSWorkspace.shared.open($0) } }) {
            picture(NSImage(named: app.name) ?? NSImage())
        }
    }

    private func section<Tiles: View>(_ title: String, isEditable: Bool = false, @ViewBuilder tiles: () -> Tiles) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                header(title)
                Spacer()
                if isEditable { editButton }
            }
            grid(tiles)
        }
    }

    private func header(_ title: String, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
            if let note = note { Text(note).font(.system(size: 13)).foregroundColor(Theme.secondary) }
        }
    }

    private func grid<Tiles: View>(@ViewBuilder _ tiles: () -> Tiles) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: tileSize.width, maximum: tileSize.width * 1.4), spacing: 16, alignment: .top)],
                  alignment: .leading, spacing: 24, content: tiles)
    }

    private var editButton: some View {
        Button { isEditing.toggle() } label: {
            Image(systemName: "ellipsis").font(.system(size: 18)).frame(width: 36, height: 36).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Edit library")
        .popover(isPresented: $isEditing, arrowEdge: .bottom) { LibraryEditor(library: library) }
    }

    private func icon(_ app: URL) -> some View { picture(.icon(of: app)) }

    private func picture(_ image: NSImage) -> some View {
        Image(nsImage: image).resizable().interpolation(.high).scaledToFit().padding(20)
    }
}

private extension NSImage {
    static func icon(of app: URL) -> NSImage {
        let image = NSWorkspace.shared.icon(forFile: app.path)
        image.size = NSSize(width: 256, height: 256) // macOS returns 32×32, which is blurry when stretched
        return image
    }
}

/// Changes the order of the applications and takes them out of the library.
struct LibraryEditor: View {
    @ObservedObject var library: Library

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit library").font(.system(size: 14, weight: .semibold))
            if library.apps.isEmpty { Text("There are no apps here yet.").foregroundColor(Theme.secondary) }
            ScrollView {
                VStack(spacing: 4) { ForEach(library.apps, content: row) }
            }
            .frame(maxHeight: 320)
            .fixedSize(horizontal: false, vertical: library.apps.count < 9)
            Text("Remove only hides an app here. Its files stay on your Mac.")
                .foregroundColor(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if library.isArranged { Button("Sort by last opened", action: library.sortByLastOpened) }
            if library.hasRemoved { Button("Show removed apps", action: library.restoreRemoved) }
        }
        .font(.system(size: 13))
        .padding(16)
        .frame(width: 340)
    }

    private func row(_ app: LibraryApp) -> some View {
        HStack(spacing: 8) {
            Image(nsImage: .icon(of: app.copy)).resizable().interpolation(.high).frame(width: 24, height: 24)
            Text(app.name).lineLimit(1)
            Spacer()
            moveButton(app, by: -1, "chevron.up", "Move \(app.name) up", isLast: app.name == library.apps.first?.name)
            moveButton(app, by: 1, "chevron.down", "Move \(app.name) down", isLast: app.name == library.apps.last?.name)
            Button("Remove") { library.remove(app) }.accessibilityLabel("Remove \(app.name)")
        }
        .frame(height: 32)
    }

    private func moveButton(_ app: LibraryApp, by step: Int, _ symbol: String, _ label: String, isLast: Bool) -> some View {
        Button { library.move(app, by: step) } label: { Image(systemName: symbol).frame(width: 12) }
            .disabled(isLast)
            .accessibilityLabel(label)
    }
}

/// A 16:9 picture with a name below it.
struct Tile<Picture: View>: View {
    let title: String
    let caption: String?
    let label: String
    let action: () -> Void
    @ViewBuilder let picture: Picture
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(isHovered ? Theme.hover : Theme.tile)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay(picture)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14)).lineLimit(1)
                    if let caption = caption { Text(caption).font(.system(size: 12)).foregroundColor(Theme.secondary).lineLimit(1) }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(label)
    }
}

struct SettingsView: View {
    @AppStorage("tileSize") private var tileSize = TileSize.medium

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Appearance").font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                row("Theme") { Text("Gray").foregroundColor(Theme.secondary) }
                Divider()
                row("Tile size") {
                    Picker("Tile size", selection: $tileSize) {
                        ForEach(TileSize.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 240)
                }
            }
            .background(Theme.tile)
            .cornerRadius(8)
        }
        .frame(maxWidth: 560, alignment: .leading)
    }

    private func row<Value: View>(_ title: String, @ViewBuilder value: () -> Value) -> some View {
        HStack {
            Text(title)
            Spacer()
            value()
        }
        .font(.system(size: 14))
        .padding(.horizontal, 16)
        .frame(height: 48)
    }
}

/// The way in is ready, the accounts are not. README.md says what is missing.
struct LoginView: View {
    @Environment(\.presentationMode) private var presentation

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Log in to OldGold").font(.system(size: 20, weight: .semibold))
            VStack(spacing: 8) {
                ForEach(["Continue with Google", "Continue with Apple"], id: \.self) { title in
                    Button(action: {}) { Text(title).font(.system(size: 14)).frame(maxWidth: .infinity, minHeight: 32) }
                }
            }
            .disabled(true)
            Text("Logging in is not ready yet. Everything in OldGold works without an account.")
                .font(.system(size: 13))
                .foregroundColor(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Close") { presentation.wrappedValue.dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(width: 340)
        .background(Theme.bar)
    }
}
