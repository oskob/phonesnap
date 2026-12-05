import XCTest
@testable import PhoneSnap
final class ScreenRegionTests: XCTestCase {
    func testRetinaRegionUsesPixelsAndEvenDimensions() {
        XCTAssertEqual(ScreenRegion.pixelSize(rect:CGRect(x:143,y:81,width:501.5,height:301.5),scale:2),CGSize(width:1002,height:602))
    }
    func testLargeDisplayIsLimitedTo4K() {
        XCTAssertEqual(ScreenRegion.pixelSize(rect:CGRect(x:0,y:0,width:3000,height:2000),scale:2),CGSize(width:3840,height:2560))
    }
    func testSelectionIsDisplayLocalOnAnotherMonitor() {
        let region = ScreenRegion(displayID:42,rect:CGRect(x:100,y:50,width:800,height:600),scale:1)
        XCTAssertEqual(region.rect.origin,CGPoint(x:100,y:50))
        XCTAssertEqual(region.pixelSize,CGSize(width:800,height:600))
    }
}
