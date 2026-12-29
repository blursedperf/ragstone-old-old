import XCTest

/// Works the app with fingers, which the tests inside the app can't do.
final class Touch: XCTestCase {
    func testScrolling() {
        let app = XCUIApplication()
        app.launch()
        if app.buttons["Keep Notes on This iPhone"].waitForExistence(timeout: 5) { app.buttons["Keep Notes on This iPhone"].tap() }
        app.buttons["Drawbridge"].tap()
        let search = app.textFields["Search"]
        XCTAssert(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("+Long\n")
        let note = app.textViews.firstMatch
        XCTAssert(note.waitForExistence(timeout: 5))
        sleep(1)
        // It is already there if this has been run before.
        if (note.value as? String)?.contains("40w") != true { note.typeText("# Top\n" + (1...40).map { "\($0)w\n" }.joined()) }
        if app.buttons["Hide the keyboard"].exists { app.buttons["Hide the keyboard"].tap() }
        sleep(1)
        // To the top, wherever it was.
        for _ in 0..<3 { note.swipeDown() }
        sleep(1)
        let top = shoot("a-top")
        note.swipeUp()
        sleep(1)
        let lower = shoot("b-lower")
        XCTAssert(top != lower, "a swipe up scrolls the note")
        for _ in 0..<2 { note.swipeDown() }
        sleep(1)
        XCTAssert(shoot("c-back") != lower, "and a swipe down scrolls back")
        note.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.05)).tap()
        XCTAssert(app.buttons["Hide the keyboard"].waitForExistence(timeout: 3), "a tap still places the caret")
        _ = shoot("d-caret")
    }

    func testProperties() {
        let app = XCUIApplication()
        app.launch()
        if app.buttons["Keep Notes on This iPhone"].waitForExistence(timeout: 5) { app.buttons["Keep Notes on This iPhone"].tap() }
        app.buttons["Drawbridge"].tap()
        let search = app.textFields["Search"]
        XCTAssert(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("+Props\n")
        let note = app.textViews.firstMatch
        XCTAssert(note.waitForExistence(timeout: 5))
        sleep(1)
        if (note.value as? String)?.contains("40w") != true { note.typeText("---\nread: false\ncourt: High\n---\n" + (1...40).map { "\($0)w\n" }.joined()) }
        XCTAssert((note.value as? String)?.hasPrefix("---\nread: ") == true, "dashes stay as they are typed")
        if app.buttons["Hide the keyboard"].exists { app.buttons["Hide the keyboard"].tap() }
        for _ in 0..<3 { note.swipeDown() }
        let header = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Properties'")).firstMatch
        XCTAssert(header.waitForExistence(timeout: 3) && !app.buttons["read"].exists, "folded at first")
        header.tap()
        let read = app.buttons["read"], court = app.buttons["court"], before = read.value as? String
        XCTAssert(read.waitForExistence(timeout: 3))
        read.tap()
        XCTAssert(read.value as? String != before, "a tap checks it")
        XCTAssertFalse(app.buttons["Hide the keyboard"].exists, "and places no caret")
        let top = shoot("e-properties")
        court.press(forDuration: 0.02, thenDragTo: app.buttons["Open tabs"])
        sleep(1)
        XCTAssert(shoot("f-dragged") != top, "a drag that starts on the box scrolls")
        for _ in 0..<2 { note.swipeDown() }
        court.tap()
        XCTAssert(app.textFields["Value"].waitForExistence(timeout: 3), "a tap on a value opens its sheet")
        app.navigationBars.buttons["Done"].tap()
    }

    private func shoot(_ name: String) -> Data {
        let shot = XCUIScreen.main.screenshot(), picture = XCTAttachment(screenshot: shot)
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        // Without the clock at the top.
        guard let image = shot.image.cgImage else { return Data() }
        let page = image.cropping(to: CGRect(x: 0, y: image.height / 8, width: image.width, height: image.height * 3 / 4))
        return page.flatMap { UIImage(cgImage: $0).pngData() } ?? Data()
    }
}
