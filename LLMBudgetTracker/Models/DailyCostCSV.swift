import Foundation

enum DailyCostCSV {
    static func text(rows: [DailyCostRow]) -> String {
        var records = ["date,model,spend"]
        for row in rows {
            let date = escapedField(row.date)
            for part in row.parts {
                records.append("\(date),\(modelField(part.name)),\(spendField(part.spend))")
            }
            records.append("\(date),Total,\(spendField(row.total))")
        }
        return records.joined(separator: "\r\n") + "\r\n"
    }

    private static func escapedField(_ value: String) -> String {
        guard value.rangeOfCharacter(from: CharacterSet(charactersIn: ",\"\r\n")) != nil else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func modelField(_ name: String) -> String {
        let initials = CharacterSet(charactersIn: "=+-@\t\r")
        let needsPrefix = name.unicodeScalars.first.map { initials.contains($0) } ?? false
        return escapedField(needsPrefix ? "'" + name : name)
    }

    private static func spendField(_ spend: Double) -> String {
        let text = String(spend)
        let components = text.split(separator: "e")
        guard components.count == 2, let exponent = Int(components[1]) else { return text }
        let mantissa = components[0].filter { $0 != "-" }
        let parts = mantissa.split(separator: ".")
        let digits = parts.joined()
        let point = parts[0].count + exponent
        let sign = spend.sign == .minus ? "-" : ""
        if point <= 0 {
            return sign + "0." + String(repeating: "0", count: -point) + digits
        }
        if point >= digits.count {
            return sign + digits + String(repeating: "0", count: point - digits.count)
        }
        let index = digits.index(digits.startIndex, offsetBy: point)
        return sign + digits[..<index] + "." + digits[index...]
    }
}
