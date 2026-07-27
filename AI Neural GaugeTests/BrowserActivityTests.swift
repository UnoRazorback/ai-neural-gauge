import XCTest
@testable import AI_Neural_Gauge

final class BrowserActivityTests: XCTestCase {
    func testRecognizesCurrentOpenAIAndClaudeWebSurfacesWithoutPersistingTabTitleOrURL() {
        let chatGPT = AIWebActivityClassifier.activity(for: tab(title: "Private project review", url: "https://chatgpt.com/c/secret"))
        let codex = AIWebActivityClassifier.activity(for: tab(title: "Codex", url: "https://chatgpt.com/codex/tasks"))
        let claude = AIWebActivityClassifier.activity(for: tab(title: "Claude", url: "https://claude.ai/new"))

        XCTAssertEqual(chatGPT?.kind, .chatGPTWeb)
        XCTAssertEqual(codex?.kind, .codexWeb)
        XCTAssertEqual(claude?.kind, .claudeWeb)
        XCTAssertEqual(chatGPT?.detailNote, "ChatGPT")
        XCTAssertFalse(chatGPT?.detailDisplay().contains("Private project review") == true)
        XCTAssertFalse(chatGPT?.detailDisplay().contains("chatgpt.com") == true)
    }

    func testAutomationDenialIsNotReportedAsEmptySuccess() async {
        let scanner = BrowserActivityScanner(commandRunner: { _ in
            throw BrowserScanError.failed("Not authorized to send Apple events")
        })
        let sample = await scanner.scan(now: .fixture)

        XCTAssertTrue(sample.activities.isEmpty)
        XCTAssertEqual(
            sample.availability,
            .permissionDenied(message: "Browser activity requires Automation access.")
        )
    }

    func testStructuredJXAAutomationDenialIsNotReportedAsAvailable() async {
        let scanner = BrowserActivityScanner(commandRunner: { _ in
            #"{"tabs":[],"automationDenied":true}"#
        })

        let sample = await scanner.scan(now: .fixture)

        XCTAssertTrue(sample.activities.isEmpty)
        XCTAssertEqual(
            sample.availability,
            .permissionDenied(message: "Browser activity requires Automation access.")
        )
    }

    func testScannerCachesSuccessfulSourceForAtLeastFiveSeconds() async {
        let scanner = BrowserActivityScanner(commandRunner: { _ in
            #"[{"browser":"Safari","title":"Private","url":"https://chatgpt.com/"}]"#
        })

        _ = await scanner.scan(now: .fixture)
        let cached = await scanner.scan(now: .fixture.addingTimeInterval(4))

        XCTAssertEqual(cached.activities.map(\.kind), [.chatGPTWeb])
        XCTAssertEqual(cached.availability, .available)
    }

    private func tab(title: String, url: String) -> BrowserTab {
        BrowserTab(browser: "Safari", title: title, url: url)
    }
}

private extension Date {
    static let fixture = Date(timeIntervalSince1970: 1_700_000_000)
}
