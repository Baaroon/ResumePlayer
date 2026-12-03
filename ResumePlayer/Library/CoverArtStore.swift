import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import UIKit

@MainActor
final class CoverArtStore: ObservableObject {
    @Published private(set) var revision = 0

    private let maximumCoverPixelLength: CGFloat = 1200
    private let coverCompressionQuality: CGFloat = 0.9
    private let coversDirectory: URL
    private let fileManager: FileManager
    private let ciContext: CIContext
    private var imageCache: [AudioItem.ID: UIImage] = [:]
    private var backgroundColorCache: [AudioItem.ID: UIColor] = [:]

    init(
        rootDirectory: URL,
        fileManager: FileManager = .default,
        ciContext: CIContext = CIContext(options: [.workingColorSpace: NSNull()])
    ) {
        coversDirectory = rootDirectory.appending(path: "Covers", directoryHint: .isDirectory)
        self.fileManager = fileManager
        self.ciContext = ciContext
    }

    func backgroundColor(for item: AudioItem) -> UIColor? {
        if let cached = backgroundColorCache[item.id] {
            return cached
        }
        guard
            let image = image(for: item),
            let ciImage = CIImage(image: image)
        else {
            return nil
        }

        let filter = CIFilter.areaAverage()
        filter.inputImage = ciImage
        filter.extent = ciImage.extent
        guard let outputImage = filter.outputImage else { return nil }

        var bitmap = [UInt8](repeating: 0, count: 4)
        ciContext.render(
            outputImage,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: nil
        )

        let averageColor = UIColor(
            red: CGFloat(bitmap[0]) / 255,
            green: CGFloat(bitmap[1]) / 255,
            blue: CGFloat(bitmap[2]) / 255,
            alpha: 1
        )
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        averageColor.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)

        let backgroundColor = UIColor(
            hue: hue,
            saturation: min(saturation * 1.3, 1),
            brightness: min(max(brightness, 0.25), 0.6),
            alpha: 1
        )
        backgroundColorCache[item.id] = backgroundColor
        return backgroundColor
    }

    func image(for item: AudioItem) -> UIImage? {
        if let cached = imageCache[item.id] {
            return cached
        }
        guard let coverFileName = item.coverFileName else { return nil }
        let fileURL = coversDirectory.appending(path: coverFileName, directoryHint: .notDirectory)
        guard
            let data = try? Data(contentsOf: fileURL),
            let image = UIImage(data: data)
        else {
            return nil
        }
        imageCache[item.id] = image
        return image
    }

    func primeCache(for items: [AudioItem]) {
        for item in items {
            _ = image(for: item)
        }
        bumpRevision()
    }

    func importCover(_ data: Data, for item: AudioItem, library: AudioLibrary) throws {
        guard let sourceImage = UIImage(data: data) else {
            throw CoverArtStoreError.invalidImageData
        }
        let image = resized(sourceImage)
        guard let jpegData = image.jpegData(compressionQuality: coverCompressionQuality) else {
            throw CoverArtStoreError.invalidImageData
        }
        let fileName = try saveCoverData(jpegData, for: item.id)
        if let existingFileName = item.coverFileName, existingFileName != fileName {
            try? fileManager.removeItem(at: coversDirectory.appending(path: existingFileName))
        }
        library.setCover(fileName: fileName, for: item.id)
        imageCache[item.id] = image
        backgroundColorCache[item.id] = nil
        bumpRevision()
    }

    private func saveCoverData(_ data: Data, for itemID: AudioItem.ID) throws -> String {
        try fileManager.createDirectory(at: coversDirectory, withIntermediateDirectories: true)
        let fileName = "\(itemID.uuidString).jpg"
        try data.write(to: coversDirectory.appending(path: fileName), options: .atomic)
        return fileName
    }

    private func resized(_ image: UIImage) -> UIImage {
        let longestSide = max(image.size.width, image.size.height) * image.scale
        guard longestSide > maximumCoverPixelLength else { return image }
        let factor = maximumCoverPixelLength / longestSide
        let targetSize = CGSize(
            width: (image.size.width * image.scale * factor).rounded(),
            height: (image.size.height * image.scale * factor).rounded()
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    private func bumpRevision() {
        revision &+= 1
    }
}

enum CoverArtStoreError: Error {
    case invalidImageData
}
