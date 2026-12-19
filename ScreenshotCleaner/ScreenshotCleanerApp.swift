import SwiftUI

/// Sievly — 스크린샷 찾기·비우기·보관
/// 전부 온디바이스: PhotoKit + Vision OCR. 계정·서버·광고·분석 SDK 없음.
/// 개인정보 라벨: Data Not Collected.
@main
struct ScreenshotCleanerApp: App {
    @StateObject private var photoLibrary = PhotoLibraryService()
    @StateObject private var ocrService = OCRService()
    @StateObject private var store = StoreService()
    @State private var showingPaywall: Bool = {
        #if DEBUG
        return DemoSeed.isEnabled && DemoSeed.showsPaywall
        #else
        return false
        #endif
    }()

    var body: some Scene {
        WindowGroup {
            ContentView(showingPaywall: $showingPaywall)
                .environmentObject(photoLibrary)
                .environmentObject(ocrService)
                .environmentObject(store)
                .task {
                    #if DEBUG
                    if DemoSeed.isEnabled {
                        DemoSeed.apply(
                            photoLibrary: photoLibrary,
                            ocrService: ocrService
                        )
                    }
                    #endif
                    await store.updateEntitlements()
                    await store.loadProducts()
                }
        }
    }
}
