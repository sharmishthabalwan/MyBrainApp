import SwiftUI

@main struct JotCarPreviewApp: App {
    var body: some Scene { WindowGroup { CarPreviewScreen() } }
}

struct CarPreviewScreen: View {
    @StateObject private var model = CarPreviewModel(fixtureMode: true)
    @State private var widget = false

    var body: some View {
        ZStack {
            Color(red: 0.035, green: 0.03, blue: 0.05).ignoresSafeArea()
            VStack(spacing: 8) {
                HStack(spacing: 16) {
                    Label("Jot Car Preview", systemImage: "car.side.fill").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("FIXTURE · MIC OFF").font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.65))
                    Picker("Preview surface", selection: $widget) {
                        Text("Car controls").tag(false)
                        Text("Widget").tag(true)
                    }
                    .pickerStyle(.segmented).frame(width: 210)
                    .accessibilityIdentifier("surfacePicker")
                }
                GeometryReader { available in
                    let width = min(available.size.width, available.size.height * 5 / 3)
                    let height = width * 3 / 5
                    ZStack {
                        RoundedRectangle(cornerRadius: 24)
                            .fill(Color(red: 0.09, green: 0.075, blue: 0.12))
                        if widget {
                            HStack(spacing: 24) {
                                Button { UIApplication.shared.open(URL(string: "jotcarpreview://start")!) } label: {
                                    CarWidgetFace()
                                        .frame(width: min(190, height - 40), height: min(190, height - 40))
                                        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 22))
                                }
                                .buttonStyle(.plain).accessibilityIdentifier("widgetStart")
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Your capture shortcut.").font(.title3.weight(.semibold))
                                    Text("Same square face as the WidgetKit extension.")
                                        .font(.caption).foregroundStyle(.white.opacity(0.65))
                                    Text("Tap to try the demo →").font(.caption.weight(.semibold)).foregroundStyle(.pink)
                                }.frame(maxWidth: 175, alignment: .leading)
                            }.padding(20)
                        } else {
                            VStack(spacing: 12) {
                                HStack(spacing: 20) {
                                    Image(systemName: model.presentation.symbol)
                                        .font(.system(size: 42, weight: .medium)).foregroundStyle(.pink)
                                        .frame(width: 90, height: 90)
                                        .background(.pink.opacity(0.08), in: Circle())
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(model.presentation.title)
                                            .font(.system(size: 25, weight: .semibold, design: .rounded))
                                            .accessibilityIdentifier("captureTitle")
                                        Text(model.presentation.subtitle)
                                            .font(.subheadline).foregroundStyle(.white.opacity(0.7))
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                }.frame(maxHeight: .infinity)
                                controls
                            }.padding(24)
                        }
                    }
                    .frame(width: width, height: height)
                    .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.13)))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("carCanvas")
                    .frame(width: available.size.width, height: available.size.height)
                }
                Text("5:3 landscape preview · microphone off · not Apple's CarPlay renderer")
                    .font(.caption2).foregroundStyle(.white.opacity(0.55))
            }.padding(.horizontal, 20).padding(.vertical, 8)
        }
        .preferredColorScheme(.dark)
        .onOpenURL { url in
            guard url.scheme == "jotcarpreview", url.host == "start" else { return }
            widget = false
            model.start()
        }
    }

    @ViewBuilder private var controls: some View {
        if model.phase == .awaitingDiscardConfirmation {
            HStack(spacing: 12) {
                Button("Keep recording") { model.command(.cancelDiscard) }
                    .buttonStyle(CaptureButtonStyle()).accessibilityIdentifier("keepRecording")
                Button("Discard recording", role: .destructive) { model.command(.confirmDiscard) }
                    .buttonStyle(CaptureButtonStyle(destructive: true)).accessibilityIdentifier("confirmDiscard")
            }
        } else if model.captureActive {
            HStack(spacing: 12) {
                Button { model.command(.discard) } label: { Image(systemName: "trash").frame(width: 30) }
                    .buttonStyle(CaptureButtonStyle()).accessibilityLabel("Discard").accessibilityIdentifier("discard")
                Button { model.command(model.phase == .paused ? .resume : .pause) } label: {
                    Label(model.phase == .paused ? "Resume" : "Pause", systemImage: model.phase == .paused ? "play.fill" : "pause.fill")
                }.buttonStyle(CaptureButtonStyle()).accessibilityIdentifier("pauseResume")
                Button { model.command(.stop) } label: { Label("Stop", systemImage: "stop.fill") }
                    .buttonStyle(CaptureButtonStyle(highlight: true)).accessibilityIdentifier("stopCapture")
            }
        } else if !model.busy {
            Button(model.phase == .saved || model.phase == .discarded ? "Start another demo" : "Try voice capture") { model.start() }
                .buttonStyle(CaptureButtonStyle(highlight: true)).accessibilityIdentifier("startCapture")
        } else {
            ProgressView().tint(.pink).frame(height: 54)
        }
    }
}

struct CaptureButtonStyle: ButtonStyle {
    var highlight = false
    var destructive = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).frame(minHeight: 54).frame(maxWidth: .infinity)
            .foregroundStyle(.white).padding(.horizontal, 9)
            .background(destructive ? Color.red.opacity(0.75) : (highlight ? Color.pink.opacity(0.8) : Color.white.opacity(0.11)), in: RoundedRectangle(cornerRadius: 17))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
