import Foundation

/// AnyCodable JSON value for declarative UI payloads and RFC 6902 JSON Patch.
public enum JSONValue: Codable, Sendable, Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? container.decode(Int.self) {
            self = .int(i)
        } else if let d = try? container.decode(Double.self) {
            self = .double(d)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let arr = try? container.decode([JSONValue].self) {
            self = .array(arr)
        } else if let obj = try? container.decode([String: JSONValue].self) {
            self = .object(obj)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSONValue")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let b): try container.encode(b)
        case .int(let i): try container.encode(i)
        case .double(let d): try container.encode(d)
        case .string(let s): try container.encode(s)
        case .array(let arr): try container.encode(arr)
        case .object(let obj): try container.encode(obj)
        }
    }

    public var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    public var boolValue: Bool? {
        if case .bool(let b) = self { return b }
        return nil
    }

    public var intValue: Int? {
        if case .int(let i) = self { return i }
        if case .double(let d) = self { return Int(d) }
        return nil
    }

    public var doubleValue: Double? {
        if case .double(let d) = self { return d }
        if case .int(let i) = self { return Double(i) }
        return nil
    }
}

/// Unified declarative UI node supporting both PRD 9 primitives and runtime JSON nodes.
public enum UINodeType: String, Codable, Sendable, CaseIterable {
    // Runtime JSON primitives
    case stack
    case text
    case badge
    case button
    case toggle
    case input
    case list
    case swatch
    case metricGrid = "metric_grid"
    case metricCard = "metric_card"
    case actionGrid = "action_grid"
    case progressBar = "progress_bar"
    case divider
    // Commercial native visual primitives (Charon / iStat / Sip / Raycast grade)
    case gaugeRing = "gauge_ring"
    case sparkline
    case splitBar = "split_bar"
    case segmented
    case kvGrid = "kv_grid"
    case colorStrip = "color_strip"
    case gradientBox = "gradient_box"
    case shadowBox = "shadow_box"
    case symbolGrid = "symbol_grid"
    // PRD 9 standard primitives + containers
    case menuBarPill = "menu_bar_pill"
    case toggleSwitch = "toggle_switch"
    case smoothSlider = "smooth_slider"
    case commandList = "command_list"
    case thumbnailGrid = "thumbnail_grid"
    case markdownDetail = "markdown_detail"
    case preferenceForm = "preference_form"
    case notchCard = "notch_card"
    case dropShelfZone = "drop_shelf_zone"
    case section
    case scroll
}

public struct UISegment: Codable, Sendable, Equatable, Identifiable {
    public var id: String { label + "_" + (value ?? "") }
    public var label: String
    public var value: String?
    public var numericValue: Double
    public var tone: String?
    public var colorHex: String?

    enum CodingKeys: String, CodingKey {
        case label, value
        case numericValue = "numeric_value"
        case tone
        case colorHex = "color_hex"
    }

    enum CamelKeys: String, CodingKey {
        case numericValue, colorHex
    }

    public init(label: String, value: String? = nil, numericValue: Double, tone: String? = nil, colorHex: String? = nil) {
        self.label = label
        self.value = value
        self.numericValue = numericValue
        self.tone = tone
        self.colorHex = colorHex
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let alt = try decoder.container(keyedBy: CamelKeys.self)
        label = try c.decode(String.self, forKey: .label)
        value = try c.decodeIfPresent(String.self, forKey: .value)
        numericValue = try c.decodeIfPresent(Double.self, forKey: .numericValue)
            ?? alt.decodeIfPresent(Double.self, forKey: .numericValue)
            ?? 0
        tone = try c.decodeIfPresent(String.self, forKey: .tone)
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex)
            ?? alt.decodeIfPresent(String.self, forKey: .colorHex)
    }
}

public struct UIOption: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var label: String
    public var icon: String?

    public init(id: String, label: String, icon: String? = nil) {
        self.id = id
        self.label = label
        self.icon = icon
    }
}

