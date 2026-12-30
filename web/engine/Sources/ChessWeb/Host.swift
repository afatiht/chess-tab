import CHost
import ChessPlay
import FoundationEssentials
import WASILibc

/// Sınırdan geçen yazılar. Dönen yazının başında 4 baytlık uzunluk durur; alan taraf `free` ile bırakır.
enum Wire {
    static func give(_ bytes: some Collection<UInt8>) -> UnsafeMutablePointer<UInt8>? {
        let count = bytes.count
        guard let memory = malloc(count + 4) else { return nil }
        memory.storeBytes(of: UInt32(count), as: UInt32.self)
        let start = memory.assumingMemoryBound(to: UInt8.self)
        _ = UnsafeMutableBufferPointer(start: start + 4, count: count).initialize(from: bytes)
        return start
    }

    static func json(_ value: some Encodable) -> UnsafeMutablePointer<UInt8>? {
        (try? JSONEncoder().encode(value)).flatMap { give($0) }
    }

    /// Sayfanın verdiği yazı; belleği burada bırakılır.
    static func take(_ pointer: UnsafeMutablePointer<UInt8>?, _ count: Int32) -> Data? {
        guard let pointer else { return nil }
        defer { free(pointer) }
        return Data(bytes: pointer, count: Int(count))
    }

    static func takeReply(_ pointer: UnsafeMutablePointer<UInt8>?) -> String? {
        guard let pointer else { return nil }
        let count = UnsafeRawPointer(pointer).loadUnaligned(as: UInt32.self)
        defer { free(pointer) }
        return String(decoding: UnsafeBufferPointer(start: pointer + 4, count: Int(count)), as: UTF8.self)
    }
}

extension String {
    func withBytes<T>(_ body: (UnsafePointer<UInt8>?, Int32) -> T) -> T {
        Array(utf8).withUnsafeBufferPointer { body($0.baseAddress, Int32($0.count)) }
    }
}

/// Yazılamadığında -1 uzunluk "sil" demektir.
func installHost() {
    WebHost.read = { key in Wire.takeReply(key.withBytes { host_read($0, $1) }) }
    WebHost.write = { key, value in
        key.withBytes { name, length in
            guard let value else { return host_write(name, length, nil, -1) }
            return value.withBytes { host_write(name, length, $0, $1) }
        } != 0
    }
    WebHost.names = { Wire.takeReply(host_names())?.split(separator: "\n").map(String.init) ?? [] }
    WebHost.secondsFromGMT = { Int(host_offset($0.timeIntervalSince1970)) }
    WebHost.ask = { isOpponent, text, isCancelled in await Asks.ask(isOpponent, text, isCancelled) }
}

/// İşçilerde süren aramalar
@MainActor enum Asks {
    private static var pending: [Int32: (answer: CheckedContinuation<String?, Never>, isCancelled: () -> Bool)] = [:]
    private static var last: Int32 = 0

    static func ask(_ isOpponent: Bool, _ text: String, _ isCancelled: @escaping () -> Bool) async -> String? {
        last += 1
        let id = last
        return await withCheckedContinuation { continuation in
            pending[id] = (continuation, isCancelled)
            text.withBytes { host_ask(id, isOpponent ? 1 : 0, $0, $1) }
        }
    }

    static func answer(_ id: Int32, _ text: String?) { pending.removeValue(forKey: id)?.answer.resume(returning: text) }

    /// Vazgeçilen aramalar işçiyi boşuna meşgul etmesin.
    static func sweep() {
        for (id, ask) in pending where ask.isCancelled() {
            host_cancel(id)
            answer(id, nil)
        }
    }
}
