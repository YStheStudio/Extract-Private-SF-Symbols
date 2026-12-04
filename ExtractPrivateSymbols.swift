#!/usr/bin/env swift
import AppKit
import Foundation

let bundlePath = "/System/Library/PrivateFrameworks/SFSymbols.framework/Versions/A/Resources/CoreGlyphsPrivate.bundle"

enum ExportFormat {
    case svg
    case png
    case both

    var includesSVG: Bool { self == .svg || self == .both }
    var includesPNG: Bool { self == .png || self == .both }

    var label: String {
        switch self {
        case .svg: return "SVG"
        case .png: return "PNG"
        case .both: return "SVG + PNG"
        }
    }
}

enum SymbolWeight: CaseIterable {
    case ultraLight, thin, light, regular, medium, semibold, bold, heavy, black

    var label: String {
        switch self {
        case .ultraLight: return "ultraLight"
        case .thin: return "thin"
        case .light: return "light"
        case .regular: return "regular"
        case .medium: return "medium"
        case .semibold: return "semibold"
        case .bold: return "bold"
        case .heavy: return "heavy"
        case .black: return "black"
        }
    }

    var nsWeight: NSFont.Weight {
        switch self {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        }
    }

    static func parse(_ raw: String) -> SymbolWeight? {
        let normalized = raw.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "")
        if let index = Int(normalized), index >= 1, index <= allCases.count {
            return allCases[index - 1]
        }
        return allCases.first { $0.label.lowercased() == normalized }
    }
}

func prompt(_ message: String) -> String? {
    print(message, terminator: "")
    fflush(stdout)
    return readLine()?.trimmingCharacters(in: .whitespacesAndNewlines)
}

func promptExportFormat() -> ExportFormat {
    while true {
        guard let input = prompt("Export format [1: SVG, 2: PNG, 3: Both] (default: 1): ")?.lowercased() else {
            return .svg
        }
        switch input {
        case "3", "both":
            return .both
        case "", "1", "svg":
            return .svg
        case "2", "png":
            return .png
        default:
            print("Invalid choice. Enter 1 (SVG), 2 (PNG), or 3 (Both).")
        }
    }
}

func promptPointSize(defaultSize: CGFloat = 1024) -> CGFloat {
    while true {
        guard let input = prompt("Point size (default: \(Int(defaultSize))): "), !input.isEmpty else {
            return defaultSize
        }
        if let value = Double(input), value.isFinite, value > 0 {
            return CGFloat(value)
        }
        print("Invalid size. Enter a positive number.")
    }
}

func promptSymbolWeight(defaultWeight: SymbolWeight = .regular) -> SymbolWeight {
    let options = SymbolWeight.allCases.enumerated().map { "\($0.offset + 1): \($0.element.label)" }.joined(separator: ", ")
    while true {
        guard let input = prompt("Symbol weight [\(options)] (default: 4: \(defaultWeight.label)): "), !input.isEmpty else {
            return defaultWeight
        }
        if let weight = SymbolWeight.parse(input) {
            return weight
        }
        print("Invalid weight. Enter 1-9 or a weight name (e.g. regular, bold).")
    }
}

func promptOutputDirectory(defaultURL: URL) -> URL {
    guard let input = prompt("Output directory (default: \(defaultURL.path)): "), !input.isEmpty else {
        return defaultURL
    }
    let expanded = NSString(string: input).expandingTildeInPath
    let baseURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    return URL(fileURLWithPath: expanded, isDirectory: true, relativeTo: baseURL).standardizedFileURL
}

func parseSelectionIndices(_ input: String, count: Int) -> [Int]? {
    let parts = input.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    guard !parts.isEmpty else { return nil }
    var seen = Set<Int>()
    var indices: [Int] = []
    for part in parts {
        guard let idx = Int(part), idx >= 1, idx <= count else {
            return nil
        }
        if seen.insert(idx - 1).inserted {
            indices.append(idx - 1)
        }
    }
    return indices
}