public struct UINode: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let type: UINodeType
    // Layout & text
    public var axis: String?
    public var spacing: Double?
    public var alignment: String?
    public var content: String?
    public var style: String?
    public var color: String?
    public var lineLimit: Int?
    // Badge / Button / Toggle / Input / Slider / Swatch
    public var label: String?
    public var tone: String?
    public var colorHex: String?
    public var hex: String?
    public var actionId: String?
    public var payload: [String: JSONValue]?
    public var variant: String?
    public var icon: String?
    public var checked: Bool?
    public var placeholder: String?
    public var value: String?
    public var numericValue: Double?
    public var minValue: Double?
    public var maxValue: Double?
    public var orientation: String?
    public var emptyText: String?
    // Rich visual data payloads
    public var values: [Double]?
    public var colors: [String]?
    public var segments: [UISegment]?
    public var options: [UIOption]?
    // Children / Items
    public var children: [UINode]?
    public var items: [UINode]?

    enum CodingKeys: String, CodingKey {
        case id, type, axis, spacing, alignment, content, style, color
        case lineLimit = "line_limit"
        case label, tone
        case colorHex = "color_hex"
        case hex
        case actionId = "action_id"
        case payload, variant, icon, checked, placeholder, value
        case numericValue = "numeric_value"
        case minValue = "min_value"
        case maxValue = "max_value"
        case orientation
        case emptyText = "empty_text"
        case values, colors, segments, options
        case children, items
    }

    enum CamelCodingKeys: String, CodingKey {
        case lineLimit, colorHex, actionId, numericValue, minValue, maxValue, emptyText
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let alt = try decoder.container(keyedBy: CamelCodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(UINodeType.self, forKey: .type)
        axis = try c.decodeIfPresent(String.self, forKey: .axis)
        spacing = try c.decodeIfPresent(Double.self, forKey: .spacing)
        alignment = try c.decodeIfPresent(String.self, forKey: .alignment)
        content = try c.decodeIfPresent(String.self, forKey: .content)
        style = try c.decodeIfPresent(String.self, forKey: .style)
        color = try c.decodeIfPresent(String.self, forKey: .color)
        lineLimit = try c.decodeIfPresent(Int.self, forKey: .lineLimit)
            ?? alt.decodeIfPresent(Int.self, forKey: .lineLimit)
        label = try c.decodeIfPresent(String.self, forKey: .label)
        tone = try c.decodeIfPresent(String.self, forKey: .tone)
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex)
            ?? alt.decodeIfPresent(String.self, forKey: .colorHex)
        hex = try c.decodeIfPresent(String.self, forKey: .hex)
        actionId = try c.decodeIfPresent(String.self, forKey: .actionId)
            ?? alt.decodeIfPresent(String.self, forKey: .actionId)
        payload = try c.decodeIfPresent([String: JSONValue].self, forKey: .payload)
        variant = try c.decodeIfPresent(String.self, forKey: .variant)
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        checked = try c.decodeIfPresent(Bool.self, forKey: .checked)
        placeholder = try c.decodeIfPresent(String.self, forKey: .placeholder)
        value = try c.decodeIfPresent(String.self, forKey: .value)
        numericValue = try c.decodeIfPresent(Double.self, forKey: .numericValue)
            ?? alt.decodeIfPresent(Double.self, forKey: .numericValue)
        minValue = try c.decodeIfPresent(Double.self, forKey: .minValue)
            ?? alt.decodeIfPresent(Double.self, forKey: .minValue)
        maxValue = try c.decodeIfPresent(Double.self, forKey: .maxValue)
            ?? alt.decodeIfPresent(Double.self, forKey: .maxValue)
        orientation = try c.decodeIfPresent(String.self, forKey: .orientation)
        emptyText = try c.decodeIfPresent(String.self, forKey: .emptyText)
            ?? alt.decodeIfPresent(String.self, forKey: .emptyText)
        values = try c.decodeIfPresent([Double].self, forKey: .values)
        colors = try c.decodeIfPresent([String].self, forKey: .colors)
        segments = try c.decodeIfPresent([UISegment].self, forKey: .segments)
        options = try c.decodeIfPresent([UIOption].self, forKey: .options)
        children = try c.decodeIfPresent([UINode].self, forKey: .children)
        items = try c.decodeIfPresent([UINode].self, forKey: .items)
    }

    public init(
        id: String,
        type: UINodeType,
        axis: String? = nil,
        spacing: Double? = nil,
        alignment: String? = nil,
        content: String? = nil,
        style: String? = nil,
        color: String? = nil,
        lineLimit: Int? = nil,
        label: String? = nil,
        tone: String? = nil,
        colorHex: String? = nil,
        hex: String? = nil,
        actionId: String? = nil,
        payload: [String: JSONValue]? = nil,
        variant: String? = nil,
        icon: String? = nil,
        checked: Bool? = nil,
        placeholder: String? = nil,
        value: String? = nil,
        numericValue: Double? = nil,
        minValue: Double? = nil,
        maxValue: Double? = nil,
        orientation: String? = nil,
        emptyText: String? = nil,
        values: [Double]? = nil,
        colors: [String]? = nil,
        segments: [UISegment]? = nil,
        options: [UIOption]? = nil,
        children: [UINode]? = nil,
        items: [UINode]? = nil
    ) {
        self.id = id
        self.type = type
        self.axis = axis
        self.spacing = spacing
        self.alignment = alignment
        self.content = content
        self.style = style
        self.color = color
        self.lineLimit = lineLimit
        self.label = label
        self.tone = tone
        self.colorHex = colorHex
        self.hex = hex
        self.actionId = actionId
        self.payload = payload
        self.variant = variant
        self.icon = icon
        self.checked = checked
        self.placeholder = placeholder
        self.value = value
        self.numericValue = numericValue
        self.minValue = minValue
        self.maxValue = maxValue
        self.orientation = orientation
        self.emptyText = emptyText
        self.values = values
        self.colors = colors
        self.segments = segments
        self.options = options
        self.children = children
        self.items = items
    }
}

