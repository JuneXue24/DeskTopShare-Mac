import Foundation
import Network
import CoreGraphics
import Darwin

final class DeskReceiver {
    private let queue = DispatchQueue(label: "net.lan.screen.receiver", qos: .userInitiated)
    private var connection: NWConnection?
    private var stream = PacketStream()
    private var canvas = ScreenCanvas()
    private var timeout: DispatchSourceTimer?
    private var receivedAt = Date()
    private var startedAt = Date()
    private var lastPublish = Date.distantPast
    private var hasImage = false
    private var connected = false
    private var userName = ""
    private var password = ""
    private var generation = UUID()
    var onStatus: ((String, Bool) -> Void)?
    var onFrame: ((CGImage) -> Void)?
    var onPasswordRequired: (() -> Void)?

    func connect(host: String, port: UInt16, name: String, password: String) {
        queue.async { [self] in
            self.stop()
            self.stream = PacketStream(); self.canvas = ScreenCanvas()
            self.hasImage = false; self.connected = false; self.dirty = false
            self.userName = name; self.password = password
            self.startedAt = Date(); self.receivedAt = Date(); self.lastPublish = .distantPast
            let token = self.generation
            let c = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
            self.connection = c
            self.status("正在连接 \(host):\(port)…", active: true)
            c.stateUpdateHandler = { [weak self] state in
                guard let self, token == self.generation else { return }
                switch state {
                case .ready:
                    self.connected = true
                    self.send(0xa1, Data((name + (password.isEmpty ? "" : "\u{01}" + password)).utf8))
                    self.send(0xa8, Data("2822".utf8))
                    self.status("已连接，等待共享画面…", active: true)
                    self.receive(c, token: token)
                case .failed(let error): self.fail("连接失败：\(error.localizedDescription)")
                case .waiting(let error): self.status("等待网络：\(error.localizedDescription)", active: true)
                default: break
                }
            }
            c.start(queue: self.queue)
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + 1, repeating: 0.1)
            timer.setEventHandler { [weak self] in
                guard let self, token == self.generation else { return }
                self.publish()
                if !self.connected && Date().timeIntervalSince(self.startedAt) > 10 {
                    self.fail("连接超时。请确认 IP 正确、共享已启动，并允许 Windows 防火墙通过。")
                } else if Date().timeIntervalSince(self.receivedAt) > 20 {
                    self.fail("共享端长时间没有响应，请确认对方仍在共享后重新连接。")
                } else if !self.hasImage && Date().timeIntervalSince(self.startedAt) > 15 {
                    self.fail("已连接，但未收到画面。请确认对方已点击“启动桌面共享”。")
                }
            }
            self.timeout = timer; timer.resume()
        }
    }

    func disconnect() { queue.async { self.stop(); self.status("已断开连接", active: false) } }
    private func stop() {
        generation = UUID()
        timeout?.cancel(); timeout = nil
        connection?.stateUpdateHandler = nil; connection?.cancel(); connection = nil
    }
    private func status(_ text: String, active: Bool) {
        DispatchQueue.main.async { [weak self] in self?.onStatus?(text, active) }
    }
    private func fail(_ text: String) { stop(); status(text, active: false) }
    private func send(_ command: UInt8, _ data: Data) {
        // Outbound allowlist: identity, initial frame request, heartbeat, version only.
        guard [UInt8(0xa1), 0xa2, 0xa4, 0xa8].contains(command) else { return }
        let token = generation
        connection?.send(content: DeskPacket(command: command, payload: data).encoded(), completion: .contentProcessed { [weak self] error in
            guard let self, self.generation == token, let error else { return }
            self.fail("发送失败：\(error.localizedDescription)")
        })
    }
    private func receive(_ c: NWConnection, token: UUID) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { [weak self] data, _, ended, error in
            guard let self, self.generation == token else { return }
            if let data, !data.isEmpty {
                self.receivedAt = Date()
                do {
                    // Separate parsing from handling to avoid overlapping mutable access.
                    var packets: [DeskPacket] = []
                    try self.stream.append(data) { packets.append($0) }
                    for packet in packets {
                        guard token == self.generation else { return }
                        try self.handle(packet)
                    }
                    self.publish()
                } catch { self.fail(error.localizedDescription); return }
            }
            guard token == self.generation else { return }
            if let error { self.fail("连接中断：\(error.localizedDescription)"); return }
            if ended { self.fail("对方已结束共享或关闭连接。"); return }
            self.receive(c, token: token)
        }
    }
    private var dirty = false
    private func handle(_ packet: DeskPacket) throws {
        switch packet.command {
        case 0x11:
            try canvas.resize(packet.payload)
            send(0xa2, Data("A2".utf8))
        case 0x15:
            send(0xa4, packet.payload)
        case 0x17:
            stop(); status("共享端需要查看密码。输入密码后重新连接。", active: false)
            DispatchQueue.main.async { [weak self] in self?.onPasswordRequired?() }
        case 0x18:
            fail("查看密码错误，请重新输入。")
            DispatchQueue.main.async { [weak self] in self?.onPasswordRequired?() }
        default:
            if try canvas.apply(packet) {
                dirty = true
                if !hasImage {
                    hasImage = true
                    status("正在观看 · \(canvas.width) × \(canvas.height) · 仅查看", active: true)
                }
            }
        }
    }
    private func publish() {
        guard dirty, Date().timeIntervalSince(lastPublish) >= 1.0 / 20.0, let image = canvas.image() else { return }
        dirty = false; lastPublish = Date()
        DispatchQueue.main.async { [weak self] in self?.onFrame?(image) }
    }
}

