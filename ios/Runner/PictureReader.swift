import CoreText
import Foundation
import Vision

/// The letters of a picture and their places on a page that is turned so that
/// its lines are level.
struct FoundText {
  var texts: [String] = []
  /// For each letter: left, top, right, bottom, word, line, paragraph, and 1
  /// when it stands sideways.
  var places: [Int32] = []
  var confidence = 0
  /// Degrees, clockwise.
  var angle = 0.0
}

/// Reads the text of one picture with the Vision of iOS, on the device itself.
final class PictureReader {
  private let request = VNRecognizeTextRequest()

  /// Can be called from another thread.
  func stop() { request.cancel() }

  /// One byte of `pixels` for each pixel.
  func read(_ pixels: Data, width: Int, height: Int) throws -> FoundText {
    guard let source = CGDataProvider(data: pixels as CFData),
      let picture = CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: source, decode: nil,
        shouldInterpolate: false, intent: .defaultIntent)
    else { throw CocoaError(.fileReadCorruptFile) }
    request.recognitionLevel = .accurate
    // It corrects Uzbek words into those of other languages.
    request.usesLanguageCorrection = false
    let known = try request.supportedRecognitionLanguages()
    request.recognitionLanguages = ["ru-RU", "en-US", "tr-TR"].filter(known.contains)
    try VNImageRequestHandler(cgImage: picture).perform([request])
    let lines = (request.results ?? []).compactMap {
      FoundLine($0, in: CGSize(width: width, height: height))
    }
    return Page(lines, size: CGSize(width: width, height: height)).found
  }
}

/// A line in the pixels of the picture, from its top down.
private struct FoundLine {
  let text: VNRecognizedText
  let size: CGSize
  let corners: [CGPoint]
  /// Of its reading direction, clockwise from level.
  let angle: Double

  init?(_ line: VNRecognizedTextObservation, in size: CGSize) {
    guard let text = line.topCandidates(1).first, !text.string.isEmpty else { return nil }
    self.text = text
    self.size = size
    corners = cornersOf(line, in: size)
    angle = atan2(corners[1].y - corners[0].y, corners[1].x - corners[0].x) * 180 / .pi
  }

  /// The words with their places.
  var words: [(text: Substring, corners: [CGPoint])] {
    text.string.split(whereSeparator: \.isWhitespace).map { word in
      let box = try? text.boundingBox(for: word.startIndex..<word.endIndex)
      return (word, box.map { cornersOf($0, in: size) } ?? corners)
    }
  }
}

private func cornersOf(_ box: VNRectangleObservation, in size: CGSize) -> [CGPoint] {
  [box.topLeft, box.topRight, box.bottomRight, box.bottomLeft].map {
    CGPoint(x: $0.x * size.width, y: (1 - $0.y) * size.height)
  }
}

private struct Page {
  private(set) var found = FoundText()
  private let middle: CGPoint
  private var word: Int32 = 0
  private var line: Int32 = -1
  private var paragraph: Int32 = -1
  private var last: CGRect?

  init(_ lines: [FoundLine], size: CGSize) {
    middle = CGPoint(x: size.width / 2, y: size.height / 2)
    found.angle = -mainAngle(of: lines)
    for line in lines { add(line) }
    let letters = lines.map(\.text.string.count).reduce(0, +)
    let sure = lines.map { Double($0.text.confidence) * Double($0.text.string.count) }
    // Vision says 0.5 for good lines in Uzbek and 0.3 for doubtful ones, and nothing
    // at all where there is no text. Dart warns below 75.
    if letters > 0 {
      found.confidence = min(100, Int(45 + sure.reduce(0, +) / Double(letters) * 70))
    }
  }

  private mutating func add(_ next: FoundLine) {
    let box = onPage(next.corners)
    let isSideways = quarter(next.angle + found.angle) % 2 == 1
    startLine(box, isSideways: isSideways)
    for (text, corners) in next.words {
      add(text, in: onPage(corners), of: box, isSideways: isSideways)
      word += 1
    }
    last = isSideways ? nil : box
  }

  /// Parts of one line, as in a table, come one by one.
  private mutating func startLine(_ box: CGRect, isSideways: Bool) {
    guard let last, !isSideways else {
      line += 1
      paragraph += 1
      return
    }
    let height = min(last.height, box.height)
    let shared = min(last.maxY, box.maxY) - max(last.minY, box.minY)
    if shared > height / 2, box.minX >= last.maxX - height { return }
    line += 1
    let gap = box.minY - last.maxY
    if gap > max(last.height, box.height) * 0.8 || gap < -height { paragraph += 1 }
  }

  /// All letters of a line are equally high; in sideways text, equally wide.
  private mutating func add(
    _ text: Substring, in box: CGRect, of line: CGRect, isSideways: Bool
  ) {
    let edges = shares(of: text)
    for (i, letter) in text.enumerated() {
      let (from, to) = (edges[i], edges[i + 1])
      found.texts.append(String(letter))
      let place =
        isSideways
        ? [
          line.minX, box.minY + box.height * from, line.maxX, box.minY + box.height * to,
        ]
        : [box.minX + box.width * from, line.minY, box.minX + box.width * to, line.maxY]
      found.places += place.map { Int32($0.rounded()) }
      found.places += [word, self.line, paragraph, isSideways ? 1 : 0]
    }
  }

  private func onPage(_ corners: [CGPoint]) -> CGRect {
    let (sin, cos) = (sin(found.angle * .pi / 180), cos(found.angle * .pi / 180))
    return corners.map { corner -> CGRect in
      let (x, y) = (corner.x - middle.x, corner.y - middle.y)
      return CGRect(
        x: middle.x + x * cos - y * sin, y: middle.y + x * sin + y * cos, width: 0, height: 0)
    }.reduce(CGRect.null) { $0.union($1) }
  }
}

/// How many quarters of a circle: 0 to 3.
private func quarter(_ angle: Double) -> Int { (Int((angle / 90).rounded()) % 4 + 4) % 4 }

/// Of most of the text; the rest may stand sideways.
private func mainAngle(of lines: [FoundLine]) -> Double {
  let groups = Dictionary(grouping: lines) { quarter($0.angle) }
  let most = groups.max { one, other in
    one.value.map(\.text.string.count).reduce(0, +)
      < other.value.map(\.text.string.count).reduce(0, +)
  }
  guard let most else { return 0 }
  let level = Double(most.key) * 90
  let rest = most.value.map { remainder($0.angle - level, 360) }.sorted()
  return level + rest[rest.count / 2]
}

/// Where the letters begin and end, from 0 to 1. Vision gives a place only for
/// whole words, so the widths are those of the letters of the system.
private func shares(of word: Substring) -> [Double] {
  let font = CTFontCreateUIFontForLanguage(.system, 20, nil)
  let widths = word.map { letter -> Double in
    let text = NSAttributedString(
      string: String(letter),
      attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font as Any])
    return max(1, CTLineGetTypographicBounds(CTLineCreateWithAttributedString(text), nil, nil, nil))
  }
  let all = widths.reduce(0, +)
  var sum = 0.0
  return [0] + widths.map { width in
    sum += width
    return sum / all
  }
}
