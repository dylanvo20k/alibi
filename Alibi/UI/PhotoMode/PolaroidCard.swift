import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// A developed picture: the square photo, its caption and the finished card image for sharing.
struct PolaroidPrint: Identifiable {
    let id = UUID()
    var photo: CGImage
    var caption: PolaroidCaption
    var card: UIImage?
}

/// Image work for the print, all in code: square crop, the focus band's blur, a soft film vignette,
/// and rendering the card for the share sheet.
@MainActor enum PhotoDarkroom {
    private static let context = CIContext()

    static func develop(_ frame: CGImage, crop: CGRect, focus: FocusBand, pointScale: Float) -> CGImage? {
        let bounds = CGRect(x: 0, y: 0, width: frame.width, height: frame.height)
        let square = crop.intersection(bounds).isEmpty ? bounds : crop.intersection(bounds)
        guard let cropped = frame.cropping(to: square) else { return nil }
        var image = CIImage(cgImage: cropped)
        let extent = image.extent

        if !focus.isOff, let mask = focusMask(focus, size: extent.size) {
            let blur = CIFilter.maskedVariableBlur()
            blur.inputImage = image.clampedToExtent()
            blur.mask = mask
            blur.radius = FocusBand.maxBlurPoints * pointScale * 0.6
            if let out = blur.outputImage { image = out.cropped(to: extent) }
        }
        let warm = CIFilter.temperatureAndTint()
        warm.inputImage = image
        warm.neutral = CIVector(x: 6500, y: 0)
        warm.targetNeutral = CIVector(x: 5900, y: 8)
        if let out = warm.outputImage { image = out }
        let vignette = CIFilter.vignette()
        vignette.inputImage = image
        vignette.intensity = 0.55
        vignette.radius = Float(min(extent.width, extent.height)) / 90
        if let out = vignette.outputImage { image = out.cropped(to: extent) }
        return context.createCGImage(image, from: extent)
    }

    /// Greyscale mask: white where the band says blur. Core Image's origin is bottom-left, the band's top-left.
    static func focusMask(_ focus: FocusBand, size: CGSize) -> CIImage? {
        let width = 4, height = max(Int(size.height.rounded()), 2)
        var bytes = [UInt8](repeating: 0, count: width * height)
        for row in 0..<height {
            // Row 0 of the bitmap is the top of the image.
            let y = Float(row) / Float(height - 1)
            let v = UInt8((focus.blur(atY: y) * 255).rounded())
            for col in 0..<width { bytes[row * width + col] = v }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                               space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        let mask = CIImage(cgImage: cg)
        return mask.transformed(by: CGAffineTransform(scaleX: size.width / CGFloat(width), y: 1))
    }

    static func renderCard(_ card: PolaroidCard) -> UIImage? {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage
    }
}

/// The instant-film card: paper frame, the square photo, the case title written in the chin and a date stamp.
struct PolaroidCard: View {
    var photo: CGImage
    var caption: PolaroidCaption
    var width: CGFloat = 340

    private var layout: PolaroidLayout { PolaroidLayout(cardWidth: Float(width)) }

    var body: some View {
        let l = layout
        VStack(alignment: .leading, spacing: 0) {
            Image(decorative: photo, scale: 1)
                .resizable()
                .interpolation(.high)
                .aspectRatio(1, contentMode: .fill)
                .frame(width: CGFloat(l.photoSide), height: CGFloat(l.photoSide))
                .clipped()
                .overlay(Rectangle().strokeBorder(.black.opacity(0.18), lineWidth: 0.5))
            VStack(alignment: .leading, spacing: 4) {
                Text(caption.title)
                    .font(.system(size: width * 0.072, weight: .semibold, design: .serif).italic())
                    .foregroundStyle(PhotoCardInk.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(caption.subtitle)
                    .font(.system(size: width * 0.037, design: .serif))
                    .foregroundStyle(PhotoCardInk.ink.opacity(0.75))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                HStack {
                    Text("ALIBI · CASE FILE")
                        .font(.system(size: width * 0.026, weight: .semibold, design: .monospaced))
                        .tracking(1.4)
                        .foregroundStyle(PhotoCardInk.ink.opacity(0.45))
                    Spacer()
                    Text(caption.stamp)
                        .font(.system(size: width * 0.03, weight: .bold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(PhotoCardInk.stamp)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PhotoCardInk.stamp, lineWidth: 1.2))
                        .rotationEffect(.degrees(-4))
                }
            }
            .padding(.top, CGFloat(l.border) * 0.9)
            .padding(.bottom, CGFloat(l.border) * 0.6)
            .frame(width: CGFloat(l.photoSide), height: CGFloat(l.chin), alignment: .topLeading)
        }
        .padding([.top, .horizontal], CGFloat(l.border))
        .frame(width: CGFloat(l.cardWidth), height: CGFloat(l.cardHeight))
        .background(PhotoCardInk.paper)
        .environment(\.colorScheme, .light)
    }
}

/// Card colours, taken from the scene palette so the print matches the diorama.
@MainActor enum PhotoCardInk {
    static let paper = StageMaterials.swiftUIColor(.paper)
    static let ink = StageMaterials.swiftUIColor(.night)
    static let stamp = StageMaterials.swiftUIColor(.velvet)
}

/// The print sliding out and developing, with the share sheet.
struct PolaroidDevelopView: View {
    var print: PolaroidPrint
    var reduceMotion: Bool
    var onRetake: () -> Void
    @State private var developed = false
    @State private var landed = false

    var body: some View {
        ZStack {
            Theme.night.opacity(0.82).ignoresSafeArea()
                .onTapGesture(perform: onRetake)
            VStack(spacing: 22) {
                ZStack {
                    PolaroidCard(photo: print.photo, caption: print.caption)
                    // The photo starts as a milky blank and develops.
                    if !developed {
                        let l = PolaroidLayout(cardWidth: 340)
                        Rectangle()
                            .fill(PhotoCardInk.paper.mix(with: .gray, by: 0.25))
                            .frame(width: CGFloat(l.photoSide), height: CGFloat(l.photoSide))
                            .offset(y: -CGFloat(l.cardHeight - l.photoSide) / 2 + CGFloat(l.border))
                            .transition(.opacity)
                    }
                }
                .compositingGroup()
                .shadow(color: .black.opacity(0.5), radius: 18, y: 10)
                .rotationEffect(.degrees(landed ? -2 : 6))
                .offset(y: landed ? 0 : 60)
                .scaleEffect(landed ? 1 : 0.9)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Photo of \(print.caption.title). \(print.caption.subtitle). \(print.caption.stamp)")

                HStack(spacing: 14) {
                    Button(action: onRetake) {
                        Label("Retake", systemImage: "camera.rotate")
                            .padding(.horizontal, 6)
                    }
                    .buttonStyle(.glass)
                    if let card = print.card {
                        let image = Image(uiImage: card)
                        ShareLink(item: image, preview: SharePreview(print.caption.title, image: image)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .padding(.horizontal, 6)
                        }
                        .buttonStyle(.lamp)
                    }
                }
                .controlSize(.large)
            }
            .padding()
        }
        .task {
            if reduceMotion {
                landed = true
                developed = true
                return
            }
            withAnimation(.spring(duration: 0.6, bounce: 0.25)) { landed = true }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.easeInOut(duration: 1.6)) { developed = true }
        }
    }
}
