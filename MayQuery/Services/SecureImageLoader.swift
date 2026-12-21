import SwiftUI
import UIKit

final class SecureImageLoader: @unchecked Sendable {
    static let shared = SecureImageLoader()

    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 120
        cache.totalCostLimit = 64 * 1024 * 1024
    }

    func cached(urlString: String) -> UIImage? {
        cache.object(forKey: urlString as NSString)
    }

    func load(urlString: String) async -> UIImage? {
        if let image = cache.object(forKey: urlString as NSString) {
            return image
        }
        guard !urlString.isEmpty else { return nil }
        do {
            let data = try await MayAPI.shared.fetchImageData(urlString: urlString)
            guard let image = UIImage(data: data) else { return nil }
            cache.setObject(image, forKey: urlString as NSString, cost: data.count)
            return image
        } catch {
            return nil
        }
    }

    func clear() {
        cache.removeAllObjects()
    }
}

struct SecureImageView: View {
    let urlString: String
    var size: CGSize = CGSize(width: 58, height: 58)

    @State private var image: UIImage?
    @State private var failed = false
    @State private var loading = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(UIColor.secondarySystemFill))
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if loading {
                ProgressView()
                    .scaleEffect(0.7)
            } else if failed {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task(id: urlString) {
            await load()
        }
    }

    @MainActor
    private func load() async {
        image = nil
        failed = false
        guard !urlString.isEmpty else {
            failed = true
            return
        }
        if let cached = SecureImageLoader.shared.cached(urlString: urlString) {
            image = cached
            return
        }
        loading = true
        let loaded = await SecureImageLoader.shared.load(urlString: urlString)
        loading = false
        image = loaded
        failed = (loaded == nil)
    }
}

struct ImagePreviewItem: Identifiable {
    let id = UUID()
    let url: String
}

struct FullscreenImageView: View {
    let urlString: String
    let onClose: () -> Void

    @State private var image: UIImage?
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
                .onTapGesture { onClose() }

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .ignoresSafeArea(edges: .bottom)
                    .onTapGesture { onClose() }
            } else if loading {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.3)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 40))
                    Text("图片加载失败或地址不在白名单内")
                        .font(.footnote)
                }
                .foregroundStyle(.white)
            }

            VStack {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(16)
                    }
                    .accessibilityLabel("关闭图片")
                }
                Spacer()
            }
        }
        .task(id: urlString) {
            await load()
        }
    }

    @MainActor
    private func load() async {
        loading = true
        failed = false
        if let cached = SecureImageLoader.shared.cached(urlString: urlString) {
            image = cached
            loading = false
            return
        }
        let loaded = await SecureImageLoader.shared.load(urlString: urlString)
        image = loaded
        loading = false
        failed = (loaded == nil)
    }
}