func promptMatchPick(from matches: [String]) -> [String]? {
    if matches.count == 1 {
        let single = matches[0]
        print("Found 1 match: \(single)")
        while true {
            guard let reply = prompt("Export '\(single)'? [Y/n/r(esearch)] (default: Y): ")?.lowercased() else {
                return matches
            }
            switch reply {
            case "", "y", "yes":
                return matches
            case "n", "no", "r", "retry":
                return nil
            default:
                print("Enter Y to export or r to search again.")
            }
        }
    }

    print("Found \(matches.count) matching symbols:")
    for (idx, name) in matches.enumerated() {
        print("  [\(idx + 1)] \(name)")
    }

    while true {
        guard let reply = prompt("Enter number(s) (e.g. 1 or 1,3), exact name, 'all' (default), or 'r' to search again: "),
              !reply.isEmpty else {
            return matches
        }
        let lower = reply.lowercased()
        if lower == "all" || lower == "a" {
            return matches
        }
        if lower == "r" || lower == "retry" {
            return nil
        }
        if let exact = matches.first(where: { $0.caseInsensitiveCompare(reply) == .orderedSame }) {
            return [exact]
        }
        if let indices = parseSelectionIndices(reply, count: matches.count) {
            return indices.map { matches[$0] }
        }
        print("Invalid selection. Try numbers like '1' or '1,3', 'all', or 'r'.")
    }
}

func promptSymbolSelection(availableNames: [String], outputBaseURL: URL) -> [String] {
    while true {
        print("""
        Symbols to export (\(availableNames.count) available):
          [Enter]  Export all available symbols
          list     Print all available symbol names
          save     Save all available symbol names to available_symbols.txt
          <query>  Search symbols by name and pick matches to export
        """)
        guard let input = prompt("Selection: "), !input.isEmpty else {
            return availableNames
        }
        let lower = input.lowercased()
        if lower == "list" || lower == "?" {
            for name in availableNames {
                print(name)
            }
            continue
        }
        if lower == "save" {
            try? FileManager.default.createDirectory(at: outputBaseURL, withIntermediateDirectories: true)
            let listURL = outputBaseURL.appendingPathComponent("available_symbols.txt")
            let content = availableNames.joined(separator: "\n") + "\n"
            do {
                try content.write(to: listURL, atomically: true, encoding: .utf8)
                print("Saved \(availableNames.count) available symbol names to \(listURL.path)")
            } catch {
                fputs("Error saving symbol list: \(error.localizedDescription)\n", stderr)
            }
            continue
        }

        let matches = availableNames.filter { $0.localizedCaseInsensitiveContains(input) }
        if matches.isEmpty {
            print("No symbols matched '\(input)'. Try again.")
            continue
        }
        if let picked = promptMatchPick(from: matches) {
            return picked
        }
    }
}

guard let bundle = Bundle(path: bundlePath) else {
    fputs("Error: Could not load bundle at \(bundlePath)\n", stderr)
    exit(1)
}

let plistURL = URL(fileURLWithPath: bundlePath).appendingPathComponent("Contents/Resources/name_availability.plist")
guard let plistData = try? Data(contentsOf: plistURL),
      let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
      let symbolsDict = plist["symbols"] as? [String: Any] else {
    fputs("Error: Could not read symbol list from \(plistURL.path)\n", stderr)
    exit(1)
}

let allSymbolNames = symbolsDict.keys.sorted()

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let defaultOutputURL = scriptURL.deletingLastPathComponent().appendingPathComponent("extracted_symbols", isDirectory: true)

let exportFormat = promptExportFormat()
let pointSize = promptPointSize()
let symbolWeight = promptSymbolWeight()
let outputBaseURL = promptOutputDirectory(defaultURL: defaultOutputURL)
let symbolNames = promptSymbolSelection(availableNames: allSymbolNames, outputBaseURL: outputBaseURL)

