// The keyboard in the simulator, typed on as a person would: the app's Try
// field, Diafon picked with the system's globe, keys tapped by their
// accessibility ids (key:s, key:space, key:delete…), the field read back.
// `make uitest`.
import XCTest

final class KeyboardTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    private func key(_ id: String) -> XCUIElement { app.descendants(matching: .any)["key:" + id] }

    private var field: XCUIElement {
        app.textViews["trial"].exists ? app.textViews["trial"] : app.textFields["trial"]
    }

    private var value: String {
        let v = field.value as? String ?? ""
        return v == "type sy cy aq" ? "" : v      // the placeholder
    }

    /// A fresh app with Diafon up in the Try field.
    private func start() {
        app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Setup"].firstMatch.tap()        // the Try field is on the Setup tab
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        for _ in 0..<4 {
            if key("s").waitForExistence(timeout: 2) { return }
            app.buttons["Next keyboard"].firstMatch.tap()
        }
        XCTFail("Diafon did not come up")
    }

    private func type(_ text: String) {
        for c in text {
            switch c {
            case " ": key("space").tap()
            case "⌫": key("delete").tap()
            default:
                if c.isUppercase { key("shift").tap() }
                key(String(c).lowercased()).tap()
            }
        }
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func cases(_ mode: String) {
        start()
        type("sy cq aq")
        shot("\(mode): sy cq aq")
        XCTAssertEqual(value, "ș c̣ á", "\(mode): stream")

        start()
        type("nyany")
        XCTAssertEqual(value, "n̦an̦", "\(mode): before backspace")
        type("⌫⌫")
        XCTAssertEqual(value, "n̦a", "\(mode): backspace through the tail")
        type("⌫")
        XCTAssertEqual(value, "n̦", "\(mode): backspace on final text")
        type("⌫")
        XCTAssertEqual(value, "", "\(mode): backspace takes the letter with its mark")

        start()
        type("Zo1 Tqw")                                    // shift, a tone digit, a mark key
        shot("\(mode): Zo1 Tqw")
        XCTAssertEqual(value, "Zoˉ T̤", "\(mode): capitals and tones")

        start()
        type("ok haqrt")                                  // heart: its emoji offered on the strip
        let heart = app.buttons["❤️"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 5), "\(mode): no ❤️ offered for haqrt")
        shot("\(mode): emoji for haqrt")
        heart.tap()
        XCTAssertEqual(value, "ok ❤️", "\(mode): the emoji takes the word's place")

        start()
        type("ok  ")                                      // two spaces after a word: a full stop
        XCTAssertEqual(value, "ok. ", "\(mode): double space")
    }

    /// With a word selected the digits stay, and the key at the strip's end converts it.
    func testSelection() {
        start()
        type("ok haz")
        field.doubleTap()                                 // selects the last word
        let convert = app.buttons["strip:convert"].firstMatch
        XCTAssertTrue(convert.waitForExistence(timeout: 5), "no convert key with a selection")
        shot("selection")
        key("5").tap()
        XCTAssertEqual(value, "ok 5", "a digit takes the selection's place")
        XCTAssertFalse(convert.exists, "the convert key stayed with nothing selected")

        start()
        type("ok haz")
        field.doubleTap()
        XCTAssertTrue(convert.waitForExistence(timeout: 5), "no convert key with a selection")
        convert.tap()
        XCTAssertEqual(value, "ok haz", "the selection, converted")
        XCTAssertFalse(convert.waitForExistence(timeout: 2), "the convert key stayed after converting")
    }

    /// The logo key held: the one setting in the strip. An emoji offer stays through one space.
    func testSetting() {
        start()
        type("ok haqrt ")
        let heart = app.buttons["❤️"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 5), "the offer went with the first space")
        shot("offer kept after a space")
        heart.tap()
        XCTAssertEqual(value, "ok ❤️ ", "the emoji takes the word's place after a space")

        start()
        type("tw ")
        XCTAssertEqual(value, "tw ", "a key the letter does not take writes itself")
        let row = app.switches["setting:plainUnused"].firstMatch, done = app.buttons["setting:done"].firstMatch
        key("diafon").press(forDuration: 1.0)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no settings under the held logo key")
        shot("settings: writes itself")
        row.tap()
        shot("settings: writes nothing")
        done.tap()
        XCTAssertTrue(key("s").waitForExistence(timeout: 5), "the keys did not come back")
        type("tw tww")
        XCTAssertEqual(value, "tw t tw", "the key writes nothing, doubled it writes its letter")
        key("diafon").press(forDuration: 1.0)               // and back, for the tests after this one
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        done.tap()
        type(" tw")
        XCTAssertEqual(value, "tw t tw tw", "the setting, back")
    }

    func testTyping() {
        cases("replace")
    }
}
