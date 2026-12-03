import SwiftUI
import UIKit

private struct MarqueeTextWidthKey: PreferenceKey {
    nonisolated(unsafe) static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct MarqueeText: View {
    let text: String
    let font: Font
    var isScrolling: Bool = true

    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0
    @State private var offset: CGFloat = 0

    private var overflow: CGFloat { max(0, textWidth - containerWidth) }
    private var shouldScroll: Bool { overflow > 2 && isScrolling }

    var body: some View {
        GeometryReader { geometry in
            Color.clear
                .onAppear { containerWidth = geometry.size.width }
                .onChange(of: geometry.size.width) { _, newWidth in
                    containerWidth = newWidth
                    restartScrollingIfNeeded()
                }

            Text(text)
                .font(font)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .background {
                    GeometryReader { textGeometry in
                        Color.clear.preference(
                            key: MarqueeTextWidthKey.self,
                            value: textGeometry.size.width
                        )
                    }
                }
                .offset(x: shouldScroll ? offset : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: Self.lineHeight)
        .clipped()
        .onPreferenceChange(MarqueeTextWidthKey.self) { newWidth in
            textWidth = newWidth
            restartScrollingIfNeeded()
        }
        .onChange(of: text) { _, _ in
            offset = 0
            restartScrollingIfNeeded()
        }
        .onChange(of: isScrolling) { _, _ in
            offset = 0
            restartScrollingIfNeeded()
        }
    }

    private func restartScrollingIfNeeded() {
        offset = 0
        guard shouldScroll else { return }

        let duration = max(4, Double(overflow) / 24)
        withAnimation(.linear(duration: duration).delay(1).repeatForever(autoreverses: true)) {
            offset = -overflow
        }
    }

    private static var lineHeight: CGFloat {
        UIFont.preferredFont(forTextStyle: .subheadline).lineHeight
    }
}
