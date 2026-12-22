import AVFoundation
@testable import BiangBiangUI
import ChineseExample
import SwiftUI
import Testing

@MainActor
struct RecognizedTextOverlayTests {
    @Test(arguments: [false, true])
    func coversOffCenterTextInAspectFitImage(still: Bool) throws {
        let context = BiangBiangContext(config: ChineseConfig.chineseConfig,
                                        settings: SettingsStore(), audio: SystemTTSAudioProvider())
        let camera = OCRCameraModel(profile: context.activeProfile, engine: context.engine)
        camera.lastImagePixelSize = CGSize(width: 600, height: 800)
        if still {
            camera.capturedImage = UIImage()
        } else {
            camera.attachPreviewLayer(AVCaptureVideoPreviewLayer(session: camera.session))
        }
        let box = RecognizedTextBox(text: "宝可梦", pixelRect: CGRect(x: 240, y: 200, width: 320, height: 100))
        let overlay = RecognizedTextOverlay(cameraModel: camera, original: box.text,
                                            transliteration: "bǎo kě mèng", boundingBox: box,
                                            viewSize: CGSize(width: 300, height: 600))
            .frame(width: 300, height: 600)
            .environment(context)
        let image = try #require(ImageRenderer(content: overlay).cgImage)
        let mask = try #require(CGContext(data: nil, width: 300, height: 600, bitsPerComponent: 8,
                                          bytesPerRow: 600, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        mask.draw(image, in: CGRect(x: 0, y: 0, width: 300, height: 600))
        let pixels = try Data(bytes: #require(mask.data), count: mask.bytesPerRow * mask.height)
        func alpha(_ x: Int, _ y: Int) -> UInt8 {
            pixels[y * mask.bytesPerRow + 2 * x + 1]
        }

        // Half scale with 100 points of letterboxing: x 120...280, y 200...250.
        for (x, y) in [(123, 225), (277, 225), (200, 202), (200, 248)] {
            #expect(alpha(x, y) == 255)
        }
        #expect(alpha(200, 175) == 0)
    }
}
