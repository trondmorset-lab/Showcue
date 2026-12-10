import XCTest
@testable import ShowCue

/// Dra og slipp i cuelista: ny rekkefølge og filnavn i lista. Samme tilfeller som i Windows-versjonen.
final class ReorderTests: XCTestCase {
    private func list(_ numbers: [String]) -> [Cue] {
        numbers.map { n in let c = Cue(type: .memo); c.number = n; return c }
    }
    private func get(_ l: [Cue], _ n: String) -> Cue { l.first { $0.number == n }! }
    private func order(_ l: [Cue]?) -> String { l.map { $0.map(\.number).joined(separator: ",") } ?? "nil" }

    func testMovingUpLandsAboveTheTarget() {
        let l = list(["A", "B", "C", "D"])
        XCTAssertEqual(order(SceneLogic.reorder(l, moving: [get(l, "D")], target: get(l, "B"))), "A,D,B,C")
    }

    func testMovingDownLandsBelowTheTarget() {
        let l = list(["A", "B", "C", "D"])
        XCTAssertEqual(order(SceneLogic.reorder(l, moving: [get(l, "A")], target: get(l, "C"))), "B,C,A,D")
    }

    func testSeveralCuesKeepTheirOrder() {
        let l = list(["A", "B", "C", "D", "E"])
        XCTAssertEqual(order(SceneLogic.reorder(l, moving: [get(l, "C"), get(l, "A")], target: get(l, "E"))), "B,D,E,A,C")
        XCTAssertEqual(order(SceneLogic.reorder(l, moving: [get(l, "E"), get(l, "D")], target: get(l, "A"))), "D,E,A,B,C")
    }

    func testNothingChangesWhenTheTargetIsDragged() {
        let l = list(["A", "B", "C"])
        XCTAssertNil(SceneLogic.reorder(l, moving: [get(l, "A"), get(l, "B")], target: get(l, "B")))
        XCTAssertNil(SceneLogic.reorder(l, moving: [], target: get(l, "B")))
        let outside = Cue(type: .memo)
        XCTAssertNil(SceneLogic.reorder(l, moving: [get(l, "A")], target: outside))
    }

    func testOnlyCuesInTheTargetsSceneMove() {
        let l = list(["A1", "B1", "A2", "B2"])
        l[0].scene = "A"; l[1].scene = "B"; l[2].scene = "A"; l[3].scene = "B"
        // Scenene ligger flettet i lista: bare A-cuene flyttes (A2 kommer over A1), B-cuene blir stående.
        XCTAssertEqual(order(SceneLogic.reorder(l, moving: [get(l, "A2")], target: get(l, "A1"))), "A2,A1,B1,B2")
        // A1 dras ned til A2: B1 står fortsatt mellom dem i lista, og A1 havner under A2.
        XCTAssertEqual(order(SceneLogic.reorder(l, moving: [get(l, "A1")], target: get(l, "A2"))), "B1,A2,A1,B2")
        // En cue fra en annen scene flyttes ikke.
        XCTAssertNil(SceneLogic.reorder(l, moving: [get(l, "B1")], target: get(l, "A2")))
    }

    func testFileListShowsTheFirstNamesAndTheRest() {
        XCTAssertEqual(Cue.fileList([]), "")
        XCTAssertEqual(Cue.fileList(["C:\\musikk\\a.wav"]), "a.wav")
        XCTAssertEqual(Cue.fileList(["/x/a.wav", "/x/b.wav"]), "a.wav, b.wav")
        XCTAssertEqual(Cue.fileList(["/x/a.wav", "/x/b.wav", "/x/c.wav", "/x/d.wav"]), "a.wav, b.wav +2")
        XCTAssertEqual(Cue.fileList(["", "/x/a.wav", " "]), "a.wav")
    }

    func testPlaylistAndSlideshowSummariesNameTheirFiles() {
        let p = Cue(type: .playlist)
        p.files = ["/x/a.wav", "/x/b.wav", "/x/c.wav"]
        XCTAssertTrue(p.summary.contains("a.wav, b.wav +1"), p.summary)
        let s = Cue(type: .slideshow)
        s.files = ["/x/1.png"]
        XCTAssertTrue(s.summary.contains("1.png"), s.summary)
        XCTAssertFalse(Cue(type: .playlist).summary.contains(":"))
    }
}
