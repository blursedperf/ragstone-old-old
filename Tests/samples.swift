import AVFoundation
import AppKit

// Makes small PDF, audio and video files for the tests.
enum Samples {
    static func pdf(_ url: URL, pages: Int = 2) {
        var box = CGRect(x: 0, y: 0, width: 400, height: 500)
        let c = CGContext(url as CFURL, mediaBox: &box, nil)!
        for n in 1...pages {
            c.beginPDFPage(nil)
            c.textMatrix = .identity
            c.textPosition = CGPoint(x: 40, y: 400)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "Page \(n) says hello garden",
                attributes: [.font: NSFont.systemFont(ofSize: 20)])), c)
            c.endPDFPage()
        }
        c.closePDF()
    }

    static func wav(_ url: URL) throws {
        let rate = 8_000, count = 8_000
        var d = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d += "RIFF".utf8; put(UInt32(36 + count * 2)); d += "WAVEfmt ".utf8
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        d += "data".utf8; put(UInt32(count * 2))
        for i in 0..<count { put(Int16(sin(Double(i) / 6) * 3_000)) }
        try d.write(to: url)
    }

    static func video(_ url: URL) throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 180])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 180])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for n in 0..<20 {
            while !input.isReadyForMoreMediaData { usleep(2_000) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            CVPixelBufferLockBaseAddress(buffer!, [])
            memset(CVPixelBufferGetBaseAddress(buffer!), Int32(n * 10), CVPixelBufferGetDataSize(buffer!))
            CVPixelBufferUnlockBaseAddress(buffer!, [])
            adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: 10))
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        if let error = writer.error { throw error }
    }
}
