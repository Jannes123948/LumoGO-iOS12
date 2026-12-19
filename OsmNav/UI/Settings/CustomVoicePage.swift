import UIKit
import AVFoundation

/**
 * „Eigene Stimme“: Bausteine der Ansagen selbst einsprechen. Alles bleibt im App-Ordner (nicht in Fotos,
 * Dateien oder Diktier-Apps). Fehlt ein Baustein, spricht für diese Ansage die normale Stimme.
 */
final class CustomVoicePage: SettingsPage {
    private let recorder = ClipRecorder()
    private var preview: AVAudioPlayer?

    init(model: AppModel) {
        super.init(L("Eigene Stimme"), model: model)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if recorder.isRecording { recorder.cancel() }
    }

    override func makeSections() -> [FormSection] {
        let total = CustomVoiceStore.allClips.count
        let done = CustomVoiceStore.recordedCount
        var sections = [
            FormSection(id: "enable", header: L("Eigene Stimme"),
                        footer: L("%lld von %lld Bausteinen aufgenommen. Eine Ansage wird nur mit deiner Stimme gesprochen, wenn alle Bausteine dafür vorhanden sind (z. B. „In 500 Metern“ + „links abbiegen“); sonst spricht die normale Stimme. Straßennamen sagt immer die normale Stimme — deshalb nur kurze Ansagen. Die Aufnahmen liegen nur in der App.", done, total), [
                toggle(L("Eigene Stimme verwenden"), "mic.fill", SysColor.red, \.customVoice),
            ]),
        ]
        for group in CustomVoiceStore.groups {
            let rows = group.clips.map { clip in
                FormRow.button(clip.prompt, id: "clip:" + clip.key, value: CustomVoiceStore.exists(clip.key) ? "✓" : L("fehlt")) { [weak self] in
                    self?.openClip(clip)
                }
            }
            sections.append(FormSection(id: "group:" + group.title, header: group.title, rows))
        }
        sections.append(FormSection(id: "reset", [
            FormRow.button(L("Alle Aufnahmen löschen"), icon: FormIcon("trash.fill", SysColor.red), role: .destructive) { [weak self] in
                self?.confirmDeleteAll()
            },
        ]))
        return sections
    }

    private func openClip(_ clip: CustomVoiceClip) {
        let exists = CustomVoiceStore.exists(clip.key)
        let alert = UIAlertController(title: "„\(clip.prompt)“", message: L("Tippe auf „Aufnehmen“ und sprich den Satz ruhig und deutlich. Stille am Anfang und Ende wird abgeschnitten."), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: exists ? L("Neu aufnehmen") : L("Aufnehmen"), style: .default) { [weak self] _ in
            self?.record(clip)
        })
        if exists {
            alert.addAction(UIAlertAction(title: L("Anhören"), style: .default) { [weak self] _ in
                self?.play(clip)
            })
            alert.addAction(UIAlertAction(title: L("Löschen"), style: .destructive) { [weak self] _ in
                CustomVoiceStore.delete(clip.key)
                self?.reload()
            })
        }
        alert.addAction(UIAlertAction(title: L("Abbrechen"), style: .cancel))
        topmost.present(alert, animated: true)
    }

    private func record(_ clip: CustomVoiceClip) {
        recorder.start(key: clip.key) { [weak self] ok in
            guard let self = self else { return }
            guard ok else {
                self.info(L("Aufnahme nicht möglich"), L("Erlaube LumoGo in den iPhone-Einstellungen den Zugriff auf das Mikrofon."))
                return
            }
            let alert = UIAlertController(title: L("Aufnahme läuft …"), message: L("Sprich jetzt: „%@“", "\(clip.prompt)"), preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: L("Fertig"), style: .default) { _ in
                if !self.recorder.finish() {
                    self.info(L("Nichts aufgenommen"), L("Es war nichts zu hören. Bitte noch einmal, etwas lauter."))
                }
                self.reload()
            })
            alert.addAction(UIAlertAction(title: L("Abbrechen"), style: .cancel) { _ in self.recorder.cancel() })
            self.topmost.present(alert, animated: true)
        }
    }

    private func play(_ clip: CustomVoiceClip) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        preview = try? AVAudioPlayer(contentsOf: CustomVoiceStore.url(clip.key))
        preview?.volume = settings.speechVolume
        preview?.play()
    }

    private func confirmDeleteAll() {
        let alert = UIAlertController(title: L("Alle Aufnahmen löschen?"), message: L("Deine eingesprochenen Bausteine werden vom Gerät gelöscht."), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("Abbrechen"), style: .cancel))
        alert.addAction(UIAlertAction(title: L("Löschen"), style: .destructive) { [weak self] _ in
            CustomVoiceStore.deleteAll()
            self?.settings.customVoice = false
            self?.reload()
        })
        topmost.present(alert, animated: true)
    }

    private func info(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("OK"), style: .default))
        topmost.present(alert, animated: true)
    }
}
