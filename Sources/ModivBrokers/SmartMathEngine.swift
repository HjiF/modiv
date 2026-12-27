import Foundation

// MARK: - Natural Language Smart Calculator Models (Soulver 3 + Numi Replacement)

public struct CalcSheet: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var content: String
    public var updatedAt: Date

    public init(id: UUID = UUID(), title: String, content: String, updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.content = content
        self.updatedAt = updatedAt
    }

    public static let builtInSamples: [CalcSheet] = [
        CalcSheet(
            title: "월간 생활비 · 예산",
            content: """
            # 월간 고정 지출 계산
            월세 = 850000
            관리비 = 120000
            식비 = 450000
            고정합계 = 월세 + 관리비 + 식비
            예비비 = 고정합계의 15%
            고정합계 + 예비비
            """
        ),
        CalcSheet(
            title: "SaaS 견적 · 환율",
            content: """
            # 해외 구독 환율 변환
            199 USD to KRW
            35000원 -> USD
            120000에서 20% 할인
            prev + 10%
            """
        ),
        CalcSheet(
            title: "단위 · 평수 · 날짜",
            content: """
            # 실생활 단위 변환
            32평 to m2
            84 m2 to 평
            2.5 TB to GB
            100 km to mile
            오늘 + 90일
            """
        )
    ]
}

public struct CalcLineResult: Identifiable, Sendable, Equatable {
    public var id: Int { lineIndex }
    public let lineIndex: Int
    public let rawText: String
    public let numericValue: Double?
    public let formatted: String
    public let unitLabel: String?
    public let assignedVariable: String?

    public init(
        lineIndex: Int,
        rawText: String,
        numericValue: Double?,
        formatted: String,
        unitLabel: String? = nil,
        assignedVariable: String? = nil
    ) {
        self.lineIndex = lineIndex
        self.rawText = rawText
        self.numericValue = numericValue
        self.formatted = formatted
        self.unitLabel = unitLabel
        self.assignedVariable = assignedVariable
    }
}

public struct CalcSheetEvaluation: Sendable, Equatable {
    public let lines: [CalcLineResult]
    public let grandTotal: Double
    public let average: Double
    public let numericCount: Int

    public init(lines: [CalcLineResult], grandTotal: Double, average: Double, numericCount: Int) {
        self.lines = lines
        self.grandTotal = grandTotal
        self.average = average
        self.numericCount = numericCount
    }
}

// MARK: - SmartMathEngine (Pure Recursive-Descent + Natural Language + Units + FX + Dates)

public final class SmartMathEngine: @unchecked Sendable {
    public static let shared = SmartMathEngine()

    /// 오프라인 기준 환율 (1 USD 기준, 사용자 커스텀 수정 가능)
    public static let defaultRatesPerUSD: [String: Double] = [
        "USD": 1.0,
        "KRW": 1400.0,
        "JPY": 152.0,
        "EUR": 0.92,
        "GBP": 0.79,
        "CNY": 7.25
    ]

    private let lock = NSLock()
    private var sheets: [CalcSheet] = CalcSheet.builtInSamples
    private var ratesPerUSD: [String: Double] = SmartMathEngine.defaultRatesPerUSD
    public var onPersistSheets: (@Sendable (String) -> Void)?

    public init() {}

    public func currentSheets() -> [CalcSheet] {
        lock.lock()
        defer { lock.unlock() }
        return sheets
    }

    public func setSheets(_ updated: [CalcSheet]) {
        lock.lock()
        sheets = updated
        let cb = onPersistSheets
        lock.unlock()
        if let data = try? JSONEncoder().encode(updated), let json = String(data: data, encoding: .utf8) {
            cb?(json)
        }
    }

    public func importSheetsJSON(_ json: String) {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([CalcSheet].self, from: data), !decoded.isEmpty else { return }
        lock.lock()
        sheets = decoded
        lock.unlock()
    }

    public func exportSheetsJSON() -> String {
        let cur = currentSheets()
        guard let data = try? JSONEncoder().encode(cur), let s = String(data: data, encoding: .utf8) else { return "[]" }
        return s
    }

    public func currentRates() -> [String: Double] {
        lock.lock()
        defer { lock.unlock() }
        return ratesPerUSD
    }

    public func updateRate(currency: String, perUSD: Double) {
        guard perUSD > 0 else { return }
        lock.lock()
        ratesPerUSD[currency.uppercased()] = perUSD
        lock.unlock()
    }

