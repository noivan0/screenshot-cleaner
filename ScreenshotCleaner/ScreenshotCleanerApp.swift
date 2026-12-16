import SwiftUI

/// Screenshot Cleaner — 1호 앱 (스크린샷 정리·검색)
/// 전부 온디바이스: PhotoKit + Vision OCR. 계정·서버·광고·분석 SDK 없음.
/// 개인정보 라벨: Data Not Collected.
@main
struct ScreenshotCleanerApp: App {
    @StateObject private var photoLibrary = PhotoLibraryService()
    @StateObject private var ocrService = OCRService()
    @StateObject private var store = StoreService()
    @State private var showingPaywall = false

    var body: some Scene {
        WindowGroup {
            ContentView(showingPaywall: $showingPaywall)
                .environmentObject(photoLibrary)
                .environmentObject(ocrService)
                .environmentObject(store)
                .onAppear {
                    // Pro 상태가 바뀌면 OCR 무료 한도 판정에 반영한다.
                    ocrService.isPro = store.isPro
                }
                .onChange(of: store.isPro) { isPro in
                    ocrService.isPro = isPro
                }
                .task {
                    await store.updateEntitlements()
                    await store.loadProducts()
                }
        }
    }
}
