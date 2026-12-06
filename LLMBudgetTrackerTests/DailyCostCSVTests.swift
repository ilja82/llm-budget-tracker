import Darwin
import XCTest

final class DailyCostCSVTests: XCTestCase {
    func testEmptyInputContainsOnlyHeaderAndFinalCRLF() {
        XCTAssertEqual(Array(DailyCostCSV.text(rows: []).utf8), Array("date,model,spend\r\n".utf8))
    }

    func testPreservesDayAndPartOrderAndReportedTotals() {
        let rows = [
            row("2026-12-01", total: 5, parts: [part("second", 4), part("first", 2)], exceeds: true),
            row("2026-12-06", total: 3, parts: [
                part("Other / unattributed", 1), part("Unattributed", 2),
            ]),
            row("2026-12-03", total: 0),
        ]
        let expected = "date,model,spend\r\n"
            + "2026-12-01,second,4.0\r\n"
            + "2026-12-01,first,2.0\r\n"
            + "2026-12-01,Total,5.0\r\n"
            + "2026-12-06,Other / unattributed,1.0\r\n"
            + "2026-12-06,Unattributed,2.0\r\n"
            + "2026-12-06,Total,3.0\r\n"
            + "2026-12-03,Total,0.0\r\n"

        XCTAssertEqual(Array(DailyCostCSV.text(rows: rows).utf8), Array(expected.utf8))
    }

    func testEscapesCSVFieldsWithoutChangingTheirContents() {
        let cases = [
            ("ordinary", "ordinary"),
            ("model,variant", "\"model,variant\""),
            ("model\"variant", "\"model\"\"variant\""),
            ("model\rvariant", "\"model\rvariant\""),
            ("model\nvariant", "\"model\nvariant\""),
            ("model\r\nvariant", "\"model\r\nvariant\""),
            ("模型 🦊 café", "模型 🦊 café"),
            ("", ""),
        ]
        for (name, field) in cases {
            assertModel(name, encodedAs: field)
        }
    }

    func testPrefixesExactlyTheSpecifiedInitialCharactersBeforeQuoting() {
        let cases = [
            ("=1+1", "'=1+1"),
            ("+model", "'+model"),
            ("-model", "'-model"),
            ("@model", "'@model"),
            ("\tmodel", "'\tmodel"),
            ("\rmodel", "\"'\rmodel\""),
            ("\r\nmodel", "\"'\r\nmodel\""),
            ("=SUM(1,2)", "\"'=SUM(1,2)\""),
            ("+\"model\"", "\"'+\"\"model\"\"\""),
            ("'=1+1", "'=1+1"),
            (" =1+1", " =1+1"),
            ("\n=1+1", "\"\n=1+1\""),
        ]
        for (name, field) in cases {
            assertModel(name, encodedAs: field)
        }
    }

    func testEscapesStoredDayKeysAsFields() {
        let text = DailyCostCSV.text(rows: [row("day,\"key\"", total: 0)])
        XCTAssertEqual(text, "date,model,spend\r\n\"day,\"\"key\"\"\",Total,0.0\r\n")
    }

    func testStoredAmountsUseDotDecimalsUnderGermanLocale() throws {
        let originalLocale = String(cString: try XCTUnwrap(setlocale(LC_NUMERIC, nil)))
        let originalAppleLocale = UserDefaults.standard.object(forKey: "AppleLocale")
        defer {
            setlocale(LC_NUMERIC, originalLocale)
            if let originalAppleLocale {
                UserDefaults.standard.set(originalAppleLocale, forKey: "AppleLocale")
            } else {
                UserDefaults.standard.removeObject(forKey: "AppleLocale")
            }
        }
        XCTAssertNotNil(setlocale(LC_NUMERIC, "de_DE.UTF-8"))
        UserDefaults.standard.set("de_DE", forKey: "AppleLocale")
        XCTAssertEqual(String(cString: localeconv().pointee.decimal_point), ",")
        let amounts = [0.0, 1234.56, 1.004, 0.000001, -2.345]
        let fields = ["0.0", "1234.56", "1.004", "0.000001", "-2.345"]
        for (amount, field) in zip(amounts, fields) {
            let text = DailyCostCSV.text(rows: [row("2026-12-06", total: amount, parts: [part("model", amount)])])
            XCTAssertEqual(
                text,
                "date,model,spend\r\n2026-12-06,model,\(field)\r\n2026-12-06,Total,\(field)\r\n"
            )
        }
    }

    func testExpandsScientificNotationWithoutRounding() {
        let cases: [(Double, String)] = [
            (1e20, "100000000000000000000"),
            (-1e-8, "-0.00000001"),
            (1.2345678901234567, "1.2345678901234567"),
        ]
        for (amount, field) in cases {
            XCTAssertEqual(
                DailyCostCSV.text(rows: [row("2026-12-06", total: amount)]),
                "date,model,spend\r\n2026-12-06,Total,\(field)\r\n"
            )
        }
    }

    private func assertModel(
        _ name: String, encodedAs field: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        let text = DailyCostCSV.text(rows: [row("2026-12-06", total: 1, parts: [part(name, 1)])])
        let expected = "date,model,spend\r\n2026-12-06,\(field),1.0\r\n2026-12-06,Total,1.0\r\n"
        XCTAssertEqual(Array(text.utf8), Array(expected.utf8), file: file, line: line)
    }

    private func row(
        _ date: String, total: Double, parts: [DailyCostPart] = [], exceeds: Bool = false
    ) -> DailyCostRow {
        DailyCostRow(date: date, total: total, parts: parts, partsExceedTotal: exceeds)
    }

    private func part(_ name: String, _ spend: Double) -> DailyCostPart {
        DailyCostPart(name: name, spend: spend)
    }
}