    public func evaluateSheet(content: String, now: Date = Date()) -> CalcSheetEvaluation {
        let rates = currentRates()
        let rawLines = content.components(separatedBy: .newlines)
        var vars: [String: Double] = [:]
        var results: [CalcLineResult] = []
        var prevValue: Double = 0
        var runningTotal: Double = 0
        var numericCount = 0

        for (idx, raw) in rawLines.enumerated() {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix("//") {
                results.append(CalcLineResult(lineIndex: idx, rawText: raw, numericValue: nil, formatted: ""))
                continue
            }

            // 변수 할당 분리 (예: "월세 = 850000")
            var assignedVar: String?
            var exprText = trimmed
            if let eqIdx = trimmed.firstIndex(of: "="), !trimmed.contains("=="), !trimmed.contains("->") {
                let lhs = trimmed[..<eqIdx].trimmingCharacters(in: .whitespaces)
                let rhs = trimmed[trimmed.index(after: eqIdx)...].trimmingCharacters(in: .whitespaces)
                if !lhs.isEmpty && !rhs.isEmpty && !lhs.contains(" ") {
                    assignedVar = lhs
                    exprText = rhs
                }
            }

            // 1) 날짜 계산 ("오늘 + 90일", "today + 3 weeks", "2026-12-31 - 2026-12-27")
            if let dateRes = Self.evaluateDateExpression(exprText, now: now) {
                results.append(CalcLineResult(lineIndex: idx, rawText: raw, numericValue: dateRes.daysValue, formatted: dateRes.formatted, unitLabel: dateRes.unit, assignedVariable: assignedVar))
                if let d = dateRes.daysValue {
                    if let v = assignedVar { vars[v] = d }
                    vars["line\(idx + 1)"] = d
                    prevValue = d
                }
                continue
            }

            // 2) 통화 변환 ("199 USD to KRW", "50000원 -> USD")
            if let fxRes = Self.evaluateCurrencyConversion(exprText, rates: rates) {
                let fmt = Self.formatNumber(fxRes.value) + " " + fxRes.unit
                results.append(CalcLineResult(lineIndex: idx, rawText: raw, numericValue: fxRes.value, formatted: fmt, unitLabel: fxRes.unit, assignedVariable: assignedVar))
                if let v = assignedVar { vars[v] = fxRes.value }
                vars["line\(idx + 1)"] = fxRes.value
                prevValue = fxRes.value
                runningTotal += fxRes.value
                numericCount += 1
                continue
            }

            // 3) 단위 변환 ("32평 to m2", "2.5 TB to GB", "100 km to mile")
            if let unitRes = Self.evaluateUnitConversion(exprText) {
                let fmt = Self.formatNumber(unitRes.value) + " " + unitRes.unit
                results.append(CalcLineResult(lineIndex: idx, rawText: raw, numericValue: unitRes.value, formatted: fmt, unitLabel: unitRes.unit, assignedVariable: assignedVar))
                if let v = assignedVar { vars[v] = unitRes.value }
                vars["line\(idx + 1)"] = unitRes.value
                prevValue = unitRes.value
                runningTotal += unitRes.value
                numericCount += 1
                continue
            }

            // 4) 자연어 퍼센트 및 일반 수식 평가
            var env = vars
            env["prev"] = prevValue
            env["total"] = runningTotal
            env["sum"] = runningTotal
            env["avg"] = numericCount > 0 ? (runningTotal / Double(numericCount)) : 0

            let normalized = Self.normalizeNaturalPercent(exprText, env: env)
            if let val = Self.evaluateArithmetic(normalized, env: env), val.isFinite {
                let fmt = Self.formatNumber(val)
                results.append(CalcLineResult(lineIndex: idx, rawText: raw, numericValue: val, formatted: fmt, assignedVariable: assignedVar))
                if let v = assignedVar { vars[v] = val }
                vars["line\(idx + 1)"] = val
                prevValue = val
                runningTotal += val
                numericCount += 1
            } else {
                results.append(CalcLineResult(lineIndex: idx, rawText: raw, numericValue: nil, formatted: ""))
            }
        }

        let avg = numericCount > 0 ? runningTotal / Double(numericCount) : 0
        return CalcSheetEvaluation(lines: results, grandTotal: runningTotal, average: avg, numericCount: numericCount)
    }

    public func exportMarkdown(sheet: CalcSheet) -> String {
        let eval = evaluateSheet(content: sheet.content)
        var out = ["# \(sheet.title)", "", "| 수식 / 메모 | 결과 |", "|---|---:|"]
        for line in eval.lines where !line.rawText.trimmingCharacters(in: .whitespaces).isEmpty {
            out.append("| \(line.rawText.replacingOccurrences(of: "|", with: "\\|")) | \(line.formatted) |")
        }
        out.append("| **합계** | **\(Self.formatNumber(eval.grandTotal))** |")
        return out.joined(separator: "\n")
    }