let svgDirURL = outputBaseURL.appendingPathComponent("svg", isDirectory: true)
let pngDirURL = outputBaseURL.appendingPathComponent("png", isDirectory: true)

print("Exporting \(symbolNames.count) symbol(s) as \(exportFormat.label) at \(pointSize)pt (\(symbolWeight.label)) to \(outputBaseURL.path)...")

let fm = FileManager.default
if exportFormat.includesSVG {
    try fm.createDirectory(at: svgDirURL, withIntermediateDirectories: true)
}
if exportFormat.includesPNG {
    try fm.createDirectory(at: pngDirURL, withIntermediateDirectories: true)
}

let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: symbolWeight.nsWeight)

func formatNumber(_ value: CGFloat) -> String {
    let rounded = (Double(value) * 1000.0).rounded() / 1000.0
    if rounded == -0.0 { return "0" }
    if rounded.truncatingRemainder(dividingBy: 1) == 0 {
        return String(Int(rounded))
    }
    var str = String(format: "%.3f", rounded)
    while str.last == "0" { str.removeLast() }
    if str.last == "." { str.removeLast() }
    return str
}

func cgPath(from bezierPath: NSBezierPath) -> CGPath {
    let path = CGMutablePath()
    var points = [NSPoint](repeating: .zero, count: 3)
    for i in 0..<bezierPath.elementCount {
        switch bezierPath.element(at: i, associatedPoints: &points) {
        case .moveTo:
            path.move(to: points[0])
        case .lineTo:
            path.addLine(to: points[0])
        case .curveTo, .cubicCurveTo:
            path.addCurve(to: points[2], control1: points[0], control2: points[1])
        case .quadraticCurveTo:
            path.addQuadCurve(to: points[1], control: points[0])
        case .closePath:
            path.closeSubpath()
        @unknown default:
            break
        }
    }
    return path
}

/// Composes monochrome vector layers in painter's order, applying eraser-layer
/// knockouts before adding positive opacity ink so masks stay transparent in SVG.
func composeMonochromePath(from layers: [AnyObject]) -> CGPath {
    var accumulated = CGMutablePath() as CGPath
    for layer in layers {
        let isEraser = (layer.value(forKey: "isEraserLayer") as? Bool) ?? false
        let opacity = (layer.value(forKey: "opacity") as? Double) ?? 1.0

        let layerPath: CGPath?
        if let sublayers = layer.perform(NSSelectorFromString("sublayers"))?.takeUnretainedValue() as? [AnyObject],
           !sublayers.isEmpty {
            layerPath = composeMonochromePath(from: sublayers)
        } else if let rawShape = layer.perform(NSSelectorFromString("shape"))?.takeUnretainedValue() {
            layerPath = unsafeBitCast(Unmanaged.passUnretained(rawShape).toOpaque(), to: CGPath.self)
        } else {
            layerPath = nil
        }

        guard let path = layerPath, !path.isEmpty else { continue }
        if isEraser && !accumulated.isEmpty {
            accumulated = accumulated.subtracting(path, using: .winding)
        }
        if opacity > 0 {
            accumulated = accumulated.isEmpty ? path : accumulated.union(path, using: .winding)
        }
    }
    return accumulated
}

func resolvedSymbolCGPath(for rep: NSImageRep) -> (path: CGPath, fillRule: String)? {
    if let vectorGlyph = rep.perform(NSSelectorFromString("vectorGlyph"))?.takeUnretainedValue(),
       let layers = vectorGlyph.perform(NSSelectorFromString("monochromeLayers"))?.takeUnretainedValue() as? [AnyObject],
       !layers.isEmpty {
        let composed = composeMonochromePath(from: layers)
        if !composed.isEmpty {
            return (composed, "nonzero")
        }
    }

    if let bezier = rep.perform(NSSelectorFromString("outlinePath"))?.takeUnretainedValue() as? NSBezierPath {
        let fillRule = bezier.windingRule == .evenOdd ? "evenodd" : "nonzero"
        return (cgPath(from: bezier), fillRule)
    }
    return nil
}

