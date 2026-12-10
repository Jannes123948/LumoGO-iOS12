import UIKit
import MobileCoreServices

/** Datei öffnen/sichern über den Dateien-Dialog (`fileImporter`/`fileExporter`, ab iOS 11). */
final class FilePicker: NSObject, UIDocumentPickerDelegate {
    private static var active: FilePicker?
    private let completion: (URL?) -> Void

    private init(completion: @escaping (URL?) -> Void) {
        self.completion = completion
    }

    /** UTI-Kennungen (statt `UTType`, das es erst ab iOS 14 gibt). */
    enum Types {
        static let json = [kUTTypeJSON as String]
        static let gpx = ["com.topografix.gpx", kUTTypeXML as String, kUTTypeData as String]
        static let any = [kUTTypeItem as String]
    }

    /** Datei wählen; [handler] bekommt die Daten und den Dateinamen (nil = abgebrochen/unlesbar). */
    static func open(types: [String], from controller: UIViewController, _ handler: @escaping (Data?, String) -> Void) {
        let picker = UIDocumentPickerViewController(documentTypes: types, in: .import)
        let delegate = FilePicker { url in
            guard let url = url else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            handler(try? Data(contentsOf: url), url.lastPathComponent)
        }
        active = delegate
        picker.delegate = delegate
        controller.topmost.present(picker, animated: true)
    }

    /** Daten als Datei [fileName] sichern („In Dateien sichern“). */
    static func export(_ data: Data, fileName: String, from controller: UIViewController, _ done: @escaping (Bool) -> Void) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            done(false)
            return
        }
        let picker = UIDocumentPickerViewController(url: url, in: .exportToService)
        let delegate = FilePicker { done($0 != nil) }
        active = delegate
        picker.delegate = delegate
        controller.topmost.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        completion(urls.first)
        FilePicker.active = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        completion(nil)
        FilePicker.active = nil
    }
}