public struct UITree: Codable, Sendable, Equatable {
    public let version: Int
    public let surface: String
    public let root: UINode

    public init(version: Int = 1, surface: String, root: UINode) {
        self.version = version
        self.surface = surface
        self.root = root
    }
}

/// RFC 6902 JSON Patch operation.
public struct JSONPatchOp: Codable, Sendable, Equatable {
    public let op: String
    public let path: String
    public let value: JSONValue?
    public let from: String?

    public init(op: String, path: String, value: JSONValue? = nil, from: String? = nil) {
        self.op = op
        self.path = path
        self.value = value
        self.from = from
    }
}

public enum JSONPatchError: Error, LocalizedError, Sendable {
    case invalidPath(String)
    case missingValue(String)
    case unsupportedOp(String)
    case indexOutOfBounds(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidPath(let p): return "잘못된 JSON Pointer 경로: \(p)"
        case .missingValue(let op): return "JSON Patch '\(op)' 연산에 value가 없습니다."
        case .unsupportedOp(let op): return "지원하지 않는 JSON Patch 연산: \(op)"
        case .indexOutOfBounds(let i): return "JSON Patch 배열 인덱스 초과: \(i)"
        }
    }
}

/// RFC 6902 JSON Patch applier on JSONValue documents and UITree.
public enum JSONPatchApplier {
    public static func apply(_ ops: [JSONPatchOp], to document: JSONValue) throws -> JSONValue {
        var current = document
        for op in ops {
            let tokens = parsePointer(op.path)
            switch op.op {
            case "add":
                guard let val = op.value else { throw JSONPatchError.missingValue("add") }
                current = try setValue(in: current, tokens: tokens, value: val, insert: true)
            case "replace":
                guard let val = op.value else { throw JSONPatchError.missingValue("replace") }
                current = try setValue(in: current, tokens: tokens, value: val, insert: false)
            case "remove":
                current = try removeValue(in: current, tokens: tokens)
            case "move":
                guard let from = op.from else { throw JSONPatchError.missingValue("move") }
                let fromTokens = parsePointer(from)
                let moved = try getValue(in: current, tokens: fromTokens)
                current = try removeValue(in: current, tokens: fromTokens)
                current = try setValue(in: current, tokens: tokens, value: moved, insert: true)
            case "copy":
                guard let from = op.from else { throw JSONPatchError.missingValue("copy") }
                let copied = try getValue(in: current, tokens: parsePointer(from))
                current = try setValue(in: current, tokens: tokens, value: copied, insert: true)
            case "test":
                guard let expected = op.value else { throw JSONPatchError.missingValue("test") }
                let actual = try getValue(in: current, tokens: tokens)
                if actual != expected {
                    throw JSONPatchError.invalidPath("test failed at \(op.path)")
                }
            default:
                throw JSONPatchError.unsupportedOp(op.op)
            }
        }
        return current
    }

