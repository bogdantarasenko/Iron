//
//  ExerciseAnimationView.swift
//  Iron
//

import SwiftUI
import ImageIO
import WorkoutDataKit

/// Resolves the animation for a built-in exercise.
enum ExerciseMedia {
    /// The animations are loaded from the exercises-dataset repository (https://github.com/hasaneyldrm/exercises-dataset).
    /// NOTE: the media is © Gym visual and is not covered by the MIT license of the dataset. It is fine for development and testing,
    /// for a release you need your own license from Gym visual, then point this at wherever you host the licensed files.
    static var baseURL = URL(string: "https://raw.githubusercontent.com/hasaneyldrm/exercises-dataset/main")!

    /// Every use of the media must carry this notice.
    static let attribution = "© Gym visual — https://gymvisual.com/"

    static func animationURL(for exercise: Exercise) -> URL? {
        guard let path = animations[exercise.everkineticId] else { return nil }
        return baseURL.appendingPathComponent(path)
    }

    /// The 180×180 still image of the animation.
    static func thumbnailURL(for exercise: Exercise) -> URL? {
        guard let path = animations[exercise.everkineticId] else { return nil }
        // videos/<name>.gif -> images/<name>.jpg
        let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        return baseURL.appendingPathComponent("images/\(name).jpg")
    }
    
    /// everkinetic id -> path of the animation GIF in the repository
    private static let animations: [Int: String] = {
        let url = ExerciseStore.defaultBuiltInExercisesResourceURL.appendingPathComponent("gymvisual.json")
        struct Mapping: Decodable {
            let animations: [String: String]
        }
        guard let data = try? Data(contentsOf: url), let mapping = try? JSONDecoder().decode(Mapping.self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: mapping.animations.compactMap { key, value in
            Int(key).map { ($0, value) }
        })
    }()
}

/// Loads and decodes an animated GIF.
private final class AnimationLoader: ObservableObject {
    @Published var image: UIImage?

    private var task: URLSessionDataTask?
    private var loadedURL: URL?

    func load(url: URL) {
        guard url != loadedURL else { return }
        loadedURL = url
        task?.cancel()
        // the files never change, so prefer the cache
        let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad)
        task = URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let data = data, let image = Self.animatedImage(data: data) else { return }
            DispatchQueue.main.async {
                guard self?.loadedURL == url else { return }
                self?.image = image
            }
        }
        task?.resume()
    }

    private static func animatedImage(data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return nil }
        var images = [UIImage]()
        var duration: TimeInterval = 0
        for index in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            images.append(UIImage(cgImage: cgImage))
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? TimeInterval) ?? (gif?[kCGImagePropertyGIFDelayTime] as? TimeInterval) ?? 0.1
            duration += delay > 0.011 ? delay : 0.1 // very small delays are treated like browsers do
        }
        guard !images.isEmpty else { return nil }
        return images.count == 1 ? images[0] : UIImage.animatedImage(with: images, duration: duration)
    }
}

private struct AnimationImageView: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {
        if uiView.image !== image {
            uiView.image = image
        }
    }
}

/// Shows the looping animation of an exercise with the required attribution, `fallback` is shown until the animation is loaded.
struct ExerciseAnimationView<Fallback: View>: View {
    let url: URL
    let fallback: Fallback

    @StateObject private var loader = AnimationLoader()

    init(url: URL, @ViewBuilder fallback: () -> Fallback) {
        self.url = url
        self.fallback = fallback()
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            // the animations have a white background
            Color.white
            if let image = loader.image {
                AnimationImageView(image: image)
            } else {
                fallback
            }
            Text(verbatim: "© Gym visual")
                .font(.caption2)
                .foregroundColor(Color(white: 0.55))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
        }
        .onAppear { loader.load(url: url) }
        .onChange(of: url) { loader.load(url: url) }
    }
}
