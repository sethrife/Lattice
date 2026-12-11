import Foundation
import LatticeKit

/// Sample data for the M1 prototype. M3 replaces it with a real vault.
enum SampleVault {
    static var topics: [Topic] { [lattice, onboarding, team, ideas] }

    private static func web(_ title: String, _ url: String, color: NamedTileColor? = nil, size: TileSize? = nil,
                            icon: TileIcon = .auto, desc: String? = nil) -> Tile {
        Tile(title: title, target: .web(URL(string: url)!), color: color.map(TileColor.named),
             size: size, icon: icon, desc: desc)
    }

    private static func copied(_ title: String, _ file: String, color: NamedTileColor? = nil, desc: String? = nil) -> Tile {
        Tile(title: title, target: .copiedFile(relativePath: "files/\(file)"), color: color.map(TileColor.named), desc: desc)
    }

    static var lattice: Topic {
        Topic(
            name: "Lattice",
            notes: [
                Note(fileName: "deploy-steps.md", body: deploySteps),
                Note(fileName: "architecture.md", body: """
                    # Architecture

                    A native SwiftUI shell with a bundled CodeMirror editor. See [[deploy-steps]].

                    - **VaultStore** owns the disk
                    - **TileFile** reads `_links.md` and `_files.md`
                    """),
                Note(fileName: "meeting-2026-12-09.md", body: """
                    # Meeting 2026-12-09

                    - [x] Agree on topics instead of tags
                    - [ ] Try the release zip on the work Mac
                    """),
            ],
            links: TileBoard(sections: [
                TileSection(title: nil, tiles: [
                    web("Repository", "https://github.example/lattice", icon: .symbol("chevron.left.forwardslash.chevron.right")),
                ]),
                TileSection(title: "Environments", tiles: [
                    web("Dev", "https://dev.lattice.example", color: .green),
                    web("Test", "https://test.lattice.example", color: .yellow),
                    web("Prod", "https://lattice.example", color: .red, size: .large, desc: "careful!"),
                ]),
                TileSection(title: "Docs", tiles: [
                    web("Spec", "https://wiki.example/lattice-spec", icon: .emoji("📘")),
                    web("Release notes", "https://wiki.example/lattice-releases", icon: .symbol("doc.text"),
                        desc: "What shipped, by version"),
                ]),
            ]),
            files: TileBoard(sections: [
                TileSection(title: "Runbooks", tiles: [copied("Runbook", "runbook.pdf", color: .red, desc: "on-call")]),
                TileSection(title: "Planning", tiles: [
                    copied("Q4 roadmap", "Q4 roadmap.docx"),
                    Tile(title: "All-hands recording", target: .linkedFile(URL(fileURLWithPath: "/Users/me/Movies/all-hands.mov")),
                         desc: "Linked, 1.2 GB"),
                ]),
            ])
        )
    }

    static var onboarding: Topic {
        Topic(
            name: "Onboarding",
            notes: [
                Note(fileName: "first-week.md", body: "# First week\n\n- [ ] Request accounts\n- [ ] Ask about the deploy rotation"),
                Note(fileName: "accounts-to-request.md", body: "# Accounts to request\n\n- VPN\n- Wiki\n- Build server"),
            ],
            links: TileBoard(sections: [TileSection(title: nil, tiles: [
                web("HR portal", "https://hr.example", color: .blue),
                web("Benefits", "https://benefits.example", color: .teal),
                web("IT help desk", "https://help.example", icon: .symbol("wrench.and.screwdriver")),
            ])]),
            files: TileBoard(sections: [TileSection(title: nil, tiles: [
                copied("Employee handbook", "Handbook.pdf"),
                copied("Org chart", "Org chart.pdf"),
            ])])
        )
    }

    static var team: Topic {
        Topic(
            name: "Team",
            notes: [
                Note(fileName: "one-on-ones.md", body: "# One-on-ones\n\nTopics to bring up next time."),
                Note(fileName: "team-rituals.md", body: "# Team rituals\n\n- Standup at 9:30\n- Retro every other Friday"),
            ],
            links: TileBoard(defaultSize: .small, sections: [TileSection(title: nil, tiles: [
                web("Team calendar", "https://calendar.example/team", color: .purple),
                web("Retro board", "https://retro.example", color: .orange),
            ])])
        )
    }

    static var ideas: Topic {
        Topic(name: "Ideas", notes: [
            Note(fileName: "ai-features.md", body: "# AI features\n\nSummarize this file, summarize this note."),
        ])
    }

    static let deploySteps = """
        # Deploy steps

        Release Lattice from `main`. Related: [[architecture]].

        ## Checklist
        - [x] Merge the release branch
        - [x] Update the version in `Info.plist.in`
        - [ ] Run the release script
        - [ ] Try the zip on the work Mac

        ## Command
        ```zsh
        SIGN_MODE=adhoc scripts/release.sh --publish
        ```

        ## Environments
        | Env | URL | Owner |
        |---|---|---|
        | Dev | dev.lattice.example | Me |
        | Prod | lattice.example | Me |
        """
}
