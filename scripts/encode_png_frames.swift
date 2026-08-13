import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import ImageIO

enum EncodeError: Error {
    case badArguments
    case noFrames
    case unreadableFrame(String)
    case pixelBufferCreation
    case contextCreation
    case appendFailed
    case writerFailed(String)
}

guard CommandLine.arguments.count == 5 else { throw EncodeError.badArguments }

let frameDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let outputURL = URL(fileURLWithPath: CommandLine.arguments[2])
guard let fps = Int32(CommandLine.arguments[3]), let bitrate = Int(CommandLine.arguments[4]) else {
    throw EncodeError.badArguments
}

let frames = try FileManager.default.contentsOfDirectory(
    at: frameDirectory,
    includingPropertiesForKeys: nil
).filter { $0.pathExtension.lowercased() == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }

guard let firstURL = frames.first,
      let firstSource = CGImageSourceCreateWithURL(firstURL as CFURL, nil),
      let firstImage = CGImageSourceCreateImageAtIndex(firstSource, 0, nil) else {
    throw EncodeError.noFrames
}

try? FileManager.default.removeItem(at: outputURL)
let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
let settings: [String: Any] = [
    AVVideoCodecKey: AVVideoCodecType.h264,
    AVVideoWidthKey: firstImage.width,
    AVVideoHeightKey: firstImage.height,
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate]
]
let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
input.expectsMediaDataInRealTime = false
let adaptor = AVAssetWriterInputPixelBufferAdaptor(
    assetWriterInput: input,
    sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: firstImage.width,
        kCVPixelBufferHeightKey as String: firstImage.height
    ]
)
guard writer.canAdd(input) else { throw EncodeError.writerFailed("Cannot add video input") }
writer.add(input)
guard writer.startWriting() else { throw EncodeError.writerFailed(writer.error?.localizedDescription ?? "startWriting failed") }
writer.startSession(atSourceTime: .zero)

func pixelBuffer(from image: CGImage) throws -> CVPixelBuffer {
    var optionalBuffer: CVPixelBuffer?
    let attributes = [
        kCVPixelBufferCGImageCompatibilityKey: true,
        kCVPixelBufferCGBitmapContextCompatibilityKey: true
    ] as CFDictionary
    let status = CVPixelBufferCreate(
        kCFAllocatorDefault,
        image.width,
        image.height,
        kCVPixelFormatType_32BGRA,
        attributes,
        &optionalBuffer
    )
    guard status == kCVReturnSuccess, let buffer = optionalBuffer else { throw EncodeError.pixelBufferCreation }
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    guard let context = CGContext(
        data: CVPixelBufferGetBaseAddress(buffer),
        width: image.width,
        height: image.height,
        bitsPerComponent: 8,
        bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    ) else { throw EncodeError.contextCreation }
    context.translateBy(x: 0, y: CGFloat(image.height))
    context.scaleBy(x: 1, y: -1)
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return buffer
}

for (index, url) in frames.enumerated() {
    while !input.isReadyForMoreMediaData { usleep(1_000) }
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw EncodeError.unreadableFrame(url.path)
    }
    let buffer = try pixelBuffer(from: image)
    let time = CMTime(value: CMTimeValue(index), timescale: fps)
    guard adaptor.append(buffer, withPresentationTime: time) else { throw EncodeError.appendFailed }
}

input.markAsFinished()
await writer.finishWriting()
guard writer.status == .completed else {
    throw EncodeError.writerFailed(writer.error?.localizedDescription ?? "finishWriting failed")
}
print(outputURL.path)
