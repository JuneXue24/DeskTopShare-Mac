import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

var checks = 0
func check(_ value: @autoclosure () -> Bool, _ message: String) {
    precondition(value(), message); checks += 1
}
func rejects(_ label: String, _ block: () throws -> Void) {
    do { try block(); fatalError("Did not reject: \(label)") } catch { checks += 1 }
}
func png(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, w: Int = 2, h: Int = 2) -> Data {
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.setFillColor(CGColor(red: r, green: g, blue: b, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, c.makeImage()!, nil); precondition(CGImageDestinationFinalize(dest))
    return data as Data
}
func pixel(_ image: CGImage, x: Int, y: Int) -> [UInt8] {
    // Draw into a known format; y is the top-left row in the bitmap's memory.
    let c = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                      bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let p = c.data!.assumingMemoryBound(to: UInt8.self) + (y * image.width + x) * 4
    return Array(UnsafeBufferPointer(start: p, count: 4))
}

// This fixed fixture is calculated independently of the Swift encoder.
let login = DeskPacket(command: 0xa1, payload: Data("Mac".utf8)).encoded()
check(login == Data([0x14,0xaa,6,0,0,0,0,0,0,0,0xa1,0x4d,0x61,0x63,0x01,0xb8]), "wire login fixture")
var stream = PacketStream(); var received: [DeskPacket] = []
for byte in login { try stream.append(Data([byte])) { received.append($0) } }
check(received.count == 1 && received[0].command == 0xa1 && received[0].payload == Data("Mac".utf8), "byte fragmentation")
try stream.append(login + login) { received.append($0) }
check(received.count == 3, "coalesced packets")
var damaged = login; damaged[14] ^= 1
rejects("checksum") { var s = PacketStream(); try s.append(damaged) { _ in } }
rejects("header") { var s = PacketStream(); try s.append(Data(repeating: 0, count: 10)) { _ in } }
rejects("oversized length") { var s = PacketStream(); try s.append(Data([0x14,0xaa,0xff,0xff,0xff,0x7f,0,0,0,0])) { _ in } }
rejects("short length") { var s = PacketStream(); try s.append(Data([0x14,0xaa,2,0,0,0,0,0,0,0])) { _ in } }

let canvas = ScreenCanvas()
try canvas.resize(Data("4;4".utf8))
_ = try canvas.apply(DeskPacket(command: 0x20, payload: Data("2;2".utf8)))
_ = try canvas.apply(DeskPacket(command: 0x12, payload: png(1,0,0,w:4,h:4)))
check(pixel(canvas.image()!, x: 0, y: 0)[0] == 255, "full image")
_ = try canvas.apply(DeskPacket(command: 0x13, payload: Data([1,0]) + png(0,1,0)))
check(pixel(canvas.image()!, x: 3, y: 0)[1] > 240 && pixel(canvas.image()!, x: 3, y: 0)[0] < 30, "top-right tile")
check(pixel(canvas.image()!, x: 3, y: 3)[0] == 255, "tile preserves lower image")
_ = try canvas.apply(DeskPacket(command: 0x21, payload: Data([4,0,0,1,1]) + png(0,0,1)))
check(pixel(canvas.image()!, x: 0, y: 0)[2] == 255 && pixel(canvas.image()!, x: 3, y: 3)[2] == 255, "repeated tiles")
_ = try canvas.apply(DeskPacket(command: 0x22, payload: Data([4,0,1,1,0]) + png(1,1,0) + Data([222,1,221,2,220,3]) + png(0,1,1)))
check(pixel(canvas.image()!, x: 0, y: 3)[0] == 255 && pixel(canvas.image()!, x: 3, y: 0)[2] == 255, "distinct combined tiles")
try canvas.resize(Data("4;4".utf8))
check(pixel(canvas.image()!, x: 0, y: 3)[0] == 255, "duplicate dimensions preserve frame")
rejects("invalid dimensions") { try canvas.resize(Data("999999;999999".utf8)) }
rejects("malformed tile") { _ = try canvas.apply(DeskPacket(command: 0x21, payload: Data([3,0,0,1,2]))) }
rejects("invalid image") { _ = try canvas.apply(DeskPacket(command: 0x12, payload: Data([0,1,2]))) }
rejects("out-of-bounds coordinates") { _ = try canvas.apply(DeskPacket(command: 0x13, payload: Data([255,255]) + png(1,0,0))) }
rejects("missing combined images") { _ = try canvas.apply(DeskPacket(command: 0x22, payload: Data([4,0,0,1,1]) + png(1,0,0))) }
print("PASS: \(checks) protocol, framing, image composition and malformed-data checks")
