import Foundation

/// A popular application whose newest version no longer supports older macOS. Its picture is Icons/<name>.png.
struct Suggestion: Identifiable {
    let name: String
    let category: String
    let minimum: String
    /// Where to get the newest version, unless it comes as an installer that OldGold cannot open.
    let page: URL?
    /// The maker's last version for macOS 12. It needs no unlocking.
    let forMonterey: URL?
    var id: String { name }

    func link(for host: OperatingSystemVersion) -> URL? { (host.majorVersion == 12 ? forMonterey : nil) ?? page }

    // shortcut: a list made from Homebrew's data on 2026-12-22; load it from the web when it goes stale
    /// Lines: name | macOS that the newest version needs | page | last version for macOS 12
    static let all: [Suggestion] = {
        var category = "", found: [Suggestion] = []
        for line in list.split(separator: "\n") {
            if line.hasPrefix("# ") { category = String(line.dropFirst(2)); continue }
            let parts = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            found.append(Suggestion(name: parts[0], category: category, minimum: parts[1], page: URL(string: parts[2]),
                                    forMonterey: parts.count > 3 ? URL(string: parts[3]) : nil))
        }
        return found
    }()

    private static let list = """
    # Communication
    Discord | 13 | https://discord.com/download
    Signal | 13 | https://signal.org/download/macos/
    Slack | 13 | https://slack.com/ | https://downloads.slack-edge.com/desktop-releases/mac/x64/4.51.191/Slack-4.51.191-macOS.dmg
    Element | 13 | https://element.io/get-started
    Beeper | 13 | https://www.beeper.com/
    Mattermost | 13 | https://mattermost.com/
    Zulip | 13 | https://zulip.com/
    Session | 13 | https://getsession.org/
    Webex | 13 | https://www.webex.com/
    Franz | 13 | https://meetfranz.com/
    Loom | 15 | https://www.loom.com/ | https://packages.loom.com/desktop-packages/Loom-0.392.0.dmg
    # Office
    Microsoft Word | 15 |  | https://res.public.onecdn.static.microsoft/mro1cdnstorage/C1297A47-86C4-4C1F-97FA-950631F94777/MacAutoupdate/Microsoft_Word_16.89.24091630_Installer.pkg
    Microsoft Excel | 15 |  | https://res.public.onecdn.static.microsoft/mro1cdnstorage/C1297A47-86C4-4C1F-97FA-950631F94777/MacAutoupdate/Microsoft_Excel_16.89.24091630_Installer.pkg
    Microsoft PowerPoint | 15 |  | https://res.public.onecdn.static.microsoft/mro1cdnstorage/C1297A47-86C4-4C1F-97FA-950631F94777/MacAutoupdate/Microsoft_PowerPoint_16.89.24091630_Installer.pkg
    Microsoft Outlook | 15 |  | https://res.public.onecdn.static.microsoft/mro1cdnstorage/C1297A47-86C4-4C1F-97FA-950631F94777/MacAutoupdate/Microsoft_Outlook_16.89.24091630_Installer.pkg
    Notion | 13 | https://www.notion.com/desktop
    Notion Calendar | 13 | https://www.notion.com/product/calendar
    Anytype | 13 | https://anytype.io/
    ClickUp | 13 | https://clickup.com/
    Asana | 13 | https://asana.com/
    Todoist | 13 | https://todoist.com/home
    DeepL | 15 | https://www.deepl.com/ | https://www.deepl.com/macos/download/24.11/31463097/DeepL.tar.gz
    # Creativity
    Figma | 13 | https://www.figma.com/downloads/
    Canva | 13 | https://www.canva.com/
    Sketch | 15 | https://www.sketch.com/ | https://download.sketch.com/sketch-100.3-180165.zip
    Blender | 13 | https://www.blender.org/download/
    OBS | 13 | https://obsproject.com/download
    Audacity | 13 | https://www.audacityteam.org/
    Kdenlive | 13 | https://kdenlive.org/
    FreeCAD | 15 | https://www.freecad.org/
    Lunacy | 14 | https://icons8.com/lunacy
    draw.io | 13 | https://www.drawio.com/
    Unity Hub | 13 | https://docs.unity.com/en-us/hub
    Godot | 13 | https://godotengine.org/
    # Browsers
    Google Chrome | 13 | https://www.google.com/chrome/
    Microsoft Edge | 13 | https://www.microsoft.com/edge/download
    Brave Browser | 13 | https://brave.com/download/
    Opera | 13 | https://www.opera.com/
    Opera GX | 13 | https://www.opera.com/gx
    Vivaldi | 13 | https://vivaldi.com/
    Arc | 13 | https://arc.net/
    Chromium | 13 | https://ungoogled-software.github.io/
    # AI
    Claude | 13 | https://claude.com/download
    ChatGPT | 13 | https://persistent.oaistatic.com/codex-app-prod/ChatGPT-latest-x64.dmg
    Perplexity | 15 | https://www.perplexity.ai/personal-computer
    Ollama | 14 | https://ollama.com/
    Cherry Studio | 13 | https://www.cherry-ai.com/
    AnythingLLM | 13 | https://anythingllm.com/
    DiffusionBee | 13 | https://diffusionbee.com/
    # Music and video
    Spotify | 13 | https://www.spotify.com/download/mac/
    Jellyfin Media Player | 14 | https://jellyfin.org/
    calibre | 15 | https://calibre-ebook.com/ | https://download.calibre-ebook.com/6.29.0/calibre-6.29.0.dmg
    NetNewsWire | 15 | https://netnewswire.com/ | https://github.com/Ranchero-Software/NetNewsWire/releases/download/mac-6.1.4/NetNewsWire6.1.4.zip
    # Games
    Epic Games Launcher | 13 | https://www.epicgames.com/
    Prism Launcher | 13 | https://prismlauncher.org/ | https://github.com/PrismLauncher/PrismLauncher/releases/download/11.1.1/PrismLauncher-macOS-11.1.1.zip
    CurseForge | 13 | https://curseforge.overwolf.com/
    itch | 13 | https://itch.io/app
    Moonlight | 13 | https://moonlight-stream.org/
    # Developer tools
    GitHub Desktop | 13 | https://desktop.github.com/download/
    Docker | 14 | https://www.docker.com/products/docker-desktop
    GitKraken | 13 | https://www.gitkraken.com/
    iTerm | 13 | https://iterm2.com/
    Ghostty | 13 | https://ghostty.org/
    Kiro | 13 | https://kiro.dev/
    Antigravity | 13 | https://antigravity.google/product/antigravity-2
    Podman Desktop | 13 | https://podman-desktop.io/
    MongoDB Compass | 13 | https://www.mongodb.com/products/compass
    RStudio | 13 | https://posit.co/products/open-source/rstudio/
    # Security
    Bitwarden | 13 | https://bitwarden.com/
    Proton Pass | 13 | https://proton.me/pass
    ProtonVPN | 14 | https://protonvpn.com/
    # Utilities
    Raycast | 26 | https://raycast.com/ | https://releases.raycast.com/releases/1.94.4/download?build=x86_64
    Rectangle | 14 | https://rectangleapp.com/
    Hidden Bar | 13 | https://github.com/consolelabs/hidden/
    Proton Drive | 13 | https://proton.me/drive
    qBittorrent | 13 | https://www.qbittorrent.org/ | https://downloads.sourceforge.net/qbittorrent/qbittorrent-mac/qbittorrent-5.0.5/qbittorrent-5.0.5.dmg
    Logi Options+ | 13 |  | https://download01.logi.com/web/ftp/pub/techsupport/optionsplus/logioptionsplus_installer_1.93.755983.zip
    """
}
