#if DEBUG
import Foundation
import UIKit

/// DEBUG 전용 데모 시드. 실제 화면 캡처(스토어 스크린샷·CI 검증)를 위해
/// 그럴듯한 스크린샷·사진 데이터를 채운다.
///
/// 릴리스 빌드에는 이 파일 전체가 들어가지 않는다(#if DEBUG).
/// 실행 인자 `-SievlyDemoSeed`가 있을 때만 동작한다.
/// 스크린샷 하위 유형은 PhotoKit으로 만들 수 없어, 보관함·검색 탭은
/// 메모리 항목으로 채운다(사진 권한 프롬프트 없이 캡처 가능).
enum DemoSeed {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("-SievlyDemoSeed")
    }

    /// `-SievlyDemoTab 2` 형태. 없으면 0(보관함).
    static var initialTab: Int {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-SievlyDemoTab"),
              index + 1 < args.count,
              let tab = Int(args[index + 1]),
              (0...4).contains(tab)
        else { return 0 }
        return tab
    }

    static var showsPaywall: Bool {
        ProcessInfo.processInfo.arguments.contains("-SievlyDemoPaywall")
    }

    static var runsDuplicateScan: Bool {
        ProcessInfo.processInfo.arguments.contains("-SievlyDemoScan")
    }

    // MARK: - 시드 적용

    @MainActor
    static func apply(
        photoLibrary: PhotoLibraryService,
        ocrService: OCRService
    ) {
        let entries = screenshotEntries()
        photoLibrary.seedDemoItems(
            entries.map { $0.item },
            keptIDs: Set(entries.prefix(3).map { $0.item.id })
        )
        ocrService.seedDemoCache(
            Dictionary(uniqueKeysWithValues: entries.map { ($0.item.id, $0.text) })
        )
    }

    @MainActor
    static func vaultEntries() -> [(data: Data, width: Int, height: Int)] {
        let specs: [(title: String, lines: [String], hue: CGFloat)] = [
            ("Passport", ["Republic of Korea", "P12345678"], 0.58),
            ("Bank book", ["Account 110-234-567890", "Balance 1,240,000"], 0.36),
            ("Contract", ["Lease agreement", "Deposit 10,000,000"], 0.08),
            ("ID card", ["Driver license", "11-22-333333-44"], 0.75),
            ("Insurance", ["Policy No. 2026-8841", "Premium 42,000 / mo"], 0.95),
            ("Family photo", ["Summer 2026", "Jeju island"], 0.13),
        ]
        return specs.map { spec in
            let image = makeScreenshotImage(
                title: spec.title, lines: spec.lines, hue: spec.hue
            )
            return (
                data: image.pngData() ?? Data(),
                width: Int(image.size.width),
                height: Int(image.size.height)
            )
        }
    }

    // MARK: - 보관함·검색용 스크린샷 항목

    private struct Entry {
        let item: ScreenshotItem
        let text: String
    }

    private static func screenshotEntries() -> [Entry] {
        let specs: [(title: String, lines: [String], hue: CGFloat, daysAgo: Int)] = [
            ("Receipt", ["Cafe Onion", "Americano 4,500", "Total 12,000", "Card approved"], 0.08, 1),
            ("Boarding pass", ["ICN -> NRT", "Seat 14A  Gate 7", "Reservation ABC123"], 0.58, 2),
            ("Verification code", ["Your verification code is 482913", "Do not share it"], 0.75, 3),
            ("Chat", ["Mom: dinner at 7?", "Me: see you there", "3 messages"], 0.36, 4),
            ("Receipt", ["Bookstore", "Subtotal 28,000", "Payment done"], 0.13, 5),
            ("Ticket", ["Movie ticket", "Seat H12", "Reservation 8841"], 0.95, 6),
            ("Delivery", ["Package delivered", "Order total 39,900"], 0.45, 7),
            ("Chat", ["Team chat", "Meeting moved to 3pm", "Message pinned"], 0.52, 8),
            ("Receipt", ["Pharmacy", "Amount due 8,400", "Receipt No. 221"], 0.02, 9),
            ("Flight", ["Flight KE703", "Boarding 09:40", "Gate 112"], 0.62, 10),
            ("Code", ["Security code 991204", "One-time passcode"], 0.85, 11),
            ("Memo", ["Ideas for weekend", "Book train tickets"], 0.25, 12),
        ]
        return specs.enumerated().map { index, spec in
            let image = makeScreenshotImage(
                title: spec.title, lines: spec.lines, hue: spec.hue
            )
            let data = image.pngData() ?? Data()
            let date = Calendar.current.date(
                byAdding: .day, value: -spec.daysAgo, to: Date()
            ) ?? Date()
            let item = ScreenshotItem(
                demoID: "demo-screenshot-\(index)",
                date: date,
                pixelWidth: Int(image.size.width),
                pixelHeight: Int(image.size.height),
                imageData: data,
                byteSize: Int64(380_000 + index * 47_000)
            )
            return Entry(
                item: item,
                text: ([spec.title] + spec.lines).joined(separator: "\n")
            )
        }
    }

    /// 스크린샷처럼 보이는 카드 이미지. 실제 사진이 아니라 데모용 그림이다.
    private static func makeScreenshotImage(
        title: String,
        lines: [String],
        hue: CGFloat
    ) -> UIImage {
        let size = CGSize(width: 390, height: 693)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            UIColor(hue: hue, saturation: 0.55, brightness: 0.92, alpha: 1)
                .setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.white.withAlphaComponent(0.92).setFill()
            let card = CGRect(x: 24, y: 90, width: size.width - 48, height: 430)
            UIBezierPath(roundedRect: card, cornerRadius: 24).fill()

            let titleAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 30, weight: .bold),
                .foregroundColor: UIColor(hue: hue, saturation: 0.7,
                                           brightness: 0.45, alpha: 1),
            ]
            (title as NSString).draw(
                at: CGPoint(x: 48, y: 130), withAttributes: titleAttributes
            )
            let lineAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 19, weight: .regular),
                .foregroundColor: UIColor.darkGray,
            ]
            for (offset, line) in lines.enumerated() {
                (line as NSString).draw(
                    at: CGPoint(x: 48, y: 200 + CGFloat(offset) * 44),
                    withAttributes: lineAttributes
                )
            }
            UIColor.white.withAlphaComponent(0.85).setFill()
            UIBezierPath(
                roundedRect: CGRect(x: 24, y: 560, width: size.width - 48, height: 64),
                cornerRadius: 16
            ).fill()
        }
    }

    // MARK: - 정리 탭용 데모 후보 (비슷한 묶음 + 큰 파일)

    /// 실제 사진첩을 읽지 않는다. 캡처용 시뮬레이터에서 사진 권한
    /// 프롬프트가 화면을 덮지 않게 메모리 후보로 채운다.
    @MainActor
    static func duplicateEntries() -> (
        groups: [[DuplicateEngine.PhotoCandidate]],
        largeFiles: [DuplicateEngine.PhotoCandidate]
    ) {
        func candidate(
            _ id: String, _ image: UIImage, byteSize: Int64, daysAgo: Int
        ) -> DuplicateEngine.PhotoCandidate {
            DuplicateEngine.PhotoCandidate(
                demoID: id,
                date: Calendar.current.date(
                    byAdding: .day, value: -daysAgo, to: Date()
                ) ?? Date(),
                pixelWidth: Int(image.size.width),
                pixelHeight: Int(image.size.height),
                byteSize: byteSize,
                imageData: image.jpegData(compressionQuality: 0.85) ?? Data()
            )
        }
        let groupA = (0..<4).map { step in
            candidate(
                "demo-similar-a-\(step)",
                makeSceneImage(hue: 0.58, brightness: 0.75 + CGFloat(step) * 0.04),
                byteSize: Int64(2_400_000 + step * 180_000),
                daysAgo: step + 1
            )
        }
        let groupB = (0..<3).map { step in
            candidate(
                "demo-similar-b-\(step)",
                makeSceneImage(hue: 0.08, brightness: 0.8 + CGFloat(step) * 0.04),
                byteSize: Int64(1_900_000 + step * 150_000),
                daysAgo: step + 5
            )
        }
        let large = [
            candidate(
                "demo-large-0",
                makeNoiseImage(width: 900, height: 675, seed: 7),
                byteSize: 9_800_000, daysAgo: 20
            ),
            candidate(
                "demo-large-1",
                makeNoiseImage(width: 900, height: 675, seed: 13),
                byteSize: 7_600_000, daysAgo: 34
            ),
        ]
        return (groups: [groupA, groupB], largeFiles: large)
    }

    private static func makeSceneImage(hue: CGFloat, brightness: CGFloat) -> UIImage {
        let size = CGSize(width: 800, height: 1000)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            UIColor(hue: hue, saturation: 0.5, brightness: brightness, alpha: 1)
                .setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.white.withAlphaComponent(0.9).setFill()
            context.cgContext.fillEllipse(
                in: CGRect(x: 260, y: 180, width: 280, height: 280)
            )
            UIColor(hue: hue, saturation: 0.7, brightness: brightness * 0.6, alpha: 1)
                .setFill()
            context.fill(CGRect(x: 0, y: 640, width: size.width, height: 360))
        }
    }

    private static func makeNoiseImage(width: Int, height: Int, seed: UInt64) -> UIImage {
        var state = seed &* 2_654_435_761 + 1
        func nextByte() -> UInt8 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return UInt8(truncatingIfNeeded: state >> 33)
        }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for index in stride(from: 0, to: pixels.count, by: 4) {
            pixels[index] = nextByte()
            pixels[index + 1] = nextByte()
            pixels[index + 2] = nextByte()
            pixels[index + 3] = 255
        }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        if let cgImage = context?.makeImage() {
            return UIImage(cgImage: cgImage)
        }
        return UIImage()
    }
}
#endif
