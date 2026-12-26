import AVFoundation
import CoreVideo
import Metal
import VideoToolbox

/// Writes frames and music to a file.
nonisolated final class Movie: @unchecked Sendable {
    let width: Int, height: Int
    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let audio: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let cache: CVMetalTextureCache
    private let pixels: MTLPixelFormat
    private let score: Score
    private let format: CMAudioFormatDescription
    private let fps: Int
    private var sounded = 0
    private var isSoundDone = false

    /// HEVC keeps 10 bits per channel, H.264 keeps 8. `bitrate` is in megabits per second.
    init(url: URL, height: Int, codec: AVVideoCodecType, bitrate: Double, fps: Int, title: String, score: Score, device: MTLDevice) throws {
        let isDeep = codec == .hevc
        width = height * 16 / 9
        self.height = height
        self.score = score
        self.fps = fps
        pixels = isDeep ? .bgr10a2Unorm : .bgra8Unorm
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        writer = try AVAssetWriter(url: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let name = AVMutableMetadataItem()
        name.identifier = .commonIdentifierTitle
        name.value = title as NSString
        writer.metadata = [name]

        let compression: [String: Any] = [
            AVVideoAverageBitRateKey: Int(bitrate * 1_000_000), AVVideoExpectedSourceFrameRateKey: fps, AVVideoMaxKeyFrameIntervalKey: fps * 2,
            AVVideoProfileLevelKey: isDeep ? kVTProfileLevel_HEVC_Main10_AutoLevel as String : AVVideoProfileLevelH264HighAutoLevel,
        ]
        video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: codec, AVVideoWidthKey: width, AVVideoHeightKey: height, AVVideoCompressionPropertiesKey: compression,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ])
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: isDeep ? kCVPixelFormatType_ARGB2101010LEPacked : kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferMetalCompatibilityKey as String: true, kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
        ])
        audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: Score.rate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000,
        ])
        writer.add(video)
        writer.add(audio)

        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        var description = AudioStreamBasicDescription(
            mSampleRate: Score.rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 8, mFramesPerPacket: 1, mBytesPerFrame: 8, mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
        var format: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
        guard let cache, let format else { throw FilmError("no movie writer") }
        self.cache = cache
        self.format = format
        guard writer.startWriting() else { throw writer.error ?? FilmError("can't write \(url.lastPathComponent)") }
        writer.startSession(atSourceTime: .zero)
    }

    func append(frame: Int, draw: (MTLTexture) throws -> Void) throws {
        guard let pool = adaptor.pixelBufferPool else { throw writer.error ?? FilmError("no buffers") }
        var buffer: CVPixelBuffer?, texture: CVMetalTexture?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        guard let buffer else { throw FilmError("no buffer") }
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, buffer, nil, pixels, width, height, 0, &texture)
        guard let texture, let target = CVMetalTextureGetTexture(texture) else { throw FilmError("no texture") }
        try draw(target)
        // Sound and pictures never wait for each other: the file interleaves them.
        try sound(until: Double(frame + fps) / Double(fps))
        while !video.isReadyForMoreMediaData {
            guard writer.status == .writing else { throw writer.error ?? FilmError("writing stopped") }
            try sound(until: .infinity)
            usleep(400)
        }
        guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps))) else { throw writer.error ?? FilmError("frame refused") }
    }

    /// Hands over sound as long as the file takes it, without blocking.
    private func sound(until time: Double) throws {
        let goal = Int(min(Double(score.left.count), time * Score.rate)), chunk = 4800
        while !isSoundDone, sounded < goal, audio.isReadyForMoreMediaData {
            let length = min(chunk, score.left.count - sounded)
            var samples = [Float](repeating: 0, count: length * 2)
            for index in 0..<length {
                samples[index * 2] = score.left[sounded + index]
                samples[index * 2 + 1] = score.right[sounded + index]
            }
            var block: CMBlockBuffer?, sample: CMSampleBuffer?
            CMBlockBufferCreateWithMemoryBlock(
                allocator: nil, memoryBlock: nil, blockLength: length * 8, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: length * 8, flags: 0, blockBufferOut: &block)
            guard let block else { throw FilmError("no audio") }
            CMBlockBufferReplaceDataBytes(with: samples, blockBuffer: block, offsetIntoDestination: 0, dataLength: length * 8)
            CMAudioSampleBufferCreateReadyWithPacketDescriptions(
                allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: length,
                presentationTimeStamp: CMTime(value: CMTimeValue(sounded), timescale: CMTimeScale(Score.rate)), packetDescriptions: nil, sampleBufferOut: &sample)
            guard let sample, audio.append(sample) else { throw writer.error ?? FilmError("audio refused") }
            sounded += length
            // Declared finished at once: otherwise the file holds the last pictures back, waiting for more sound.
            if sounded == score.left.count {
                audio.markAsFinished()
                isSoundDone = true
            }
        }
    }

    func finish() throws {
        video.markAsFinished()
        while !isSoundDone {
            guard writer.status == .writing else { throw writer.error ?? FilmError("audio stopped") }
            try sound(until: .infinity)
            usleep(400)
        }
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        guard writer.status == .completed else { throw writer.error ?? FilmError("the file didn't close") }
    }
}