func svgString(from cgPath: CGPath, fillRule: String = "nonzero") -> String? {
    let bounds = cgPath.boundingBoxOfPath
    guard bounds.width > 0, bounds.height > 0 else { return nil }

    let minX = bounds.minX
    let minY = bounds.minY
    var commands: [String] = []

    cgPath.applyWithBlock { elementPtr in
        let element = elementPtr.pointee
        switch element.type {
        case .moveToPoint:
            let p = element.points[0]
            commands.append("M\(formatNumber(p.x - minX)) \(formatNumber(p.y - minY))")
        case .addLineToPoint:
            let p = element.points[0]
            commands.append("L\(formatNumber(p.x - minX)) \(formatNumber(p.y - minY))")
        case .addQuadCurveToPoint:
            let c = element.points[0], p = element.points[1]
            commands.append("Q\(formatNumber(c.x - minX)) \(formatNumber(c.y - minY)) \(formatNumber(p.x - minX)) \(formatNumber(p.y - minY))")
        case .addCurveToPoint:
            let c1 = element.points[0], c2 = element.points[1], p = element.points[2]
            commands.append("C\(formatNumber(c1.x - minX)) \(formatNumber(c1.y - minY)) \(formatNumber(c2.x - minX)) \(formatNumber(c2.y - minY)) \(formatNumber(p.x - minX)) \(formatNumber(p.y - minY))")
        case .closeSubpath:
            commands.append("Z")
        @unknown default:
            break
        }
    }

    guard !commands.isEmpty else { return nil }
    let width = formatNumber(bounds.width)
    let height = formatNumber(bounds.height)
    let d = commands.joined(separator: " ")

    return """
    <?xml version="1.0" encoding="UTF-8"?>
    <svg xmlns="http://www.w3.org/2000/svg" width="\(width)" height="\(height)" viewBox="0 0 \(width) \(height)">
      <path fill="#000000" fill-rule="\(fillRule)" d="\(d)"/>
    </svg>

    """
}

func pngData(from image: NSImage) -> Data? {
    var rect = NSRect(origin: .zero, size: image.size)
    guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
        return nil
    }
    let bitmap = NSBitmapImageRep(cgImage: cgImage)
    return bitmap.representation(using: .png, properties: [:])
}

var svgCount = 0
var pngCount = 0
var failedNames: [String] = []

for name in symbolNames {
    guard let baseImage = bundle.image(forResource: name) else {
        failedNames.append(name)
        continue
    }
    let configured = baseImage.withSymbolConfiguration(config) ?? baseImage
    var symbolFailed = false

    if exportFormat.includesSVG {
        if let rep = configured.representations.first,
           let resolved = resolvedSymbolCGPath(for: rep),
           let svg = svgString(from: resolved.path, fillRule: resolved.fillRule),
           let data = svg.data(using: .utf8) {
            let outURL = svgDirURL.appendingPathComponent("\(name).svg")
            try data.write(to: outURL)
            svgCount += 1
        } else {
            symbolFailed = true
        }
    }

    if exportFormat.includesPNG {
        if let png = pngData(from: configured) {
            let outURL = pngDirURL.appendingPathComponent("\(name).png")
            try png.write(to: outURL)
            pngCount += 1
        } else {
            symbolFailed = true
        }
    }

    if symbolFailed {
        failedNames.append(name)
    }
}

if exportFormat.includesSVG {
    print("Extracted SVG: \(svgCount)")
}
if exportFormat.includesPNG {
    print("Extracted PNG: \(pngCount)")
}
print("Failed: \(failedNames.count)")
if !failedNames.isEmpty {
    print("Failed symbols: \(failedNames.joined(separator: ", "))")
}
