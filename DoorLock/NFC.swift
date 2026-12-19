import CoreNFC

/// Читает UID любой карты (банковская, транспортная, метка) через CoreNFC
final class NFCReader: NSObject, NFCTagReaderSessionDelegate {
    private var session: NFCTagReaderSession?
    private var handler: ((String) -> Void)?
    var onError: ((String) -> Void)?

    func start(_ onUID: @escaping (String) -> Void) {
        guard NFCTagReaderSession.readingAvailable, session == nil else { return }
        handler = onUID
        session = NFCTagReaderSession(pollingOption: [.iso14443], delegate: self, queue: .main)
        session?.alertMessage = "Приложите карту к верху телефона"
        session?.begin()
    }

    func stop() { session?.invalidate(); session = nil }

    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        self.session = nil
        let e = error as NSError
        if e.code != 200 && e.code != 201 { onError?("NFC ошибка \(e.code): \(e.localizedDescription)") }
    }

    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else { return }
        let id: Data
        switch tag {
        case .miFare(let t): id = t.identifier
        case .iso7816(let t): id = t.identifier
        case .iso15693(let t): id = t.identifier
        case .feliCa(let t): id = t.currentIDm
        @unknown default: return
        }
        session.alertMessage = "Готово"
        session.invalidate()
        self.session = nil
        handler?(id.map { String(format: "%02X", $0) }.joined())
    }
}
