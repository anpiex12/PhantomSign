// SPDX-License-Identifier: GPL-2.0-or-later
//
// Decoder for Android's binary XML format (AndroidManifest.xml inside an APK).
// Produces a small element tree. Attribute names that obfuscators blank out
// are recovered from the resource-ID map where the ID is a known framework attribute.

import Foundation

public enum AXMLValue: Equatable, Sendable {
    case string(String)
    case integer(Int32)
    case boolean(Bool)
    case reference(UInt32)
    case attributeReference(UInt32)
    case other(type: UInt8, data: UInt32)

    public var stringValue: String? {
        switch self {
        case .string(let value): return value
        case .integer(let value): return String(value)
        case .boolean(let value): return value ? "true" : "false"
        case .reference(let id): return String(format: "@0x%08x", id)
        case .attributeReference(let id): return String(format: "?0x%08x", id)
        case .other: return nil
        }
    }

    public var intValue: Int? {
        switch self {
        case .integer(let value): return Int(value)
        case .string(let value): return Int(value.trimmingCharacters(in: .whitespaces))
        case .boolean(let value): return value ? 1 : 0
        default: return nil
        }
    }

    public var boolValue: Bool? {
        switch self {
        case .boolean(let value): return value
        case .integer(let value): return value != 0
        case .string(let value):
            switch value.lowercased() {
            case "true": return true
            case "false": return false
            default: return nil
            }
        default: return nil
        }
    }
}

public struct AXMLAttribute: Equatable, Sendable {
    public let namespace: String?
    public let name: String
    public let resourceID: UInt32?
    public let value: AXMLValue
}

public final class AXMLElement {
    public let name: String
    public let attributes: [AXMLAttribute]
    public fileprivate(set) var children: [AXMLElement] = []

    init(name: String, attributes: [AXMLAttribute]) {
        self.name = name
        self.attributes = attributes
    }

    /// Looks up an attribute by name, preferring the Android namespace.
    public func attribute(_ name: String) -> AXMLValue? {
        let matches = attributes.filter { $0.name == name }
        return (matches.first { $0.namespace == AXMLDecoder.androidNamespace } ?? matches.first)?.value
    }

    /// Looks up an attribute by framework resource ID (robust against renamed attributes).
    public func attribute(id: UInt32) -> AXMLValue? {
        attributes.first { $0.resourceID == id }?.value
    }

    public func children(named name: String) -> [AXMLElement] {
        children.filter { $0.name == name }
    }
}

public enum AXMLDecoder {
    public static let androidNamespace = "http://schemas.android.com/apk/res/android"

    static let xmlChunkType: UInt16 = 0x0003
    static let resourceMapType: UInt16 = 0x0180
    static let startElementType: UInt16 = 0x0102
    static let endElementType: UInt16 = 0x0103

    static let maxElements = 100_000
    static let maxDepth = 256
    static let maxAttributes = 2_000

    /// Known framework attribute IDs (android.R.attr) for name recovery.
    static let knownAttributeNames: [UInt32: String] = [
        0x0101_0001: "label",
        0x0101_0002: "icon",
        0x0101_0003: "name",
        0x0101_0006: "permission",
        0x0101_000F: "debuggable",
        0x0101_0010: "exported",
        0x0101_020C: "minSdkVersion",
        0x0101_021B: "versionCode",
        0x0101_021C: "versionName",
        0x0101_0270: "targetSdkVersion",
        0x0101_0271: "maxSdkVersion",
        0x0101_0272: "testOnly",
        0x0101_0280: "allowBackup",
        0x0101_028E: "required",
        0x0101_04EC: "usesCleartextTraffic",
        0x0101_0024: "value",
        0x0101_0572: "compileSdkVersion",
    ]

