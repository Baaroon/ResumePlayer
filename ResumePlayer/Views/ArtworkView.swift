import SwiftUI

struct ArtworkStyle {
    let primary: Color
    let secondary: Color

    init(itemID: AudioItem.ID) {
        let seed = withUnsafeBytes(of: itemID.uuid) { bytes in bytes.reduce(0) { $0 + Int($1) } }
        let palette = artworkPalettes[seed % artworkPalettes.count]
        primary = Color(hex: palette.primary)
        secondary = Color(hex: palette.secondary)
    }
}

private let coverAspectRatio: CGFloat = 2.0 / 3.0

private let artworkPalettes: [(primary: UInt32, secondary: UInt32)] = [
    (0xE8115B, 0x6E0A2E),
    (0x8D67AB, 0x3B2652),
    (0x2D46B9, 0x141F57),
    (0x27856A, 0x0E3D31),
    (0xF59B23, 0x7A4405),
    (0x509BF5, 0x1B4580),
    (0xBA5D07, 0x542903),
    (0x1DB954, 0x0B4D23),
]

struct ArtworkView: View {
    let item: AudioItem
    let cornerRadius: CGFloat
    @EnvironmentObject private var coverArtStore: CoverArtStore

    var body: some View {
        let style = ArtworkStyle(itemID: item.id)
        GeometryReader { proxy in
            Group {
                if let coverImage = coverArtStore.image(for: item) {
                    Image(uiImage: coverImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(colors: [style.primary, style.secondary], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay {
                            Image(systemName: "waveform")
                                .font(.system(size: proxy.size.width * 0.4, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .aspectRatio(coverAspectRatio, contentMode: .fit)
        .clipShape(.rect(cornerRadius: cornerRadius))
        .contentShape(.rect(cornerRadius: cornerRadius))
        .accessibilityHidden(true)
        .id(coverArtStore.revision)
    }
}
