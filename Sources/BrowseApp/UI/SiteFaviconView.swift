import AppKit
import SwiftUI
import BrowseCore

@MainActor
enum FaviconImageCache {
    static let shared: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 256
        return cache
    }()

    static var failedURLs: Set<String> = []
}

struct SiteFaviconView<Fallback: View>: View {
    let urlString: String
    let explicitFaviconURLString: String?
    let size: CGFloat
    @ViewBuilder let fallback: () -> Fallback

    @State private var image: NSImage?

    init(
        site: SiteTab,
        size: CGFloat,
        @ViewBuilder fallback: @escaping () -> Fallback
    ) {
        self.urlString = site.urlString
        self.explicitFaviconURLString = site.faviconURLString
        self.size = size
        self.fallback = fallback
    }

    init(
        urlString: String,
        explicitFaviconURLString: String? = nil,
        size: CGFloat,
        @ViewBuilder fallback: @escaping () -> Fallback
    ) {
        self.urlString = urlString
        self.explicitFaviconURLString = explicitFaviconURLString
        self.size = size
        self.fallback = fallback
    }

    private var candidateURLStrings: [String] {
        var candidates: [String] = []
        var deferredSVG: String?

        if let explicit = explicitFaviconURLString, !explicit.isEmpty {
            if explicit.lowercased().contains(".svg") {
                deferredSVG = explicit
            } else {
                candidates.append(explicit)
            }
        }

        if let url = URL(string: urlString),
           let scheme = url.scheme,
           scheme == "http" || scheme == "https",
           let host = url.host,
           !host.isEmpty {
            let origin = "\(scheme)://\(host)"
            for path in ["/favicon.ico", "/apple-touch-icon.png", "/favicon.png"] {
                let candidate = origin + path
                if !candidates.contains(candidate) {
                    candidates.append(candidate)
                }
            }
        }

        if let deferredSVG, !candidates.contains(deferredSVG) {
            candidates.append(deferredSVG)
        }

        return candidates
    }

    private var taskKey: String {
        candidateURLStrings.joined(separator: "|")
    }

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            } else {
                fallback()
            }
        }
        .task(id: taskKey) {
            await loadFavicon()
        }
    }

    @MainActor
    private func loadFavicon() async {
        let candidates = candidateURLStrings
        guard !candidates.isEmpty else {
            image = nil
            return
        }

        for candidate in candidates {
            if let cached = FaviconImageCache.shared.object(forKey: candidate as NSString) {
                image = cached
                return
            }
        }

        for candidate in candidates {
            guard !Task.isCancelled else { return }
            if FaviconImageCache.failedURLs.contains(candidate) {
                continue
            }
            guard let url = URL(string: candidate) else { continue }
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 8
                let (data, response) = try await URLSession.shared.data(for: request)
                guard !Task.isCancelled else { return }
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    FaviconImageCache.failedURLs.insert(candidate)
                    continue
                }
                if let loaded = NSImage(data: data), loaded.size.width > 0, loaded.size.height > 0 {
                    FaviconImageCache.shared.setObject(loaded, forKey: candidate as NSString)
                    image = loaded
                    return
                } else {
                    FaviconImageCache.failedURLs.insert(candidate)
                }
            } catch {
                if Task.isCancelled { return }
            }
        }

        if !Task.isCancelled {
            image = nil
        }
    }
}