    /// Decodes binary XML and returns the root element.
    public static func decode(_ data: Data) throws -> AXMLElement {
        let reader = ByteReader(data)
        guard reader.count >= 8 else {
            throw APKParseError.truncated("binary XML header")
        }
        guard try reader.u16(0) == xmlChunkType else {
            throw APKParseError.invalidFormat("not Android binary XML")
        }
        let headerSize = Int(try reader.u16(2))
        let declaredSize = Int(try reader.u32(4))
        let end = min(declaredSize, reader.count)

        var pool: StringPool?
        var resourceMap: [UInt32] = []
        var stack: [AXMLElement] = []
        var root: AXMLElement?
        var elementCount = 0

        var position = max(headerSize, 8)
        while position + 8 <= end {
            let type = try reader.u16(position)
            let chunkHeaderSize = Int(try reader.u16(position + 2))
            let chunkSize = Int(try reader.u32(position + 4))
            guard chunkSize >= 8, chunkSize <= end - position else {
                throw APKParseError.invalidFormat("chunk of size \(chunkSize) at \(position)")
            }

            switch type {
            case StringPool.chunkType:
                pool = try StringPool(reader: reader, offset: position)

            case resourceMapType:
                let count = (chunkSize - chunkHeaderSize) / 4
                resourceMap = try (0..<max(count, 0)).map { try reader.u32(position + chunkHeaderSize + $0 * 4) }

            case startElementType:
                guard let strings = pool else {
                    throw APKParseError.invalidFormat("element before string pool")
                }
                elementCount += 1
                guard elementCount <= maxElements else {
                    throw APKParseError.limitExceeded("more than \(maxElements) XML elements")
                }
                guard stack.count < maxDepth else {
                    throw APKParseError.limitExceeded("XML nested deeper than \(maxDepth)")
                }
                let element = try parseStartElement(
                    reader: reader,
                    position: position,
                    headerSize: chunkHeaderSize,
                    chunkSize: chunkSize,
                    strings: strings,
                    resourceMap: resourceMap
                )
                if let parent = stack.last {
                    parent.children.append(element)
                } else if root == nil {
                    root = element
                }
                stack.append(element)

            case endElementType:
                if !stack.isEmpty {
                    stack.removeLast()
                }

            default:
                break // namespaces, CDATA and unknown chunks are not needed
            }
            position += chunkSize
        }

        guard let result = root else {
            throw APKParseError.invalidFormat("binary XML without elements")
        }
        return result
    }

    private static func parseStartElement(
        reader: ByteReader,
        position: Int,
        headerSize: Int,
        chunkSize: Int,
        strings: StringPool,
        resourceMap: [UInt32]
    ) throws -> AXMLElement {
        let body = position + headerSize
        let nameIndex = try reader.u32(body + 4)
        let attributeStart = Int(try reader.u16(body + 8))
        let attributeSize = Int(try reader.u16(body + 10))
        let attributeCount = Int(try reader.u16(body + 12))
        guard attributeCount <= maxAttributes else {
            throw APKParseError.limitExceeded("element with \(attributeCount) attributes")
        }
        guard attributeCount == 0 || attributeSize >= 20 else {
            throw APKParseError.invalidFormat("attribute size \(attributeSize)")
        }
        try reader.check(body + attributeStart, attributeCount * attributeSize, "attributes")
        guard body + attributeStart + attributeCount * attributeSize <= position + chunkSize else {
            throw APKParseError.invalidFormat("attributes outside their element")
        }

        var attributes: [AXMLAttribute] = []
        attributes.reserveCapacity(attributeCount)
        for index in 0..<attributeCount {
            let base = body + attributeStart + index * attributeSize
            let namespaceIndex = try reader.u32(base)
            let attributeNameIndex = try reader.u32(base + 4)
            let rawValueIndex = try reader.u32(base + 8)
            let dataType = try reader.u8(base + 15)
            let data = try reader.u32(base + 16)

            let resourceID: UInt32? = Int(attributeNameIndex) < resourceMap.count ? resourceMap[Int(attributeNameIndex)] : nil
            var name = strings[attributeNameIndex] ?? ""
            if name.isEmpty || name.contains(where: { $0.isWhitespace }), let id = resourceID, let known = knownAttributeNames[id] {
                name = known
            }
            let namespace = namespaceIndex == 0xFFFF_FFFF ? nil : strings[namespaceIndex]
            let value = makeValue(dataType: dataType, data: data, rawValue: strings[rawValueIndex], strings: strings)
            attributes.append(AXMLAttribute(namespace: namespace, name: name, resourceID: resourceID, value: value))
        }
        return AXMLElement(name: strings[nameIndex] ?? "", attributes: attributes)
    }

    private static func makeValue(dataType: UInt8, data: UInt32, rawValue: String?, strings: StringPool) -> AXMLValue {
        switch dataType {
        case 0x01: return .reference(data)
        case 0x02: return .attributeReference(data)
        case 0x03: return .string(strings[data] ?? rawValue ?? "")
        case 0x10, 0x11: return .integer(Int32(bitPattern: data))
        case 0x12: return .boolean(data != 0)
        default:
            if let rawValue { return .string(rawValue) }
            return .other(type: dataType, data: data)
        }
    }
}
