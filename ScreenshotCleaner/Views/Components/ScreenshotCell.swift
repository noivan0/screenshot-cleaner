import SwiftUI

/// 썸네일 셀. 썸네일은 PhotoKit에서 온디바이스로 읽는다.
struct ScreenshotCell: View {
    let item: ScreenshotItem
    let isKept: Bool
    let isSelected: Bool
    @EnvironmentObject private var photoLibrary: PhotoLibraryService
    @State private var thumbnail: UIImage?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color(.systemGray5)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .aspectRatio(9 / 16, contentMode: .fit)
            .clipped()

            if isKept {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.white, .green)
                    .padding(4)
            }
            if isSelected {
                Color.accentColor.opacity(0.35)
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .padding(4)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task {
            thumbnail = await photoLibrary.thumbnail(
                for: item,
                size: CGSize(width: 300, height: 533)
            )
        }
    }
}
