import Foundation
import AppKit

@MainActor
public final class PeerConnection {

    public let identity: PetIdentity
    public var onPeerPosition: ((CGPoint, Bool) -> Void)?
    public private(set) var isConnected = false

    private let myPath: String
    private let peerPath: String

    private var serverFD: Int32 = -1
    private var serverSource: DispatchSourceRead?
    private var clientFD: Int32 = -1
    private var clientSource: DispatchSourceRead?
    private var readBuffer = Data()

    private var outFD: Int32 = -1
    private var outSource: DispatchSourceRead?
    private var reconnectTimer: Timer?

    public init(identity: PetIdentity) {
        self.identity = identity
        myPath   = identity == .banjo ? "/tmp/desktoppet-banjo.sock"
                                      : "/tmp/desktoppet-sento.sock"
        peerPath = identity == .banjo ? "/tmp/desktoppet-sento.sock"
                                      : "/tmp/desktoppet-banjo.sock"
    }

    public func start() {
        startServer()
        scheduleReconnect()
    }

    public func stop() {
        reconnectTimer?.invalidate()
        serverSource?.cancel()
        clientSource?.cancel()
        outSource?.cancel()
        if serverFD >= 0 { Darwin.close(serverFD) }
        if clientFD >= 0 { Darwin.close(clientFD) }
        if outFD >= 0    { Darwin.close(outFD) }
        try? FileManager.default.removeItem(atPath: myPath)
    }

    public func sendPosition(_ center: CGPoint, isDragging: Bool = false) {
        guard isConnected, outFD >= 0 else { return }
        let msg = PeerMessage(identity: identity, x: Double(center.x), y: Double(center.y), isDragging: isDragging)
        guard let body = try? JSONEncoder().encode(msg) else { return }
        var len = UInt32(body.count).bigEndian
        var frame = Data(bytes: &len, count: 4)
        frame.append(body)
        let result = frame.withUnsafeBytes { ptr -> Int in
            Darwin.write(outFD, ptr.baseAddress!, frame.count)
        }
        if result < 0 {
            handleDisconnect()
        }
    }

    // MARK: - Server

    private func startServer() {
        try? FileManager.default.removeItem(atPath: myPath)
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            myPath.withCString { src in
                ptr.withMemoryRebound(to: CChar.self, capacity: 104) { _ = strcpy($0, src) }
            }
        }
        let bindOK = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        } == 0
        guard bindOK, Darwin.listen(fd, 5) == 0 else { Darwin.close(fd); return }

        serverFD = fd
        let src = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        src.setEventHandler { [weak self] in self?.acceptClient() }
        src.resume()
        serverSource = src
    }

    private func acceptClient() {
        let fd = Darwin.accept(serverFD, nil, nil)
        guard fd >= 0 else { return }
        clientSource?.cancel()
        if clientFD >= 0 { Darwin.close(clientFD) }
        clientFD = fd
        readBuffer = Data()

        let src = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        src.setEventHandler { [weak self] in self?.readData() }
        src.setCancelHandler { Darwin.close(fd) }
        src.resume()
        clientSource = src
    }

    private func readData() {
        var buf = [UInt8](repeating: 0, count: 4096)
        let n = Darwin.read(clientFD, &buf, buf.count)
        if n <= 0 {
            clientSource?.cancel()
            clientFD = -1
            return
        }
        readBuffer.append(contentsOf: buf[0..<n])
        parseMessages()
    }

    private func parseMessages() {
        // Use a local copy so startIndex is always 0
        while readBuffer.count >= 4 {
            let raw = readBuffer.withUnsafeBytes { $0.load(as: UInt32.self) }
            let len = Int(UInt32(bigEndian: raw))
            guard len > 0, len < 65536 else { readBuffer.removeAll(); break }
            guard readBuffer.count >= 4 + len else { break }
            // Extract body as a fresh Data (startIndex = 0)
            let body = Data(readBuffer[4..<(4 + len)])
            // Reset buffer to remainder with startIndex = 0
            readBuffer = Data(readBuffer[(4 + len)...])
            if let msg = try? JSONDecoder().decode(PeerMessage.self, from: body) {
                onPeerPosition?(CGPoint(x: msg.windowCenterX, y: msg.windowCenterY), msg.isDragging)
            }
        }
    }

    // MARK: - Client (outbound)

    private func scheduleReconnect() {
        reconnectTimer?.invalidate()
        reconnectTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tryConnect() }
        }
        RunLoop.main.add(reconnectTimer!, forMode: .common)
        Task { @MainActor [weak self] in self?.tryConnect() }
    }

    private func tryConnect() {
        guard !isConnected else { return }
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            peerPath.withCString { src in
                ptr.withMemoryRebound(to: CChar.self, capacity: 104) { _ = strcpy($0, src) }
            }
        }
        let ok = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        } == 0

        if ok {
            outFD = fd
            isConnected = true
            reconnectTimer?.invalidate()
            reconnectTimer = nil
            // Watch for peer disconnect
            let src = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
            src.setEventHandler { [weak self] in self?.handleDisconnect() }
            src.resume()
            outSource = src
        } else {
            Darwin.close(fd)
        }
    }

    private func handleDisconnect() {
        isConnected = false
        outSource?.cancel()
        outSource = nil
        if outFD >= 0 { Darwin.close(outFD); outFD = -1 }
        scheduleReconnect()
    }
}
