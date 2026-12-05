import XCTest
@testable import PhoneSnap
final class CropGeometryTests: XCTestCase {
    func testLetterboxing() {
        XCTAssertEqual(CropGeometry.fit(CGSize(width:1600,height:900),in:CGRect(x:0,y:0,width:800,height:600)),CGRect(x:0,y:75,width:800,height:450))
    }
    func testReverseDragAndClipping() {
        XCTAssertEqual(CropGeometry.selection(from:CGPoint(x:80,y:90),to:CGPoint(x:-20,y:10),within:CGRect(x:10,y:20,width:100,height:100)),CGRect(x:10,y:20,width:70,height:70))
    }
    func testEmptyImage() { XCTAssertEqual(CropGeometry.fit(.zero,in:CGRect(x:0,y:0,width:100,height:100)),.zero) }
}
