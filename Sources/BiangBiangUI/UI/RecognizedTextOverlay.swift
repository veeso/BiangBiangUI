//
//  RecognizedTextOverlay.swift
//  BiangBiangUI
//
//  Port of RecognizedTextOverlay from BiangBiang Hanzi.
//  Generalisation notes vs. the reference:
//    • `hanzi`/`pinyin` parameters renamed to `original`/`transliteration`.
//    • `showPinyin` → `cameraModel.showTransliteration` (renamed in OCRCameraModel).
//    • Scale-ratio logic: `original.count / transliteration.count` — identical
//      semantics; the names changed but the formula is verbatim.
//    • Long-press save: `ctx.settings.addHistory(original:transliteration:variantId:)`
//      with `ctx.activeVariant?.id ?? ""`, replacing the reference's Cantonese/
//      Mandarin `HistoryVariant` enum (which is app-specific).
//    • Font scaling, toast wiring — verbatim from reference.
//

#if canImport(UIKit)
    import SwiftUI
    import UIKit

    /// Tappable overlay rendered on top of a recognised text box.
    ///
    /// - Tap: copies `textToDisplay` to the clipboard and briefly shows the
    ///   in-overlay checkmark + the global copied toast.
    /// - Long-press: saves the entry to history via `ctx.settings.addHistory` and
    ///   shows the global saved toast.
    ///
    /// The live preview and still image both aspect-fit the OCR frame in the camera pane.
    public struct RecognizedTextOverlay: View {
        @Environment(BiangBiangContext.self) private var ctx
        @State private var isCopied = false
        @State private var measuredSize: CGSize = .zero

        let cameraModel: OCRCameraModel
        let original: String
        let transliteration: String
        let boundingBox: RecognizedTextBox
        let viewSize: CGSize

        private static let minFontSize: CGFloat = 12
        private static let minTapTarget: CGFloat = 44

        public init(
            cameraModel: OCRCameraModel,
            original: String,
            transliteration: String,
            boundingBox: RecognizedTextBox,
            viewSize: CGSize
        ) {
            self.cameraModel = cameraModel
            self.original = original
            self.transliteration = transliteration
            self.boundingBox = boundingBox
            self.viewSize = viewSize
        }

        public var body: some View {
            let frame = aspectFitRect(boundingBox.pixelRect, imageSize: cameraModel.lastImagePixelSize, in: viewSize)
            let textToDisplay = cameraModel.showTransliteration ? transliteration : original
            let scaleRatio =
                cameraModel.showTransliteration
                    ? CGFloat(original.count) / CGFloat(max(transliteration.count, 1)) : 1.0
            let scaleFactor = min(
                max(scaleRatio, ctx.config.minimumOcrScaleFactor), 1.0
            )
            let fontSize = max(Self.minFontSize, frame.height * scaleFactor)

            let position = CGPoint(
                x: clampedCenter(frame.midX, length: measuredSize.width, limit: viewSize.width),
                y: clampedCenter(frame.midY, length: measuredSize.height, limit: viewSize.height)
            )

            Button {
                copy(textToDisplay)
            } label: {
                HStack(spacing: 4) {
                    Text(textToDisplay)
                        .font(.system(size: fontSize, weight: .medium))
                        .foregroundStyle(.primary)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    if isCopied {
                        Image(systemName: "checkmark")
                            .font(.system(size: fontSize * 0.7, weight: .bold))
                            .foregroundStyle(Color.accentColor)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(minWidth: frame.width, minHeight: frame.height)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: AppDesign.cornerRadiusCompact)
                        .fill(Color(uiColor: .systemBackground))
                        .shadow(
                            color: .black.opacity(0.25),
                            radius: 2,
                            x: 0,
                            y: 1
                        )
                )
                .scaleEffect(isCopied ? 1.08 : 1.0)
                .background(sizeReader)
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.3).onEnded { _ in
                    ctx.settings.addHistory(
                        original: original,
                        transliteration: transliteration,
                        variantId: ctx.activeVariant?.id ?? ""
                    )
                    cameraModel.showSavedToast = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        cameraModel.showSavedToast = false
                    }
                }
            )
            .frame(
                minWidth: Self.minTapTarget,
                minHeight: Self.minTapTarget
            )
            .contentShape(Rectangle())
            .position(position)
            .animation(
                .easeOut(duration: AppDesign.shortAnimation),
                value: isCopied
            )
            .sensoryFeedback(.impact(weight: .light), trigger: isCopied) { _, new in
                new
            }
            .accessibilityLabel(Text(textToDisplay))
            .accessibilityHint("Tap to copy, long-press to save to History")
        }

        // MARK: - Size reader

        private var sizeReader: some View {
            GeometryReader { proxy in
                Color.clear
                    .preference(key: SizePreferenceKey.self, value: proxy.size)
            }
            .onPreferenceChange(SizePreferenceKey.self) { newSize in
                Task { @MainActor in
                    if newSize != measuredSize {
                        measuredSize = newSize
                    }
                }
            }
        }

        private func clampedCenter(_ center: CGFloat, length: CGFloat, limit: CGFloat) -> CGFloat {
            let half = min(length, limit) / 2
            return min(max(center, half), limit - half)
        }

        private func copy(_ text: String) {
            UIPasteboard.general.string = text

            isCopied = true
            cameraModel.showCopiedToast = true
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                withAnimation(.easeOut(duration: AppDesign.shortAnimation)) {
                    isCopied = false
                }
                try? await Task.sleep(for: .milliseconds(400))
                withAnimation(.easeOut(duration: AppDesign.shortAnimation)) {
                    cameraModel.showCopiedToast = false
                }
            }
        }

        // MARK: - Pixel-rect → view coordinate conversion

        /// Map a pixel-space rect (top-left origin) onto the `scaledToFit`
        /// display rect of an image of `imageSize` inside `viewSize`. No
        /// y-flip: pixel space and view space share a top-left origin.
        private func aspectFitRect(
            _ rect: CGRect,
            imageSize: CGSize,
            in viewSize: CGSize
        ) -> CGRect {
            guard imageSize.width > 0, imageSize.height > 0,
                  viewSize.width > 0, viewSize.height > 0
            else { return .zero }

            let scale = min(
                viewSize.width / imageSize.width,
                viewSize.height / imageSize.height
            )
            let displayW = imageSize.width * scale
            let displayH = imageSize.height * scale
            let offsetX = (viewSize.width - displayW) * 0.5
            let offsetY = (viewSize.height - displayH) * 0.5

            return CGRect(
                x: offsetX + rect.minX * scale,
                y: offsetY + rect.minY * scale,
                width: rect.width * scale,
                height: rect.height * scale
            )
        }
    }

    // MARK: - SizePreferenceKey (private, verbatim from reference)

    private struct SizePreferenceKey: PreferenceKey {
        static let defaultValue: CGSize = .zero

        static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
            value = nextValue()
        }
    }
#endif
