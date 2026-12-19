#if DEBUG
import Foundation
import UIKit

/// DEBUG 전용 데모 시드. 실제 화면 캡처(스토어 스크린샷·CI 검증)를 위해
/// 실제 스크린샷처럼 보이는 데이터를 채운다.
///
/// 릴리스 빌드에는 이 파일 전체가 들어가지 않는다(#if DEBUG).
/// 실행 인자 `-SievlyDemoSeed`가 있을 때만 동작한다.
/// 시드 사진(DemoSeedAssets/*.jpg)은 앱 번들·pbxproj에 넣지 않는다 —
/// screenshots.yml이 시뮬레이터 .app의 DemoSeed/ 폴더로 복사하는
/// 캡처 경로에서만 존재한다. 사진이 없으면 단색 폴백으로 그린다.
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

    static var showsReview: Bool {
        ProcessInfo.processInfo.arguments.contains("-SievlyDemoReview")
    }

    /// `-SievlyDemoSearch receipt` — 검색 결과 상태로 캡처한다.
    static var demoSearchQuery: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-SievlyDemoSearch"),
              index + 1 < args.count
        else { return nil }
        return args[index + 1]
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
            keptIDs: Set(entries.prefix(2).map { $0.item.id })
        )
        ocrService.seedDemoCache(
            Dictionary(uniqueKeysWithValues: entries.map { ($0.item.id, $0.text) })
        )
    }

    @MainActor
    static func vaultEntries() -> [(data: Data, width: Int, height: Int)] {
        let names = ["boarding", "wallet", "contract", "picnic", "lake", "planner"]
        return names.map { name in
            let image = renderPlain(photoName: name)
            return (
                data: image.jpegData(compressionQuality: 0.85) ?? Data(),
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

    private enum Chrome {
        case document(title: String, subtitle: String, rows: [(String, String)])
        case messages(name: String, bubbles: [(String, Bool)])
        case map(title: String, subtitle: String)
        case plain
    }

    private struct Spec {
        let photo: String
        let chrome: Chrome
        let text: String
        let daysAgo: Int
        let byteSize: Int64
    }

    private static func screenshotEntries() -> [Entry] {
        let specs: [Spec] = [
            Spec(
                photo: "cafe-receipt",
                chrome: .document(
                    title: "Cafe Onion",
                    subtitle: "Receipt · Card approved",
                    rows: [("Americano", "4,500"), ("Croissant", "5,500"),
                           ("Total", "12,000")]
                ),
                text: "Cafe Onion\nReceipt\nAmericano 4,500\nCroissant 5,500\nTotal 12,000\nPayment approved",
                daysAgo: 1, byteSize: 486_000
            ),
            Spec(
                photo: "boarding",
                chrome: .document(
                    title: "Boarding pass",
                    subtitle: "ICN → NRT · Flight KE703",
                    rows: [("Seat", "14A"), ("Gate", "7"),
                           ("Reservation", "ABC123")]
                ),
                text: "Boarding pass\nICN to NRT\nFlight KE703\nSeat 14A\nGate 7\nReservation ABC123",
                daysAgo: 2, byteSize: 512_000
            ),
            Spec(
                photo: "dinner",
                chrome: .messages(
                    name: "Mom",
                    bubbles: [("Dinner at 7 on Sunday?", false),
                              ("I'll bring dessert", true),
                              ("See you there", false)]
                ),
                text: "Chat with Mom\nMessage: Dinner at 7 on Sunday?\nMessage: I'll bring dessert\nMessage: See you there",
                daysAgo: 3, byteSize: 438_000
            ),
            Spec(
                photo: "wallet",
                chrome: .document(
                    title: "Verification code",
                    subtitle: "Do not share this code",
                    rows: [("Code", "482 913"), ("Expires in", "3:00")]
                ),
                text: "Your verification code is 482913\nDo not share it\nOne-time passcode",
                daysAgo: 4, byteSize: 391_000
            ),
            Spec(
                photo: "bookstore",
                chrome: .document(
                    title: "Bookstore",
                    subtitle: "Receipt · Payment done",
                    rows: [("Subtotal", "28,000"), ("Tax", "2,800"),
                           ("Order total", "30,800")]
                ),
                text: "Bookstore\nReceipt\nSubtotal 28,000\nOrder total 30,800\nPayment done",
                daysAgo: 5, byteSize: 465_000
            ),
            Spec(
                photo: "cinema",
                chrome: .document(
                    title: "Movie ticket",
                    subtitle: "Saturday 19:30 · Screen 4",
                    rows: [("Seat", "H12"), ("Reservation", "8841")]
                ),
                text: "Movie ticket\nSaturday 19:30\nSeat H12\nReservation 8841",
                daysAgo: 6, byteSize: 529_000
            ),
            Spec(
                photo: "parcel",
                chrome: .document(
                    title: "Package delivered",
                    subtitle: "Left at the front door",
                    rows: [("Order total", "39,900"), ("Delivered", "18:24")]
                ),
                text: "Package delivered\nOrder total 39,900\nPayment complete",
                daysAgo: 7, byteSize: 447_000
            ),
            Spec(
                photo: "city",
                chrome: .map(
                    title: "Saved place",
                    subtitle: "12 min walk · Open until 22:00"
                ),
                text: "Saved place\n12 min walk\nOpen until 22:00",
                daysAgo: 8, byteSize: 603_000
            ),
            Spec(
                photo: "pharmacy",
                chrome: .document(
                    title: "Pharmacy",
                    subtitle: "Receipt No. 221",
                    rows: [("Amount due", "8,400"), ("Payment", "Card")]
                ),
                text: "Pharmacy\nReceipt No. 221\nAmount due 8,400\nPayment by card",
                daysAgo: 9, byteSize: 402_000
            ),
            Spec(
                photo: "wing",
                chrome: .document(
                    title: "Flight KE703",
                    subtitle: "Boarding 09:40",
                    rows: [("Gate", "112"), ("Seat", "14A"),
                           ("Reservation", "ABC123")]
                ),
                text: "Flight KE703\nBoarding 09:40\nGate 112\nSeat 14A\nReservation ABC123",
                daysAgo: 10, byteSize: 558_000
            ),
            Spec(
                photo: "planner",
                chrome: .messages(
                    name: "Team chat",
                    bubbles: [("Meeting moved to 3pm", false),
                              ("Updated the calendar", true),
                              ("Thanks!", false)]
                ),
                text: "Team chat\nMessage: Meeting moved to 3pm\nMessage: Updated the calendar",
                daysAgo: 11, byteSize: 419_000
            ),
            Spec(
                photo: "beach",
                chrome: .plain,
                text: "Jeju island\nSunset at the beach",
                daysAgo: 12, byteSize: 671_000
            ),
        ]
        return specs.enumerated().map { index, spec in
            let image = renderScreenshot(photoName: spec.photo, chrome: spec.chrome)
            let data = image.jpegData(compressionQuality: 0.85) ?? Data()
            let date = Calendar.current.date(
                byAdding: .day, value: -spec.daysAgo, to: Date()
            ) ?? Date()
            let item = ScreenshotItem(
                demoID: "demo-screenshot-\(index)",
                date: date,
                pixelWidth: Int(image.size.width),
                pixelHeight: Int(image.size.height),
                imageData: data,
                byteSize: spec.byteSize
            )
            return Entry(item: item, text: spec.text)
        }
    }

    // MARK: - 정리 탭용 데모 후보 (비슷한 묶음 + 큰 파일)

    /// 실제 사진첩을 읽지 않는다. 캡처용 시뮬레이터에서 사진 권한
    /// 프롬프트가 화면을 덮지 않게 메모리 후보로 채운다.
    /// 비슷한 묶음은 같은 사진의 크롭·노출 변형으로 만든다(연속 촬영처럼).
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
                renderVariant(photoName: "beach", step: step),
                byteSize: Int64(2_400_000 + step * 180_000),
                daysAgo: step + 1
            )
        }
        let groupB = (0..<3).map { step in
            candidate(
                "demo-similar-b-\(step)",
                renderVariant(photoName: "latte", step: step),
                byteSize: Int64(1_900_000 + step * 150_000),
                daysAgo: step + 5
            )
        }
        let large = [
            candidate(
                "demo-large-0",
                renderPlain(photoName: "city"),
                byteSize: 9_800_000, daysAgo: 20
            ),
            candidate(
                "demo-large-1",
                renderPlain(photoName: "lake"),
                byteSize: 7_600_000, daysAgo: 34
            ),
        ]
        return (groups: [groupA, groupB], largeFiles: large)
    }

    // MARK: - 렌더링 (사진 + 스크린샷 크롬)

    private static let canvas = CGSize(width: 860, height: 1864) // 430×932 @2x

    /// 캔버스가 이미 픽셀 단위라 렌더 배율은 1로 고정한다(기본 @3x면
    /// 2580×5592로 부풀어 시드 렌더가 캡처 시간 안에 끝나지 않는다).
    private static var renderFormat: UIGraphicsImageRendererFormat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return format
    }

    private static func loadPhoto(_ name: String) -> UIImage? {
        guard let url = Bundle.main.url(
            forResource: name, withExtension: "jpg", subdirectory: "DemoSeed"
        ) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    /// 사진을 캔버스에 aspect-fill로 그린다. 사진이 없으면 단색 폴백.
    private static func drawPhoto(
        _ name: String,
        in rect: CGRect,
        offsetX: CGFloat = 0,
        zoom: CGFloat = 1
    ) {
        guard let photo = loadPhoto(name) else {
            UIColor(red: 0.45, green: 0.42, blue: 0.40, alpha: 1).setFill()
            UIRectFill(rect)
            return
        }
        let scale = max(rect.width / photo.size.width,
                        rect.height / photo.size.height) * zoom
        let size = CGSize(width: photo.size.width * scale,
                          height: photo.size.height * scale)
        let origin = CGPoint(
            x: rect.midX - size.width / 2 + offsetX,
            y: rect.midY - size.height / 2
        )
        UIGraphicsGetCurrentContext()?.saveGState()
        UIBezierPath(rect: rect).addClip()
        photo.draw(in: CGRect(origin: origin, size: size))
        UIGraphicsGetCurrentContext()?.restoreGState()
    }

    private static func renderPlain(photoName: String) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: canvas, format: Self.renderFormat)
        return renderer.image { _ in
            drawPhoto(photoName, in: CGRect(origin: .zero, size: canvas))
        }
    }

    private static func renderVariant(photoName: String, step: Int) -> UIImage {
        let size = CGSize(width: 720, height: 960)
        let renderer = UIGraphicsImageRenderer(size: size, format: Self.renderFormat)
        return renderer.image { _ in
            drawPhoto(
                photoName,
                in: CGRect(origin: .zero, size: size),
                offsetX: CGFloat(step - 1) * 26,
                zoom: 1 + CGFloat(step) * 0.05
            )
            // 노출 차이처럼 보이게 아주 옅은 오버레이만 얹는다.
            if step > 0 {
                // UIRectFill은 copy 블렌드라 반투명 색이 사진을 지워버린다.
                UIColor.white.withAlphaComponent(CGFloat(step) * 0.05).setFill()
                UIBezierPath(rect: CGRect(origin: .zero, size: size)).fill()
            }
        }
    }

    private static func renderScreenshot(photoName: String, chrome: Chrome) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: canvas, format: Self.renderFormat)
        return renderer.image { _ in
            let full = CGRect(origin: .zero, size: canvas)
            switch chrome {
            case .plain:
                drawPhoto(photoName, in: full)
                drawStatusBar(light: true)
            case .document(let title, let subtitle, let rows):
                drawPhoto(photoName, in: full)
                drawStatusBar(light: true)
                drawDocumentSheet(title: title, subtitle: subtitle, rows: rows)
            case .messages(let name, let bubbles):
                drawPhoto(photoName, in: CGRect(
                    x: 0, y: 0, width: canvas.width, height: 620
                ))
                drawStatusBar(light: true)
                drawMessageSheet(name: name, bubbles: bubbles)
            case .map(let title, let subtitle):
                drawPhoto(photoName, in: full)
                drawStatusBar(light: true)
                drawMapChrome(title: title, subtitle: subtitle)
            }
            drawHomeIndicator()
        }
    }

    private static func drawStatusBar(light: Bool) {
        let color = light ? UIColor.white : UIColor.black
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 34, weight: .semibold),
            .foregroundColor: color,
        ]
        ("9:41" as NSString).draw(
            at: CGPoint(x: 64, y: 36), withAttributes: attributes
        )
        // 신호 막대
        color.setFill()
        for index in 0..<4 {
            let height = CGFloat(10 + index * 6)
            UIBezierPath(
                roundedRect: CGRect(
                    x: 636 + CGFloat(index) * 14,
                    y: 66 - height, width: 8, height: height
                ),
                cornerRadius: 2
            ).fill()
        }
        // 배터리
        let battery = CGRect(x: 716, y: 40, width: 52, height: 26)
        color.withAlphaComponent(0.45).setStroke()
        let outline = UIBezierPath(roundedRect: battery, cornerRadius: 8)
        outline.lineWidth = 2
        outline.stroke()
        color.setFill()
        UIBezierPath(
            roundedRect: battery.insetBy(dx: 4, dy: 4), cornerRadius: 5
        ).fill()
    }

    private static func drawHomeIndicator() {
        UIColor.white.withAlphaComponent(0.9).setFill()
        UIBezierPath(
            roundedRect: CGRect(x: canvas.width / 2 - 90, y: canvas.height - 26,
                                width: 180, height: 10),
            cornerRadius: 5
        ).fill()
    }

    private static func sheetPath(top: CGFloat) -> UIBezierPath {
        UIBezierPath(
            roundedRect: CGRect(x: 0, y: top, width: canvas.width,
                                height: canvas.height - top + 60),
            byRoundingCorners: [.topLeft, .topRight],
            cornerRadii: CGSize(width: 56, height: 56)
        )
    }

    private static func drawGrabber(top: CGFloat) {
        UIColor.systemGray4.setFill()
        UIBezierPath(
            roundedRect: CGRect(x: canvas.width / 2 - 44, y: top + 24,
                                width: 88, height: 10),
            cornerRadius: 5
        ).fill()
    }

    private static func drawDocumentSheet(
        title: String, subtitle: String, rows: [(String, String)]
    ) {
        let top = canvas.height * 0.56
        UIColor.white.setFill()
        sheetPath(top: top).fill()
        drawGrabber(top: top)

        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 52, weight: .bold),
            .foregroundColor: UIColor.label,
        ]
        (title as NSString).draw(
            at: CGPoint(x: 56, y: top + 64), withAttributes: titleAttributes
        )
        let subtitleAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 34, weight: .regular),
            .foregroundColor: UIColor.secondaryLabel,
        ]
        (subtitle as NSString).draw(
            at: CGPoint(x: 56, y: top + 140), withAttributes: subtitleAttributes
        )

        var y = top + 244
        for (label, value) in rows {
            let labelAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 36, weight: .regular),
                .foregroundColor: UIColor.secondaryLabel,
            ]
            (label as NSString).draw(
                at: CGPoint(x: 56, y: y), withAttributes: labelAttributes
            )
            let valueAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 38, weight: .semibold),
                .foregroundColor: UIColor.label,
            ]
            let valueSize = (value as NSString).size(withAttributes: valueAttributes)
            (value as NSString).draw(
                at: CGPoint(x: canvas.width - 56 - valueSize.width, y: y),
                withAttributes: valueAttributes
            )
            y += 76
            UIColor.separator.setFill()
            UIRectFill(CGRect(x: 56, y: y - 18, width: canvas.width - 112, height: 1.5))
        }
    }

    private static func drawMessageSheet(name: String, bubbles: [(String, Bool)]) {
        let top: CGFloat = 620
        UIColor.white.setFill()
        sheetPath(top: top).fill()
        drawGrabber(top: top)

        let nameAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 40, weight: .semibold),
            .foregroundColor: UIColor.label,
        ]
        (name as NSString).draw(
            at: CGPoint(x: 56, y: top + 60), withAttributes: nameAttributes
        )

        var y = top + 170
        for (text, isMine) in bubbles {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 36, weight: .regular),
                .foregroundColor: isMine ? UIColor.white : UIColor.label,
            ]
            let textSize = (text as NSString).size(withAttributes: attributes)
            let bubbleWidth = textSize.width + 56
            let bubbleHeight: CGFloat = 84
            let bubbleX = isMine ? canvas.width - 56 - bubbleWidth : 56
            let bubble = CGRect(x: bubbleX, y: y, width: bubbleWidth, height: bubbleHeight)
            (isMine
                ? UIColor(red: 0.761, green: 0.255, blue: 0.047, alpha: 1)
                : UIColor.systemGray5).setFill()
            UIBezierPath(roundedRect: bubble, cornerRadius: 40).fill()
            (text as NSString).draw(
                at: CGPoint(x: bubbleX + 28, y: y + 20),
                withAttributes: attributes
            )
            y += bubbleHeight + 28
        }
    }

    private static func drawMapChrome(title: String, subtitle: String) {
        // 상단 검색 알약
        UIColor.white.setFill()
        UIBezierPath(
            roundedRect: CGRect(x: 48, y: 130, width: canvas.width - 96, height: 96),
            cornerRadius: 48
        ).fill()
        let searchAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 36, weight: .regular),
            .foregroundColor: UIColor.secondaryLabel,
        ]
        ("Search here" as NSString).draw(
            at: CGPoint(x: 120, y: 158), withAttributes: searchAttributes
        )

        let top = canvas.height * 0.72
        UIColor.white.setFill()
        sheetPath(top: top).fill()
        drawGrabber(top: top)
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 48, weight: .bold),
            .foregroundColor: UIColor.label,
        ]
        (title as NSString).draw(
            at: CGPoint(x: 56, y: top + 64), withAttributes: titleAttributes
        )
        let subtitleAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 34, weight: .regular),
            .foregroundColor: UIColor.secondaryLabel,
        ]
        (subtitle as NSString).draw(
            at: CGPoint(x: 56, y: top + 138), withAttributes: subtitleAttributes
        )
    }
}
#endif
