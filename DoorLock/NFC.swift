import Foundation
import ObjectiveC

/// Приватный доступ к NFC через NearField.framework (как у «Команд»), без системного окна.
final class NFCReader: NSObject {
    private var manager: NSObject?
    private var session: NSObject?
    private var handler: ((String) -> Void)?
    private var busy = false
    var onError: ((String) -> Void)?

    private func methods(_ o: AnyObject) -> String {
        guard let c = object_getClass(o) else { return "" }
        var n: UInt32 = 0
        guard let list = class_copyMethodList(c, &n) else { return "" }
        var out: [String] = []
        for i in 0..<Int(n) { out.append(NSStringFromSelector(method_getName(list[i]))) }
        free(list)
        return out.filter { let l = $0.lowercased(); return l.contains("session") || l.contains("poll") || l.contains("reader") }
            .joined(separator: ", ")
    }

    private func fail(_ s: String) { busy = false; DispatchQueue.main.async { self.onError?(s) } }

    func start(_ onUID: @escaping (String) -> Void) {
        guard !busy else { return }
        handler = onUID
        guard dlopen("/System/Library/PrivateFrameworks/NearField.framework/NearField", RTLD_NOW) != nil else {
            fail("NearField не загрузился"); return
        }
        guard let cls = NSClassFromString("NFHardwareManager") else { fail("Нет NFHardwareManager"); return }
        let shared = NSSelectorFromString("sharedHardwareManager")
        guard let obj = (cls as AnyObject as? NSObjectProtocol)?.perform(shared)?.takeUnretainedValue() as? NSObject else {
            fail("Нет sharedHardwareManager"); return
        }
        manager = obj
        let startSel = NSSelectorFromString("startReaderSession:")
        guard obj.responds(to: startSel) else { fail("Нет startReaderSession: | " + methods(obj)); return }
        busy = true
        let block: @convention(block) (AnyObject?) -> Void = { [weak self] s in
            DispatchQueue.main.async { self?.began(s) }
        }
        _ = obj.perform(startSel, with: unsafeBitCast(block, to: AnyObject.self))
    }

    private func began(_ s: AnyObject?) {
        guard let s = s as? NSObject else { fail("Сессия не создана (нет entitlement?)"); return }
        session = s
        if s.responds(to: NSSelectorFromString("setDelegate:")) { s.setValue(self, forKey: "delegate") }
        let sel = NSSelectorFromString("startPollingWithError:")
        guard let c = object_getClass(s), s.responds(to: sel) else {
            fail("Нет startPollingWithError: | " + methods(s)); return
        }
        typealias F = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<AnyObject?>?) -> Bool
        let f = unsafeBitCast(class_getMethodImplementation(c, sel)!, to: F.self)
        var err: AnyObject? = nil
        if !f(s, sel, &err) { fail("startPolling: \(String(describing: err))") }
    }

    func stop() {
        for n in ["stopPolling", "endSession"] {
            let sel = NSSelectorFromString(n)
            if let s = session, s.responds(to: sel) { _ = s.perform(sel) }
        }
        session = nil
        busy = false
    }

    private func got(_ tags: [AnyObject]) {
        guard let t = tags.first as? NSObject else { return }
        for key in ["UID", "tagID", "identifier", "uid"] {
            if t.responds(to: NSSelectorFromString(key)), let d = t.value(forKey: key) as? Data {
                let id = d.map { String(format: "%02X", $0) }.joined()
                DispatchQueue.main.async { self.stop(); self.handler?(id) }
                return
            }
        }
        fail("UID не найден | " + methods(t))
    }

    @objc(readerSession:didDetectTags:)
    func readerSession(_ s: AnyObject, didDetectTags tags: [AnyObject]) { got(tags) }

    @objc(readerSession:didDetectTags:connectedTagIndex:)
    func readerSession(_ s: AnyObject, didDetectTags tags: [AnyObject], connectedTagIndex i: Int) { got(tags) }
}
