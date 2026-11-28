import AppKit
import Foundation

private enum Palette {
    static let ink = NSColor(calibratedRed: 0.12, green: 0.19, blue: 0.23, alpha: 1)
    static let muted = NSColor(calibratedRed: 0.46, green: 0.53, blue: 0.56, alpha: 1)
    static let teal = NSColor(calibratedRed: 0.04, green: 0.57, blue: 0.51, alpha: 1)
    static let mist = NSColor(calibratedRed: 0.95, green: 0.97, blue: 0.97, alpha: 1)
    static let line = NSColor(calibratedRed: 0.85, green: 0.90, blue: 0.90, alpha: 1)
}

private func label(_ text: String, size: CGFloat = 12, weight: NSFont.Weight = .regular, color: NSColor = Palette.ink) -> NSTextField {
    let view = NSTextField(labelWithString: text)
    view.font = .systemFont(ofSize: size, weight: weight); view.textColor = color
    view.lineBreakMode = .byTruncatingTail
    return view
}

private func edges(_ child: NSView, to parent: NSView, inset: CGFloat = 0) {
    child.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
        child.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: inset),
        child.trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -inset),
        child.topAnchor.constraint(equalTo: parent.topAnchor, constant: inset),
        child.bottomAnchor.constraint(equalTo: parent.bottomAnchor, constant: -inset)
    ])
}

private func vertical(_ views: [NSView], spacing: CGFloat = 10) -> NSStackView {
    let stack = NSStackView(views: views); stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = spacing
    for view in views { view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
    return stack
}

private final class Surface: NSView {
    init(color: NSColor, radius: CGFloat = 0, border: NSColor? = nil) {
        super.init(frame: .zero); wantsLayer = true
        layer?.backgroundColor = color.cgColor; layer?.cornerRadius = radius
        if let border { layer?.borderColor = border.cgColor; layer?.borderWidth = 1 }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:)") }
}

private final class AccentButton: NSButton {
    var connected = false { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        let fill = connected ? NSColor(calibratedRed: 0.87, green: 0.94, blue: 0.93, alpha: 1) : Palette.teal
        (isHighlighted ? fill.blended(withFraction: 0.13, of: .black)! : fill).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10).fill()
        let textColor = connected ? Palette.teal : NSColor.white
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: textColor]
        let size = title.size(withAttributes: attrs)
        title.draw(at: NSPoint(x: (bounds.width - size.width) / 2 + 9, y: (bounds.height - size.height) / 2), withAttributes: attrs)
        let icon = NSImage(systemSymbolName: connected ? "stop.fill" : "play.fill", accessibilityDescription: nil)
        icon?.withSymbolConfiguration(.init(paletteColors: [textColor]))?.draw(in: NSRect(x: (bounds.width - size.width) / 2 - 13, y: (bounds.height - 11) / 2, width: 10, height: 11))
    }
}

private final class FlippedDocumentView: NSView {
    override var isFlipped: Bool { true }
}

private final class StatusDot: NSView {
    var color = Palette.muted { didSet { needsDisplay = true } }
    override var intrinsicContentSize: NSSize { NSSize(width: 7, height: 7) }
    override func draw(_ dirtyRect: NSRect) { color.setFill(); NSBezierPath(ovalIn: bounds.insetBy(dx: 0.5, dy: 0.5)).fill() }
}