struct SharedHost { let ip: String; let name: String }

final class Discovery {
    private let queue = DispatchQueue(label: "net.lan.screen.discovery")
    private var source: DispatchSourceRead?
    var onHost: ((SharedHost) -> Void)?
    var onError: ((String) -> Void)?

    func search() {
        queue.async { [self] in
            if self.source == nil {
                let fd = socket(AF_INET, SOCK_DGRAM, 0)
                guard fd >= 0 else { self.report("无法创建局域网搜索连接。"); return }
                var yes: Int32 = 1
                setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout.size(ofValue: yes)))
                setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout.size(ofValue: yes)))
                var address = sockaddr_in()
                address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                address.sin_family = sa_family_t(AF_INET); address.sin_port = UInt16(8990).bigEndian
                let result = withUnsafePointer(to: &address) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
                }
                guard result == 0 else { close(fd); self.report("搜索端口 8990 被占用。可直接输入 IP 连接。"); return }
                _ = fcntl(fd, F_SETFL, O_NONBLOCK)
                let read = DispatchSource.makeReadSource(fileDescriptor: fd, queue: self.queue)
                read.setEventHandler { [weak self] in self?.read(fd) }
                read.setCancelHandler { close(fd) }
                self.source = read; read.resume()
            }
            guard let handle = self.source?.handle else { return }
            let fd = Int32(handle)
            var addresses = Set<UInt32>([INADDR_BROADCAST])
            var interfaces: UnsafeMutablePointer<ifaddrs>?
            if getifaddrs(&interfaces) == 0 {
                var item = interfaces
                while let current = item {
                    let info = current.pointee
                    if let addr = info.ifa_addr, addr.pointee.sa_family == AF_INET,
                       let mask = info.ifa_netmask, info.ifa_flags & UInt32(IFF_UP) != 0,
                       info.ifa_flags & UInt32(IFF_LOOPBACK) == 0 {
                        let ip = UnsafeRawPointer(addr).assumingMemoryBound(to: sockaddr_in.self).pointee.sin_addr.s_addr
                        let bits = UnsafeRawPointer(mask).assumingMemoryBound(to: sockaddr_in.self).pointee.sin_addr.s_addr
                        addresses.insert(ip | ~bits)
                    }
                    item = info.ifa_next
                }
                freeifaddrs(interfaces)
            }
            for ip in addresses {
                var dest = sockaddr_in()
                dest.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); dest.sin_family = sa_family_t(AF_INET)
                dest.sin_port = UInt16(8990).bigEndian; dest.sin_addr.s_addr = ip
                var byte: UInt8 = 1
                withUnsafePointer(to: &dest) { ptr in
                    ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        _ = sendto(fd, &byte, 1, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
        }
    }
    private func read(_ fd: Int32) {
        while true {
            var buffer = [UInt8](repeating: 0, count: 2048)
            var addr = sockaddr_in(); var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = withUnsafeMutablePointer(to: &addr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, &buffer, buffer.count, 0, $0, &length) }
            }
            guard count > 0 else { return }
            guard count > 1, buffer[0] == 2, (count - 1) % 2 == 0 else { continue }
            var ipAddress = addr.sin_addr
            var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &ipAddress, &text, socklen_t(INET_ADDRSTRLEN)) != nil else { continue }
            let ip = String(cString: text)
            let name = String(data: Data(buffer[1..<count]), encoding: .utf16LittleEndian) ?? ip
            DispatchQueue.main.async { [weak self] in self?.onHost?(SharedHost(ip: ip, name: String(name.prefix(120)))) }
        }
    }
    private func report(_ text: String) { DispatchQueue.main.async { [weak self] in self?.onError?(text) } }
    deinit { source?.cancel() }
}
