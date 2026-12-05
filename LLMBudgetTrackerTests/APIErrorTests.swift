import XCTest

final class APIErrorTests: XCTestCase {
    func testStatusCode() {
        XCTAssertEqual(APIError.httpError(200).statusCode, 200)
        XCTAssertEqual(APIError.httpError(404).statusCode, 404)
        XCTAssertEqual(APIError.httpError(500).statusCode, 500)
        XCTAssertNil(APIError.invalidURL.statusCode)
    }

    func testIsAuthFailureOnlyFor401And403() {
        XCTAssertTrue(APIError.httpError(401).isAuthFailure)
        XCTAssertTrue(APIError.httpError(403).isAuthFailure)
        for code in [200, 404, 429, 500] {
            XCTAssertFalse(APIError.httpError(code).isAuthFailure, "\(code)")
        }
        XCTAssertFalse(APIError.invalidURL.isAuthFailure)
    }

    func testIsRateLimitedOnlyFor429() {
        XCTAssertTrue(APIError.httpError(429).isRateLimited)
        for code in [200, 401, 403, 404, 500] {
            XCTAssertFalse(APIError.httpError(code).isRateLimited, "\(code)")
        }
        XCTAssertFalse(APIError.invalidURL.isRateLimited)
    }
}
