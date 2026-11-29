import CarPlay
import UIKit

/// Genuine CarPlay template/scene implementation. The microphone remains fail-closed.
/// The app does not request/claim the voice-conversation entitlement in this prototype.
@MainActor final class JotCarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var interfaceController: CPInterfaceController?
    private let model = CarPreviewModel(fixtureMode: false)
    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController) {
        self.interfaceController = interfaceController
        model.changed = { [weak self] in self?.render() }
        render()
        model.attemptCarConnection()
    }
    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        self.interfaceController = nil
    }
    private func render() {
        guard let interfaceController else { return }
        let view = model.presentation
        let state = CPVoiceControlState(identifier: model.phase.rawValue, titleVariants: [view.carStatusTitle], image: UIImage(systemName: "waveform"), repeats: false)
        // Rebuild one current state; CPVoiceControlTemplate permits at most five states.
        let template = CPVoiceControlTemplate(voiceControlStates: [state])
        if model.captureActive {
            let pause = CPBarButton(title: model.phase == .paused ? "Resume" : "Pause") { [weak self] _ in
                guard let self else { return }; self.model.command(self.model.phase == .paused ? .resume : .pause)
            }
            let stop = CPBarButton(title: "Stop") { [weak self] _ in self?.model.command(.stop) }
            let discard = CPBarButton(image: UIImage(systemName: "trash")!) { [weak self] _ in self?.confirmDiscard() }
            template.trailingNavigationBarButtons = [pause, stop]
            template.leadingNavigationBarButtons = [discard]
            if #available(iOS 27.0, *) {
                let pauseAction = CPButton(image: UIImage(systemName: model.phase == .paused ? "play.fill" : "pause.fill")!) { [weak self] _ in
                    guard let self else { return }; self.model.command(self.model.phase == .paused ? .resume : .pause)
                }
                pauseAction.title = model.phase == .paused ? "Resume" : "Pause"
                let stopAction = CPButton(image: UIImage(systemName: "stop.fill")!) { [weak self] _ in self?.model.command(.stop) }
                stopAction.title = "Stop"
                state.actionButtons = [pauseAction, stopAction]
                template.trailingNavigationBarButtons = []
            }
        }
        interfaceController.setRootTemplate(template, animated: false, completion: nil)
    }
    private func confirmDiscard() {
        guard let interfaceController else { return }
        model.command(.discard)
        let keep = CPAlertAction(title: "Keep recording", style: .cancel) { [weak self] _ in
            interfaceController.dismissTemplate(animated: true, completion: nil); self?.model.command(.cancelDiscard)
        }
        let discard = CPAlertAction(title: "Discard", style: .destructive) { [weak self] _ in
            interfaceController.dismissTemplate(animated: true, completion: nil); self?.model.command(.confirmDiscard)
        }
        interfaceController.presentTemplate(CPAlertTemplate(titleVariants: ["Discard this unsaved recording?"], actions: [keep, discard]), animated: true, completion: nil)
    }
}