    public static func apply(_ ops: [JSONPatchOp], to tree: UITree) throws -> UITree {
        let data = try JSONEncoder().encode(tree)
        let doc = try JSONDecoder().decode(JSONValue.self, from: data)
        let patched = try apply(ops, to: doc)
        let patchedData = try JSONEncoder().encode(patched)
        return try JSONDecoder().decode(UITree.self, from: patchedData)
    }

    private static func parsePointer(_ path: String) -> [String] {
        guard !path.isEmpty else { return [] }
        let stripped = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return stripped.split(separator: "/", omittingEmptySubsequences: false).map {
            $0.replacingOccurrences(of: "~1", with: "/").replacingOccurrences(of: "~0", with: "~")
        }
    }

    private static func getValue(in node: JSONValue, tokens: [String]) throws -> JSONValue {
        guard let head = tokens.first else { return node }
        let tail = Array(tokens.dropFirst())
        switch node {
        case .object(let dict):
            guard let next = dict[head] else { throw JSONPatchError.invalidPath(head) }
            return try getValue(in: next, tokens: tail)
        case .array(let arr):
            guard let idx = Int(head), idx >= 0, idx < arr.count else {
                throw JSONPatchError.indexOutOfBounds(Int(head) ?? -1)
            }
            return try getValue(in: arr[idx], tokens: tail)
        default:
            throw JSONPatchError.invalidPath(head)
        }
    }

    private static func setValue(in node: JSONValue, tokens: [String], value: JSONValue, insert: Bool) throws -> JSONValue {
        guard let head = tokens.first else { return value }
        let tail = Array(tokens.dropFirst())
        switch node {
        case .object(var dict):
            if tail.isEmpty {
                dict[head] = value
                return .object(dict)
            }
            guard let existing = dict[head] else { throw JSONPatchError.invalidPath(head) }
            dict[head] = try setValue(in: existing, tokens: tail, value: value, insert: insert)
            return .object(dict)
        case .array(var arr):
            if tail.isEmpty {
                if head == "-" && insert {
                    arr.append(value)
                    return .array(arr)
                }
                guard let idx = Int(head), idx >= 0, idx <= arr.count else {
                    throw JSONPatchError.indexOutOfBounds(Int(head) ?? -1)
                }
                if insert {
                    arr.insert(value, at: idx)
                } else {
                    guard idx < arr.count else { throw JSONPatchError.indexOutOfBounds(idx) }
                    arr[idx] = value
                }
                return .array(arr)
            }
            guard let idx = Int(head), idx >= 0, idx < arr.count else {
                throw JSONPatchError.indexOutOfBounds(Int(head) ?? -1)
            }
            arr[idx] = try setValue(in: arr[idx], tokens: tail, value: value, insert: insert)
            return .array(arr)
        default:
            throw JSONPatchError.invalidPath(head)
        }
    }

    private static func removeValue(in node: JSONValue, tokens: [String]) throws -> JSONValue {
        guard let head = tokens.first else { throw JSONPatchError.invalidPath("") }
        let tail = Array(tokens.dropFirst())
        switch node {
        case .object(var dict):
            if tail.isEmpty {
                dict.removeValue(forKey: head)
                return .object(dict)
            }
            guard let existing = dict[head] else { throw JSONPatchError.invalidPath(head) }
            dict[head] = try removeValue(in: existing, tokens: tail)
            return .object(dict)
        case .array(var arr):
            guard let idx = Int(head), idx >= 0, idx < arr.count else {
                throw JSONPatchError.indexOutOfBounds(Int(head) ?? -1)
            }
            if tail.isEmpty {
                arr.remove(at: idx)
                return .array(arr)
            }
            arr[idx] = try removeValue(in: arr[idx], tokens: tail)
            return .array(arr)
        default:
            throw JSONPatchError.invalidPath(head)
        }
    }
}