    public func estimatedMemoryBytes() -> UInt64 {
        UInt64(16 * 1024 + currentSheets().count * 1024)
    }

    public func execute(command: String, arguments: [String: String]) -> [String: Any] {
        switch command {
        case "soulver.eval":
            let expr = arguments["expr"] ?? ""
            let ev = evaluateSheet(content: expr)
            return ["ok": true, "total": ev.grandTotal, "formatted": ev.lines.last?.formatted ?? ""]
        default:
            return ["ok": false, "error": "unknown_soulver_command", "command": command]
        }
    }

    // MARK: - Natural Percent, Currency, Unit & Date Evaluators

    private static func normalizeNaturalPercent(_ text: String, env: [String: Double]) -> String {
        var s = text.replacingOccurrences(of: ",", with: "")
        // "80000에서 15% 할인" -> "(80000) * (1 - 15/100)"
        if let regex = try? NSRegularExpression(pattern: #"^(.+?)\s*에서\s*([0-9.]+)\s*%\s*할인$"#),
           let m = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
           let r1 = Range(m.range(at: 1), in: s), let r2 = Range(m.range(at: 2), in: s) {
            return "(\(s[r1])) * (1 - (\(s[r2])) / 100)"
        }
        // "50000의 20%" -> "(50000) * (20 / 100)"
        if let regex = try? NSRegularExpression(pattern: #"^(.+?)\s*의\s*([0-9.]+)\s*%$"#),
           let m = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
           let r1 = Range(m.range(at: 1), in: s), let r2 = Range(m.range(at: 2), in: s) {
            return "(\(s[r1])) * ((\(s[r2])) / 100)"
        }
        // "20% of 500"
        if let regex = try? NSRegularExpression(pattern: #"^([0-9.]+)\s*%\s+of\s+(.+)$"#, options: .caseInsensitive),
           let m = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
           let r1 = Range(m.range(at: 1), in: s), let r2 = Range(m.range(at: 2), in: s) {
            return "(\(s[r2])) * ((\(s[r1])) / 100)"
        }
        // "A + 10%" / "A - 15%"
        if let regex = try? NSRegularExpression(pattern: #"^(.+?)\s*([+-])\s*([0-9.]+)\s*%$"#),
           let m = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
           let r1 = Range(m.range(at: 1), in: s), let r2 = Range(m.range(at: 2), in: s), let r3 = Range(m.range(at: 3), in: s) {
            let op = String(s[r2])
            return "(\(s[r1])) * (1 \(op) (\(s[r3])) / 100)"
        }
        // 단독 "15%" -> "(15 / 100)"
        if let regex = try? NSRegularExpression(pattern: #"([0-9.]+)\s*%"#) {
            s = regex.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "($1 / 100)")
        }
        _ = env
        return s
    }

    private static func evaluateCurrencyConversion(_ text: String, rates: [String: Double]) -> (value: Double, unit: String)? {
        let pattern = #"^([0-9,.\s]+)\s*(USD|KRW|JPY|EUR|GBP|CNY|원|달러|엔|유로)\s*(?:to|in|->|=>|을|를)?\s*(USD|KRW|JPY|EUR|GBP|CNY|원|달러|엔|유로)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let rVal = Range(m.range(at: 1), in: text),
              let rFrom = Range(m.range(at: 2), in: text),
              let rTo = Range(m.range(at: 3), in: text),
              let amount = Double(text[rVal].replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)) else {
            return nil
        }
        let fromCode = canonicalCurrency(String(text[rFrom]))
        let toCode = canonicalCurrency(String(text[rTo]))
        guard let fromRate = rates[fromCode], let toRate = rates[toCode], fromRate > 0 else { return nil }
        let usd = amount / fromRate
        return (usd * toRate, toCode)
    }

    private static func canonicalCurrency(_ raw: String) -> String {
        switch raw.uppercased() {
        case "원": return "KRW"
        case "달러": return "USD"
        case "엔": return "JPY"
        case "유로": return "EUR"
        default: return raw.uppercased()
        }
    }

    private static func evaluateUnitConversion(_ text: String) -> (value: Double, unit: String)? {
        let pattern = #"^([0-9,.\s-]+)\s*([a-zA-Z가-힣0-9]+)\s*(?:to|in|->|=>)\s*([a-zA-Z가-힣0-9]+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let rVal = Range(m.range(at: 1), in: text),
              let rFrom = Range(m.range(at: 2), in: text),
              let rTo = Range(m.range(at: 3), in: text),
              let amount = Double(text[rVal].replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)) else {
            return nil
        }
        let from = String(text[rFrom]).lowercased()
        let to = String(text[rTo]).lowercased()

        // 온도
        if (from == "c" || from == "f" || from == "k") && (to == "c" || to == "f" || to == "k") {
            let celsius: Double
            switch from {
            case "c": celsius = amount
            case "f": celsius = (amount - 32.0) * 5.0 / 9.0
            default: celsius = amount - 273.15
            }
            let out: Double
            switch to {
            case "c": out = celsius
            case "f": out = celsius * 9.0 / 5.0 + 32.0
            default: out = celsius + 273.15
            }
            return (out, to.uppercased())
        }

        let groups: [[String: Double]] = [
            // 길이 (meter)
            ["mm": 0.001, "cm": 0.01, "m": 1.0, "km": 1000.0, "in": 0.0254, "inch": 0.0254, "ft": 0.3048, "yd": 0.9144, "mi": 1609.344, "mile": 1609.344],
            // 무게 (gram)
            ["mg": 0.001, "g": 1.0, "kg": 1000.0, "oz": 28.349523, "lb": 453.59237],
            // 데이터 (byte, 1024 기준)
            ["b": 1.0, "kb": 1024.0, "mb": 1048576.0, "gb": 1073741824.0, "tb": 1099511627776.0],
            // 면적 (m2, 한국 평 포함)
            ["m2": 1.0, "sqm": 1.0, "평": 3.305785, "pyeong": 3.305785],
            // 시간 (second)
            ["s": 1.0, "sec": 1.0, "min": 60.0, "h": 3600.0, "hr": 3600.0, "day": 86400.0]
        ]

        for g in groups {
            if let fFactor = g[from], let tFactor = g[to] {
                return (amount * fFactor / tFactor, String(text[rTo]))
            }
        }
        return nil
    }

    private static func evaluateDateExpression(_ text: String, now: Date) -> (formatted: String, daysValue: Double?, unit: String?)? {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let cal = Calendar.current

        // "오늘 + 90일" / "today + 30 days" / "today - 2 weeks"
        let addPat = #"^(오늘|today)\s*([+-])\s*(\d+)\s*(일|주|개월|day|days|week|weeks|month|months)$"#
        if let regex = try? NSRegularExpression(pattern: addPat, options: .caseInsensitive),
           let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let rOp = Range(m.range(at: 2), in: text),
           let rNum = Range(m.range(at: 3), in: text),
           let rUnit = Range(m.range(at: 4), in: text),
           let n = Int(text[rNum]) {
            let sign = text[rOp] == "-" ? -1 : 1
            let unit = text[rUnit].lowercased()
            let comp: Calendar.Component
            let mult: Int
            if unit.hasPrefix("주") || unit.hasPrefix("week") {
                comp = .day; mult = 7
            } else if unit.hasPrefix("개월") || unit.hasPrefix("month") {
                comp = .month; mult = 1
            } else {
                comp = .day; mult = 1
            }
            if let target = cal.date(byAdding: comp, value: sign * n * mult, to: now) {
                return (df.string(from: target), nil, nil)
            }
        }

        // "2026-12-31 - 2026-12-27"
        let diffPat = #"^(\d{4}-\d{2}-\d{2})\s*-\s*(\d{4}-\d{2}-\d{2})$"#
        if let regex = try? NSRegularExpression(pattern: diffPat),
           let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let r1 = Range(m.range(at: 1), in: text), let r2 = Range(m.range(at: 2), in: text),
           let d1 = df.date(from: String(text[r1])), let d2 = df.date(from: String(text[r2])) {
            let days = cal.dateComponents([.day], from: d2, to: d1).day ?? 0
            return ("\(days)일", Double(days), "일")
        }
        return nil
    }

    // MARK: - Recursive Descent Arithmetic Parser

    private enum Token: Equatable {
        case number(Double)
        case ident(String)
        case op(Character)
        case lparen
        case rparen
    }

    public static func evaluateArithmetic(_ expr: String, env: [String: Double] = [:]) -> Double? {
        let tokens = tokenize(expr)
        guard !tokens.isEmpty else { return nil }
        var pos = 0
        guard let val = parseAddSub(tokens: tokens, pos: &pos, env: env), pos == tokens.count else {
            return nil
        }
        return val
    }

    private static func tokenize(_ s: String) -> [Token] {
        var tokens: [Token] = []
        var i = s.startIndex
        while i < s.endIndex {
            let c = s[i]
            if c.isWhitespace {
                i = s.index(after: i)
            } else if c.isNumber || c == "." {
                var end = i
                while end < s.endIndex && (s[end].isNumber || s[end] == ".") {
                    end = s.index(after: end)
                }
                if let num = Double(s[i..<end]) {
                    tokens.append(.number(num))
                } else {
                    return []
                }
                i = end
            } else if c == "(" {
                tokens.append(.lparen); i = s.index(after: i)
            } else if c == ")" {
                tokens.append(.rparen); i = s.index(after: i)
            } else if "+-*/^".contains(c) {
                tokens.append(.op(c)); i = s.index(after: i)
            } else if c.isLetter || c == "_" {
                var end = i
                while end < s.endIndex && (s[end].isLetter || s[end].isNumber || s[end] == "_") {
                    end = s.index(after: end)
                }
                tokens.append(.ident(String(s[i..<end])))
                i = end
            } else {
                return []
            }
        }
        return tokens
    }

    private static func parseAddSub(tokens: [Token], pos: inout Int, env: [String: Double]) -> Double? {
        guard var left = parseMulDiv(tokens: tokens, pos: &pos, env: env) else { return nil }
        while pos < tokens.count {
            if case .op(let c) = tokens[pos], c == "+" || c == "-" {
                pos += 1
                guard let right = parseMulDiv(tokens: tokens, pos: &pos, env: env) else { return nil }
                left = (c == "+") ? left + right : left - right
            } else {
                break
            }
        }
        return left
    }

    private static func parseMulDiv(tokens: [Token], pos: inout Int, env: [String: Double]) -> Double? {
        guard var left = parsePower(tokens: tokens, pos: &pos, env: env) else { return nil }
        while pos < tokens.count {
            if case .op(let c) = tokens[pos], c == "*" || c == "/" {
                pos += 1
                guard let right = parsePower(tokens: tokens, pos: &pos, env: env) else { return nil }
                if c == "/" && abs(right) < 1e-15 { return nil }
                left = (c == "*") ? left * right : left / right
            } else {
                break
            }
        }
        return left
    }

    private static func parsePower(tokens: [Token], pos: inout Int, env: [String: Double]) -> Double? {
        guard let base = parseUnary(tokens: tokens, pos: &pos, env: env) else { return nil }
        if pos < tokens.count, case .op("^") = tokens[pos] {
            pos += 1
            guard let exp = parsePower(tokens: tokens, pos: &pos, env: env) else { return nil }
            return pow(base, exp)
        }
        return base
    }

    private static func parseUnary(tokens: [Token], pos: inout Int, env: [String: Double]) -> Double? {
        guard pos < tokens.count else { return nil }
        if case .op("-") = tokens[pos] {
            pos += 1
            return parseUnary(tokens: tokens, pos: &pos, env: env).map { -$0 }
        }
        if case .op("+") = tokens[pos] {
            pos += 1
            return parseUnary(tokens: tokens, pos: &pos, env: env)
        }
        return parsePrimary(tokens: tokens, pos: &pos, env: env)
    }

    private static func parsePrimary(tokens: [Token], pos: inout Int, env: [String: Double]) -> Double? {
        guard pos < tokens.count else { return nil }
        switch tokens[pos] {
        case .number(let n):
            pos += 1
            return n
        case .lparen:
            pos += 1
            guard let inner = parseAddSub(tokens: tokens, pos: &pos, env: env),
                  pos < tokens.count, tokens[pos] == .rparen else { return nil }
            pos += 1
            return inner
        case .ident(let name):
            pos += 1
            if pos < tokens.count, tokens[pos] == .lparen {
                pos += 1
                guard let arg = parseAddSub(tokens: tokens, pos: &pos, env: env),
                      pos < tokens.count, tokens[pos] == .rparen else { return nil }
                pos += 1
                switch name.lowercased() {
                case "sqrt": return arg >= 0 ? sqrt(arg) : nil
                case "abs": return abs(arg)
                case "round": return arg.rounded()
                case "floor": return floor(arg)
                case "ceil": return ceil(arg)
                case "sin": return sin(arg)
                case "cos": return cos(arg)
                case "ln": return arg > 0 ? log(arg) : nil
                case "log": return arg > 0 ? log10(arg) : nil
                default: return nil
                }
            }
            if name.lowercased() == "pi" { return Double.pi }
            if let v = env[name] ?? env[name.lowercased()] { return v }
            return nil
        default:
            return nil
        }
    }

    public static func formatNumber(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.maximumFractionDigits = abs(value.rounded() - value) < 1e-6 ? 0 : 2
        nf.minimumFractionDigits = 0
        return nf.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}
