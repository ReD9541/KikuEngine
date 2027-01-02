#if os(iOS)
import AVFoundation
import MediaPlayer
import UIKit

/// The cover as iOS 26's tall lock screen artwork. iOS starts the 3:4 picture under the clock, blurs its top and lays the player over
/// its foot, so the square sits in the middle and is mirrored into both margins. iOS only takes a video, so it is a still one, made when asked for.
@available(iOS 26, *)
enum LockArt {
    private nonisolated(unsafe) static var last: (String, MPMediaItemAnimatedArtwork)? // Only `info()` asks, on the main thread.
    static func of(_ i: Item) -> MPMediaItemAnimatedArtwork {
        let id = "2-\(i.imageId ?? "")-\(i.tag ?? "")" // The number goes up when the picture is composed differently.
        if let last, last.0 == id { return last.1 }
        let art = MPMediaItemAnimatedArtwork(artworkID: id, previewImageRequestHandler: { @Sendable _ in await tall(i) }, videoAssetFileURLRequestHandler: { @Sendable _ in await video(i, id) })
        last = (id, art); return art
    }

    private nonisolated static func tall(_ i: Item) async -> UIImage? {
        guard let cover = await Covers.load(i, 1000), cover.size.width > 0, cover.size.height > 0 else { return nil }
        let w = 1080.0, h = 1440.0, format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        // The cover shrunk to one dot is its average colour.
        var dot = [UInt8](repeating: 0, count: 4)
        dot.withUnsafeMutableBytes { b in
            guard let c = CGContext(data: b.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let g = cover.cgImage else { return }
            c.draw(g, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let colour = UIColor(red: Double(dot[0]) / 400, green: Double(dot[1]) / 400, blue: Double(dot[2]) / 400, alpha: 1) // darker, for the controls over it
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { r in
            colour.setFill(); r.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let c = r.cgContext, y = (h - w) / 2, k = max(w / cover.size.width, w / cover.size.height), size = CGSize(width: cover.size.width * k, height: cover.size.height * k)
            let place = CGRect(x: (w - size.width) / 2, y: y + (w - size.height) / 2, width: size.width, height: size.height)
            // The cover, then its mirror image above and below.
            for (band, axis) in [(CGRect(x: 0, y: y, width: w, height: w), nil), (CGRect(x: 0, y: 0, width: w, height: y), y), (CGRect(x: 0, y: y + w, width: w, height: y), y + w)] as [(CGRect, Double?)] {
                c.saveGState(); c.clip(to: band)
                if let axis { c.translateBy(x: 0, y: 2 * axis); c.scaleBy(x: 1, y: -1) }
                cover.draw(in: place); c.restoreGState()
            }
            let fade = CGGradient(colorsSpace: nil, colors: [colour.withAlphaComponent(0).cgColor, colour.cgColor] as CFArray, locations: [0, 1])!
            c.drawLinearGradient(fade, start: CGPoint(x: 0, y: y + w * 0.93), end: CGPoint(x: 0, y: h), options: .drawsAfterEndLocation)
        }
    }

    /// Two seconds of the same picture. The last few stay on the phone; each is small.
    private nonisolated static func video(_ i: Item, _ id: String) async -> URL? {
        let files = FileManager.default, folder = URL.cachesDirectory.appending(path: "lockart"), file = folder.appending(path: "\(id).mp4")
        if files.fileExists(atPath: file.path) { return file }
        guard let picture = await tall(i)?.cgImage else { return nil }
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        let part = folder.appending(path: "\(UUID().uuidString).part.mp4")
        guard await write(picture, to: part) else { try? files.removeItem(at: part); return nil }
        try? files.moveItem(at: part, to: file) // Fails only if another request made it first.
        try? files.removeItem(at: part)
        let age = { (u: URL) in (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }
        let all = (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for old in all.filter({ !$0.lastPathComponent.hasSuffix(".part.mp4") }).sorted(by: { age($0) > age($1) }).dropFirst(8) { try? files.removeItem(at: old) }
        return files.fileExists(atPath: file.path) ? file : nil
    }

    private nonisolated static func write(_ picture: CGImage, to url: URL) async -> Bool {
        let w = picture.width, h = picture.height
        guard let out = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return false }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h])
        let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
        out.add(input)
        guard out.startWriting() else { return false }
        out.startSession(atSourceTime: .zero)
        var made: CVPixelBuffer?
        guard let pool = frames.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let buffer = made else { out.cancelWriting(); return false }
        CVPixelBufferLockBaseAddress(buffer, [])
        let c = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)
        c?.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        guard c != nil else { out.cancelWriting(); return false }
        for second in 0...1 {
            while !input.isReadyForMoreMediaData, out.status == .writing { try? await Task.sleep(for: .milliseconds(10)) }
            guard frames.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(second), timescale: 1)) else { out.cancelWriting(); return false }
        }
        input.markAsFinished(); out.endSession(atSourceTime: CMTime(value: 2, timescale: 1))
        await out.finishWriting()
        return out.status == .completed
    }
}
#endif
