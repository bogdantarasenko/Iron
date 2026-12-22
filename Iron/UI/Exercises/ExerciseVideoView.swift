//
//  ExerciseVideoView.swift
//  Iron
//

import SwiftUI
import AVFoundation
import WorkoutDataKit
import os.log

/// Resolves the MoveKit video for a built-in exercise.
enum ExerciseMedia {
    /// The videos are stored as `<baseURL>/<slug>/video.mp4`.
    ///
    /// NOTE: `previews.movekit.com` serves watermarked evaluation previews that are for development and testing only.
    /// They must not be shipped in a release build, replace this with the location of the licensed videos before that.
    static var baseURL = URL(string: "https://previews.movekit.com/exercises")!
    
    private struct Mapping: Decodable {
        let videos: [String : String]
    }
    
    /// everkinetic id -> MoveKit slug
    private static let slugs: [Int : String] = {
        let url = ExerciseStore.defaultBuiltInExercisesResourceURL.appendingPathComponent("movekit.json")
        do {
            let mapping = try JSONDecoder().decode(Mapping.self, from: Data(contentsOf: url))
            return Dictionary(uniqueKeysWithValues: mapping.videos.compactMap { key, slug in Int(key).map { ($0, slug) } })
        } catch {
            os_log("Could not load exercise video mapping: %@", log: .default, type: .error, error.localizedDescription)
            return [:]
        }
    }()
    
    static func videoURL(for exercise: Exercise) -> URL? {
        guard !exercise.isCustom, let slug = slugs[exercise.everkineticId] else { return nil }
        return baseURL.appendingPathComponent(slug).appendingPathComponent("video.mp4")
    }
}

/// Plays a muted, looping video. Shows `fallback` until the video is ready to play, or if it can't be loaded (e.g. when offline).
struct ExerciseVideoView<Fallback: View>: View {
    @StateObject private var model: LoopingPlayerModel
    private let fallback: Fallback
    
    init(url: URL, @ViewBuilder fallback: () -> Fallback) {
        _model = StateObject(wrappedValue: LoopingPlayerModel(url: url))
        self.fallback = fallback()
    }
    
    var body: some View {
        ZStack {
            if !model.isReady {
                fallback
            }
            PlayerLayerView(player: model.player)
                .opacity(model.isReady ? 1 : 0)
        }
        .animation(.default, value: model.isReady)
        .onAppear { model.player.play() }
        .onDisappear { model.player.pause() }
    }
}

private final class LoopingPlayerModel: ObservableObject {
    @Published private(set) var isReady = false
    
    let player = AVQueuePlayer()
    private let looper: AVPlayerLooper
    private var statusObservation: NSKeyValueObservation?
    
    init(url: URL) {
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        statusObservation = looper.observe(\.status, options: [.initial, .new]) { [weak self] looper, _ in
            let status = looper.status
            if status == .failed {
                os_log("Could not load exercise video: %@", log: .default, type: .info, looper.error?.localizedDescription ?? "unknown error")
            }
            DispatchQueue.main.async {
                self?.isReady = status == .ready
            }
        }
    }
}

private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    
    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }
    
    func updateUIView(_ uiView: PlayerUIView, context: Context) {
        uiView.playerLayer.player = player
    }
    
    final class PlayerUIView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