final class ScreenView: NSView {
    var image: CGImage? { didSet { needsDisplay = true } }
    override var isOpaque: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let top = NSColor(calibratedRed: 0.065, green: 0.12, blue: 0.16, alpha: 1)
        let bottom = NSColor(calibratedRed: 0.035, green: 0.075, blue: 0.11, alpha: 1)
        NSGradient(starting: bottom, ending: top)?.draw(in: bounds, angle: 90)
        if let image, let context = NSGraphicsContext.current?.cgContext {
            let scale = min(bounds.width / CGFloat(image.width), bounds.height / CGFloat(image.height))
            let w = CGFloat(image.width) * scale, h = CGFloat(image.height) * scale
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h))
            return
        }
        let cx = bounds.midX, cy = bounds.midY + 38
        NSColor.white.withAlphaComponent(0.025).setStroke()
        let grid = NSBezierPath(); grid.lineWidth = 0.5
        for x in stride(from: CGFloat(0), through: bounds.width, by: 48) { grid.move(to: NSPoint(x: x, y: 0)); grid.line(to: NSPoint(x: x, y: bounds.height)) }
        for y in stride(from: CGFloat(0), through: bounds.height, by: 48) { grid.move(to: NSPoint(x: 0, y: y)); grid.line(to: NSPoint(x: bounds.width, y: y)) }
        grid.stroke()
        let glow = NSGradient(starting: NSColor(calibratedRed: 0.05, green: 0.45, blue: 0.40, alpha: 0.16), ending: .clear)
        glow?.draw(fromCenter: NSPoint(x: cx, y: cy + 10), radius: 0, toCenter: NSPoint(x: cx, y: cy + 10), radius: 220, options: [])
        NSColor(calibratedRed: 0.34, green: 0.64, blue: 0.65, alpha: 0.35).setStroke()
        let back = NSBezierPath(roundedRect: NSRect(x: cx - 41, y: cy + 4, width: 125, height: 82), xRadius: 11, yRadius: 11)
        back.lineWidth = 1.5; back.stroke()
        let frontRect = NSRect(x: cx - 88, y: cy - 23, width: 132, height: 88)
        NSColor(calibratedRed: 0.075, green: 0.17, blue: 0.20, alpha: 1).setFill()
        let front = NSBezierPath(roundedRect: frontRect, xRadius: 12, yRadius: 12); front.fill()
        NSColor(calibratedRed: 0.34, green: 0.86, blue: 0.74, alpha: 0.9).setStroke(); front.lineWidth = 2; front.stroke()
        let base = NSBezierPath(); base.lineWidth = 2; base.lineCapStyle = .round
        base.move(to: NSPoint(x: cx - 22, y: cy - 24)); base.line(to: NSPoint(x: cx - 22, y: cy - 38))
        base.move(to: NSPoint(x: cx - 44, y: cy - 39)); base.line(to: NSPoint(x: cx, y: cy - 39)); base.stroke()
        let symbol = NSImage(systemSymbolName: "arrow.down.left", accessibilityDescription: nil)
        symbol?.withSymbolConfiguration(.init(paletteColors: [NSColor(calibratedRed: 0.48, green: 0.93, blue: 0.80, alpha: 1)]))?.draw(in: NSRect(x: cx - 38, y: cy + 2, width: 31, height: 31))
        centered("准备好，连接屏幕", y: cy - 94, font: .systemFont(ofSize: 25, weight: .semibold), color: NSColor.white.withAlphaComponent(0.93))
        centered("选择局域网中的共享电脑，画面将在这里呈现", y: cy - 126, font: .systemFont(ofSize: 13), color: NSColor(calibratedRed: 0.53, green: 0.65, blue: 0.69, alpha: 1))
        centered("仅观看 · 无需屏幕录制权限", y: 30, font: .systemFont(ofSize: 11), color: NSColor(calibratedRed: 0.40, green: 0.53, blue: 0.57, alpha: 1))
    }
    private func centered(_ text: String, y: CGFloat, font: NSFont, color: NSColor) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: y), withAttributes: attrs)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private var window: NSWindow!
    private let receiver = DeskReceiver()
    private let discovery = Discovery()
    private let screen = ScreenView()
    private let host = NSTextField(string: UserDefaults.standard.string(forKey: "lastHost") ?? "")
    private let port = NSTextField(string: "8989")
    private let name = NSTextField(string: UserDefaults.standard.string(forKey: "viewerName") ?? "Mac 查看者")
    private let password = NSSecureTextField(string: "")
    private let status = NSTextField(wrappingLabelWithString: "输入 IP，或搜索同一局域网的共享电脑。")
    private let connectionTitle = label("等待连接", size: 12, weight: .medium)
    private let statusDot = StatusDot()
    private let connectButton = AccentButton(title: "连接观看", target: nil, action: nil)
    private let searchButton = NSButton(title: "搜索", target: nil, action: nil)
    private let table = NSTableView()
    private let sidebar = Surface(color: Palette.mist)
    private let sidebarButton = NSButton(title: "收起侧边栏", target: nil, action: nil)
    private let pinButton = NSButton(title: "窗口置顶", target: nil, action: nil)
    private let viewerTitle = label("屏幕预览", size: 13, weight: .semibold)
    private let emptyDiscovery = vertical([label("还没有发现共享电脑", size: 12, color: Palette.muted), label("点击搜索，或直接输入 IP", size: 11, color: Palette.muted)], spacing: 5)
    private var sidebarCollapsed = false
    private var hosts: [SharedHost] = []
    private var active = false
    private var searchTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.appearance = NSAppearance(named: .aqua)
        buildMenu()
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1220, height: 790), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "局域网屏幕查看"
        window.minSize = NSSize(width: 860, height: 640)
        window.titlebarAppearsTransparent = true; window.backgroundColor = Palette.mist
        window.delegate = self; window.collectionBehavior = [.fullScreenPrimary]
        let root = NSStackView(); root.orientation = .horizontal; root.spacing = 0; root.detachesHiddenViews = true
        window.contentView!.addSubview(root); edges(root, to: window.contentView!)
        buildSidebar()
        sidebar.widthAnchor.constraint(equalToConstant: 316).isActive = true
        sidebar.setContentHuggingPriority(.required, for: .horizontal)
        root.addArrangedSubview(sidebar)
        let right = NSStackView(); right.orientation = .vertical; right.spacing = 0
        let toolbar = buildToolbar(); right.addArrangedSubview(toolbar)
        let separator = Surface(color: Palette.line); separator.heightAnchor.constraint(equalToConstant: 1).isActive = true
        right.addArrangedSubview(separator); right.addArrangedSubview(screen)
        for view in [toolbar, separator, screen] { view.widthAnchor.constraint(equalTo: right.widthAnchor).isActive = true }
        root.addArrangedSubview(right)
        sidebar.heightAnchor.constraint(equalTo: root.heightAnchor).isActive = true
        right.heightAnchor.constraint(equalTo: root.heightAnchor).isActive = true
        connectCallbacks()
        window.center(); window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }

    private func buildSidebar() {
        let icon = NSImageView()
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "png"), let image = NSImage(contentsOf: url) { icon.image = image }
        else { icon.image = NSImage(systemSymbolName: "display.2", accessibilityDescription: "屏幕共享") }
        icon.imageScaling = .scaleProportionallyUpOrDown; icon.widthAnchor.constraint(equalToConstant: 44).isActive = true; icon.heightAnchor.constraint(equalToConstant: 44).isActive = true
        let brand = NSStackView(views: [icon, vertical([label("局域网屏幕查看", size: 17, weight: .semibold), label("DeskTopShare Viewer", size: 11, color: Palette.muted)], spacing: 4)])
        brand.spacing = 11; brand.alignment = .centerY
        let intro = label("连接共享电脑", size: 12, weight: .semibold, color: Palette.muted)
        let ipGroup = fieldGroup("IP 地址 / 主机名", host, placeholder: "192.168.1.20")
        let portGroup = fieldGroup("端口", port, placeholder: "8989")
        let address = NSStackView(views: [ipGroup, portGroup])
        address.alignment = .top; address.spacing = 10
        portGroup.widthAnchor.constraint(equalToConstant: 64).isActive = true
        ipGroup.widthAnchor.constraint(equalTo: address.widthAnchor, constant: -74).isActive = true
        host.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let form = vertical([address, fieldGroup("显示给对方的姓名", name, placeholder: "Mac 查看者"), fieldGroup("查看密码", password, placeholder: "如未设置，可留空"), connectButton], spacing: 13)
        connectButton.target = self; connectButton.action = #selector(toggleConnect); connectButton.keyEquivalent = "\r"
        connectButton.setButtonType(.momentaryPushIn); connectButton.isBordered = false
        connectButton.heightAnchor.constraint(equalToConstant: 40).isActive = true
        let formCard = Surface(color: .white, radius: 14, border: Palette.line.withAlphaComponent(0.65)); formCard.addSubview(form); edges(form, to: formCard, inset: 16)
        searchButton.target = self; searchButton.action = #selector(searchHosts); searchButton.bezelStyle = .inline
        searchButton.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil); searchButton.imagePosition = .imageLeading
        searchButton.contentTintColor = Palette.teal; searchButton.setAccessibilityLabel("搜索共享电脑")
        let discoveryHeader = NSStackView(views: [label("附近的共享", size: 12, weight: .semibold), NSView(), searchButton]); discoveryHeader.spacing = 8
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("host")); column.title = "发现的共享电脑"; column.width = 260
        table.addTableColumn(column); table.headerView = nil; table.rowHeight = 54; table.dataSource = self; table.delegate = self
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle; table.backgroundColor = .clear
        table.target = self; table.doubleAction = #selector(connectSelected); table.selectionHighlightStyle = .regular
        table.intercellSpacing = NSSize(width: 0, height: 3)
        let scroll = NSScrollView(); scroll.documentView = table; scroll.hasVerticalScroller = true; scroll.drawsBackground = false; scroll.borderType = .noBorder
        let discoveryBox = Surface(color: .white.withAlphaComponent(0.7), radius: 12, border: Palette.line.withAlphaComponent(0.6))
        discoveryBox.addSubview(scroll); edges(scroll, to: discoveryBox, inset: 6)
        discoveryBox.addSubview(emptyDiscovery); emptyDiscovery.translatesAutoresizingMaskIntoConstraints = false
        emptyDiscovery.alignment = .centerX
        NSLayoutConstraint.activate([emptyDiscovery.centerXAnchor.constraint(equalTo: discoveryBox.centerXAnchor), emptyDiscovery.centerYAnchor.constraint(equalTo: discoveryBox.centerYAnchor)])
        discoveryBox.heightAnchor.constraint(equalToConstant: 116).isActive = true
        let content = vertical([brand, spacer(7), intro, formCard, spacer(3), discoveryHeader, discoveryBox], spacing: 10)
        let contentScroll = NSScrollView(); contentScroll.drawsBackground = false; contentScroll.hasVerticalScroller = true; contentScroll.autohidesScrollers = true
        let document = FlippedDocumentView(); document.addSubview(content); content.translatesAutoresizingMaskIntoConstraints = false
        contentScroll.documentView = document
        sidebar.addSubview(contentScroll); contentScroll.translatesAutoresizingMaskIntoConstraints = false
        let footer = buildStatusFooter(); sidebar.addSubview(footer); footer.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            contentScroll.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 20), contentScroll.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor), contentScroll.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            contentScroll.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -12),
            footer.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 20), footer.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -20), footer.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -18),
            document.widthAnchor.constraint(equalTo: contentScroll.contentView.widthAnchor),
            content.topAnchor.constraint(equalTo: document.topAnchor), content.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 20), content.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -20), content.bottomAnchor.constraint(equalTo: document.bottomAnchor)
        ])
        // The document follows its content height; the scroll view protects controls on small windows.
        document.translatesAutoresizingMaskIntoConstraints = false
        document.heightAnchor.constraint(equalTo: content.heightAnchor).isActive = true
    }

    private func buildStatusFooter() -> NSView {
        let top = NSStackView(views: [statusDot, connectionTitle, NSView(), label("仅观看", size: 10, weight: .medium, color: Palette.teal)])
        top.alignment = .centerY; top.spacing = 7
        status.font = .systemFont(ofSize: 11); status.textColor = Palette.muted; status.maximumNumberOfLines = 3
        let stack = vertical([top, status], spacing: 6)
        return stack
    }

    private func buildToolbar() -> NSView {
        let bar = NSStackView(); bar.orientation = .horizontal; bar.spacing = 12; bar.alignment = .centerY
        bar.edgeInsets = NSEdgeInsets(top: 15, left: 20, bottom: 15, right: 20)
        sidebarButton.target = self; sidebarButton.action = #selector(toggleSidebar); styleToolbar(sidebarButton, symbol: "sidebar.left")
        sidebarButton.toolTip = "收起或展开连接设置，让屏幕画面获得更多空间"
        viewerTitle.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        pinButton.target = self; pinButton.action = #selector(toggleAlwaysOnTop); pinButton.setButtonType(.pushOnPushOff); styleToolbar(pinButton, symbol: "pin")
        pinButton.toolTip = "保持在其他普通窗口上方，再次点击取消"
        let full = NSButton(title: "全屏", target: self, action: #selector(fullScreen)); styleToolbar(full, symbol: "arrow.up.left.and.arrow.down.right"); full.setAccessibilityLabel("全屏观看")
        bar.addArrangedSubview(sidebarButton); bar.addArrangedSubview(viewerTitle); bar.addArrangedSubview(NSView()); bar.addArrangedSubview(pinButton); bar.addArrangedSubview(full)
        let background = Surface(color: NSColor(calibratedWhite: 0.99, alpha: 1)); background.addSubview(bar); edges(bar, to: background)
        return background
    }
    private func styleToolbar(_ button: NSButton, symbol: String) {
        button.bezelStyle = .rounded; button.controlSize = .regular
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil); button.imagePosition = .imageLeading
        button.font = .systemFont(ofSize: 11, weight: .medium); button.contentTintColor = Palette.ink
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
    }
    private func fieldGroup(_ title: String, _ field: NSTextField, placeholder: String) -> NSView {
        let caption = label(title, size: 11, weight: .medium, color: Palette.muted)
        field.placeholderString = placeholder; field.font = .systemFont(ofSize: 12)
        field.textColor = Palette.ink; field.bezelStyle = .roundedBezel; field.isBezeled = true
        field.focusRingType = .exterior; field.heightAnchor.constraint(equalToConstant: 30).isActive = true
        return vertical([caption, field], spacing: 6)
    }
    private func spacer(_ height: CGFloat) -> NSView { let v = NSView(); v.heightAnchor.constraint(equalToConstant: height).isActive = true; return v }

    private func connectCallbacks() {
        receiver.onStatus = { [weak self] text, active in
            guard let self else { return }
            self.active = active; self.status.stringValue = text; self.connectButton.title = active ? "断开连接" : "连接观看"; self.connectButton.connected = active
            self.connectionTitle.stringValue = text.contains("正在观看") ? "正在观看" : (active ? "正在连接" : "等待连接")
            self.statusDot.color = active ? Palette.teal : Palette.muted
            self.viewerTitle.stringValue = text.contains("正在观看") ? "共享画面" : "屏幕预览"
            for field in [self.host, self.port, self.name, self.password] { field.isEnabled = !active }
            if !active { self.screen.image = nil }
        }
        receiver.onFrame = { [weak self] image in self?.screen.image = image }
        receiver.onPasswordRequired = { [weak self] in guard let self else { return }; if self.sidebar.isHidden { self.sidebarCollapsed = false; self.setSidebarHidden(false) }; self.window.makeFirstResponder(self.password) }
        discovery.onHost = { [weak self] item in
            guard let self else { return }
            if let index = self.hosts.firstIndex(where: { $0.ip == item.ip }) { self.hosts[index] = item } else { self.hosts.append(item) }
            self.emptyDiscovery.isHidden = !self.hosts.isEmpty; self.table.reloadData()
        }
        discovery.onError = { [weak self] text in self?.status.stringValue = text }
    }
    private func buildMenu() {
        let menu = NSMenu(); let appItem = NSMenuItem(); menu.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        appMenu.addItem(withTitle: "退出局域网屏幕查看", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let editItem = NSMenuItem(); menu.addItem(editItem); let edit = NSMenu(title: "编辑"); editItem.submenu = edit
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = menu
    }
    @objc private func toggleConnect() {
        if active { receiver.disconnect(); return }
        let ip = host.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ip.isEmpty, !ip.contains("/"), !ip.contains("://"), !ip.contains("\u{01}"), let value = UInt16(port.stringValue.trimmingCharacters(in: .whitespaces)), value > 0 else {
            status.stringValue = "请输入有效的 IP 或主机名，以及 1–65535 范围内的端口。"; return
        }
        let user = name.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !user.isEmpty, !user.contains("\u{01}"), !password.stringValue.contains("\u{01}"), user.utf8.count <= 256, password.stringValue.utf8.count <= 1024 else {
            status.stringValue = "请填写有效的姓名和查看密码。"; return
        }
        UserDefaults.standard.set(ip, forKey: "lastHost"); UserDefaults.standard.set(user, forKey: "viewerName")
        screen.image = nil; receiver.connect(host: ip, port: value, name: user, password: password.stringValue)
    }
    @objc private func searchHosts() {
        hosts.removeAll(); table.reloadData(); emptyDiscovery.isHidden = false
        if !active { status.stringValue = "正在搜索局域网内的共享电脑…" }
        searchButton.title = "搜索中"; searchButton.isEnabled = false; discovery.search(); searchTimer?.invalidate()
        searchTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) { [weak self] _ in
            guard let self else { return }; self.searchButton.title = "搜索"; self.searchButton.isEnabled = true
            guard !self.active else { return }
            self.status.stringValue = self.hosts.isEmpty ? "未发现共享。可输入 IP，或确认对方已启动共享。" : "发现 \(self.hosts.count) 台共享电脑。双击即可连接。"
        }
    }
    @objc private func fullScreen() { window.toggleFullScreen(nil) }
    @objc private func toggleAlwaysOnTop() {
        let pinned = pinButton.state == .on; window.level = pinned ? .floating : .normal
        pinButton.title = pinned ? "取消置顶" : "窗口置顶"; pinButton.image = NSImage(systemSymbolName: pinned ? "pin.fill" : "pin", accessibilityDescription: nil)
        pinButton.contentTintColor = pinned ? Palette.teal : Palette.ink; pinButton.setAccessibilityLabel(pinButton.title)
        if pinned { window.orderFront(nil) }
    }
    @objc private func toggleSidebar() { sidebarCollapsed = !sidebar.isHidden; setSidebarHidden(sidebarCollapsed) }
    private func setSidebarHidden(_ hidden: Bool) { sidebar.isHidden = hidden; sidebarButton.title = hidden ? "展开侧边栏" : "收起侧边栏"; sidebarButton.setAccessibilityLabel(sidebarButton.title) }
    func windowWillEnterFullScreen(_ notification: Notification) { setSidebarHidden(true) }
    func windowWillExitFullScreen(_ notification: Notification) { setSidebarHidden(sidebarCollapsed) }
    func numberOfRows(in tableView: NSTableView) -> Int { hosts.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < hosts.count else { return nil }
        let icon = NSImageView(image: NSImage(systemSymbolName: "desktopcomputer", accessibilityDescription: nil)!)
        icon.contentTintColor = Palette.teal; icon.widthAnchor.constraint(equalToConstant: 28).isActive = true
        let text = vertical([label(hosts[row].name, size: 12, weight: .medium), label(hosts[row].ip, size: 11, color: Palette.muted)], spacing: 4)
        let rowView = NSStackView(views: [icon, text]); rowView.spacing = 8; rowView.edgeInsets = NSEdgeInsets(top: 5, left: 6, bottom: 5, right: 6)
        return rowView
    }
    func tableViewSelectionDidChange(_ notification: Notification) { let index = table.selectedRow; guard !active, hosts.indices.contains(index) else { return }; host.stringValue = hosts[index].ip }
    @objc private func connectSelected() { if !active && table.selectedRow >= 0 { toggleConnect() } }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { receiver.disconnect() }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
