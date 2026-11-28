import Foundation
import CoreGraphics
import ImageIO

struct DeskPacket {
    let command: UInt8
    let payload: Data
    static let maximum = 32 * 1024 * 1024

    func encoded() -> Data {
        var body = Data()
        var length = UInt64(payload.count + 3).littleEndian
        withUnsafeBytes(of: &length) { body.append(contentsOf: $0) }
        body.append(command)
        body.append(payload)
        let sum = body.reduce(UInt16(0)) { $0 &+ UInt16($1) }
        return Data([0x14, 0xaa]) + body + Data([UInt8(sum >> 8), UInt8(sum & 255)])
    }
}

enum DeskError: LocalizedError {
    case invalid(String)
    var errorDescription: String? {
        switch self { case .invalid(let message): return message }
    }
}

struct PacketStream {
    private var bytes = Data()
    private var cursor = 0
    mutating func append(_ data: Data, consume: (DeskPacket) throws -> Void) throws {
        bytes.append(data)
        while bytes.count - cursor >= 10 {
            guard bytes[cursor] == 0x14, bytes[cursor + 1] == 0xaa else {
                throw DeskError.invalid("收到的不是 DeskTopShare 数据，请检查 IP 和端口。")
            }
            var length: UInt64 = 0
            for i in 0..<8 { length |= UInt64(bytes[cursor + 2 + i]) << (i * 8) }
            guard length >= 3, length <= DeskPacket.maximum else {
                throw DeskError.invalid("共享端发送了无效的数据长度。")
            }
            let end = cursor + 10 + Int(length)
            guard end <= bytes.count else { break }
            var sum: UInt16 = 0
            for i in (cursor + 2)..<(end - 2) { sum = sum &+ UInt16(bytes[i]) }
            let expected = UInt16(bytes[end - 2]) << 8 | UInt16(bytes[end - 1])
            guard sum == expected else { throw DeskError.invalid("共享数据校验失败，请重新连接。") }
            let packet = DeskPacket(command: bytes[cursor + 10], payload: bytes.subdata(in: (cursor + 11)..<(end - 2)))
            cursor = end
            try consume(packet)
        }
        if cursor > 0 {
            bytes = bytes.subdata(in: cursor..<bytes.count)
            cursor = 0
        }
        guard bytes.count <= DeskPacket.maximum + 10 else { throw DeskError.invalid("共享数据超过大小限制。") }
    }
}

final class ScreenCanvas {
    private(set) var width = 0
    private(set) var height = 0
    var tileWidth = 150
    var tileHeight = 150
    private var context: CGContext?
    private(set) var revision = 0

    static func dimensions(_ data: Data) throws -> (Int, Int) {
        let parts = String(decoding: data, as: UTF8.self).split(separator: ";", omittingEmptySubsequences: true)
        guard parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]),
              w > 0, h > 0, w <= 16384, h <= 16384, w * h <= 40_000_000 else {
            throw DeskError.invalid("共享端发送了无效的屏幕尺寸。")
        }
        return (w, h)
    }

    func resize(_ data: Data) throws {
        let (w, h) = try Self.dimensions(data)
        // The Windows server sends duplicate dimensions during its handshake.
        if width == w && height == h && context != nil { return }
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw DeskError.invalid("无法创建屏幕画布。")
        }
        width = w; height = h; context = c
        c.setFillColor(CGColor(gray: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
    }

    private func decode(_ data: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw DeskError.invalid("无法识别共享图片。")
        }
        // Validate dimensions before the decoder allocates the image.
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int,
              w > 0, h > 0, w <= 16384, h <= 16384, w * h <= 40_000_000,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw DeskError.invalid("共享图片无效或尺寸过大。")
        }
        return image
    }

    private func draw(_ image: CGImage, x: Int, y: Int, w: Int, h: Int) throws {
        guard let context else { throw DeskError.invalid("尚未收到屏幕尺寸。") }
        guard x >= 0, y >= 0, x < width, y < height, w > 0, h > 0 else {
            throw DeskError.invalid("共享图片的位置无效。")
        }
        // Windows coordinates start at the top left; Quartz starts at the bottom left.
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: x, y: height - y - h, width: w, height: h))
        revision += 1
    }

    func apply(_ packet: DeskPacket) throws -> Bool {
        let p = packet.payload
        switch packet.command {
        case 0x20:
            (tileWidth, tileHeight) = try Self.dimensions(p)
            return false
        case 0x12:
            try draw(decode(p), x: 0, y: 0, w: width, h: height)
        case 0x13:
            guard p.count > 2 else { throw DeskError.invalid("分块图片不完整。") }
            try draw(decode(p.subdata(in: 2..<p.count)), x: Int(p[0]) * tileWidth,
                     y: Int(p[1]) * tileHeight, w: tileWidth, h: tileHeight)
        case 0x21, 0x22:
            guard let countByte = p.first else { throw DeskError.invalid("分块图片不完整。") }
            let n = Int(countByte)
            guard n > 0, n % 2 == 0, p.count > n + 1 else { throw DeskError.invalid("分块坐标无效。") }
            let content = p.subdata(in: (n + 1)..<p.count)
            var images: [CGImage] = []
            if packet.command == 0x21 {
                images = Array(repeating: try decode(content), count: n / 2)
            } else {
                let marker = Data([222, 1, 221, 2, 220, 3])
                var start = 0
                // Use exactly the declared number of images; do not split the final image again.
                for _ in 0..<(n / 2 - 1) {
                    guard let r = content.range(of: marker, in: start..<content.count) else {
                        throw DeskError.invalid("合并图片不完整。")
                    }
                    images.append(try decode(content.subdata(in: start..<r.lowerBound)))
                    start = r.upperBound
                }
                images.append(try decode(content.subdata(in: start..<content.count)))
            }
            for i in 0..<(n / 2) {
                try draw(images[i], x: Int(p[1 + i * 2]) * tileWidth,
                         y: Int(p[2 + i * 2]) * tileHeight, w: tileWidth, h: tileHeight)
            }
        default: return false
        }
        return true
    }

    func image() -> CGImage? { context?.makeImage() }
}
