import HATVModels
import TVServices
import UIKit

enum TopShelfRenderer {
    private struct CardSpec {
        let id: String
        let eyebrow: String
        let title: String
        let subtitle: String
        let symbolName: String
        let accent: UIColor
        let deepLink: HATVDeepLink
        var cameraSnapshotURL: URL? = nil
    }

    static func makeContent(from snapshot: HATVTopShelfSnapshot?) -> any TVTopShelfContent {
        var generatedFiles: Set<String> = []

        if let snapshot, snapshot.displayStyle == .carousel {
            let items = carouselItems(from: snapshot, keepingFiles: &generatedFiles)
            pruneStaleImages(keeping: generatedFiles)
            return TVTopShelfCarouselContent(style: .details, items: items)
        }

        let quickSection = TVTopShelfItemCollection(items: quickAccessItems(from: snapshot, keepingFiles: &generatedFiles))
        quickSection.title = "Home Assistant"

        var sections: [TVTopShelfItemCollection<TVTopShelfSectionedItem>] = []
        if let snapshot, !snapshot.favoriteScenes.isEmpty {
            let sceneSection = TVTopShelfItemCollection(items: sceneItems(from: snapshot, keepingFiles: &generatedFiles))
            sceneSection.title = "Favorite Scenes"
            sections.append(sceneSection)
        }
        sections.append(quickSection)

        if let snapshot, !snapshot.favoriteCameras.isEmpty {
            let cameraSection = TVTopShelfItemCollection(items: cameraItems(from: snapshot, keepingFiles: &generatedFiles))
            cameraSection.title = "Favorite Cameras"
            sections.append(cameraSection)
        }

        pruneStaleImages(keeping: generatedFiles)
        return TVTopShelfSectionedContent(sections: sections)
    }

    private static func carouselItems(
        from snapshot: HATVTopShelfSnapshot,
        keepingFiles: inout Set<String>
    ) -> [TVTopShelfCarouselItem] {
        var specs: [CardSpec] = [
            CardSpec(
                id: "hero-home",
                eyebrow: "HOME ASSISTANT",
                title: snapshot.locationName,
                subtitle: "\(snapshot.lightsOnCount) lights · \(snapshot.activeClimateCount) climate · \(snapshot.activeMediaCount) media",
                symbolName: "house.fill",
                accent: UIColor(red: 0.01, green: 0.66, blue: 0.96, alpha: 1),
                deepLink: .dashboards
            ),
            CardSpec(
                id: "hero-ambient",
                eyebrow: "LIVING ROOM",
                title: "Ambient Display",
                subtitle: "Clock, weather & live home status",
                symbolName: "moon.stars.fill",
                accent: UIColor(red: 0.22, green: 0.68, blue: 0.96, alpha: 1),
                deepLink: .ambient
            ),
        ]

        for camera in snapshot.favoriteCameras.prefix(4) {
            specs.append(
                CardSpec(
                    id: "hero-camera-\(camera.entityID)",
                    eyebrow: "LIVE CAMERA",
                    title: camera.title,
                    subtitle: camera.areaName ?? "Select to open fullscreen live stream",
                    symbolName: "video.fill",
                    accent: UIColor(red: 0.09, green: 0.74, blue: 0.95, alpha: 1),
                    deepLink: .camera(entityID: camera.entityID),
                    cameraSnapshotURL: HATVTopShelfStore.cameraSnapshotFileURL(for: camera.entityID)
                )
            )
        }

        return specs.map { spec in
            let item = TVTopShelfCarouselItem(identifier: spec.id)
            item.title = spec.title
            item.summary = spec.subtitle
            item.contextTitle = spec.eyebrow
            let action = TVTopShelfAction(url: spec.deepLink.url)
            item.playAction = action
            item.displayAction = action
            if let imageURL = renderCardImage(spec: spec, keepingFiles: &keepingFiles) {
                item.setImageURL(imageURL, for: .screenScale1x)
                item.setImageURL(imageURL, for: .screenScale2x)
            }
            return item
        }
    }

    private static func quickAccessItems(
        from snapshot: HATVTopShelfSnapshot?,
        keepingFiles: inout Set<String>
    ) -> [TVTopShelfSectionedItem] {
        guard let snapshot else {
            return [
                makeItem(
                    CardSpec(
                        id: "onboarding",
                        eyebrow: "HOME ASSISTANT",
                        title: "Connect Your Home",
                        subtitle: "Open HATV to pair with your Home Assistant server.",
                        symbolName: "house.fill",
                        accent: UIColor(red: 0.09, green: 0.74, blue: 0.95, alpha: 1),
                        deepLink: .dashboards
                    ),
                    keepingFiles: &keepingFiles
                ),
            ]
        }

        let summary = "\(snapshot.lightsOnCount) lights · \(snapshot.activeClimateCount) climate · \(snapshot.activeMediaCount) media"

        let specs = [
            CardSpec(
                id: "dashboards",
                eyebrow: "DASHBOARD",
                title: snapshot.dashboardTitle ?? "Dashboards",
                subtitle: snapshot.locationName,
                symbolName: "square.grid.2x2.fill",
                accent: UIColor(red: 0.01, green: 0.66, blue: 0.96, alpha: 1),
                deepLink: .dashboards
            ),
            CardSpec(
                id: "areas",
                eyebrow: "HOME STATUS",
                title: snapshot.locationName,
                subtitle: summary,
                symbolName: "house.fill",
                accent: UIColor(red: 1.0, green: 0.75, blue: 0.03, alpha: 1),
                deepLink: .areas
            ),
            CardSpec(
                id: "energy",
                eyebrow: "ENERGY",
                title: "Solar, Grid & Home",
                subtitle: "Live kWh breakdown & self-sufficiency",
                symbolName: "bolt.fill",
                accent: UIColor(red: 0.26, green: 0.63, blue: 0.28, alpha: 1),
                deepLink: .energy
            ),
            CardSpec(
                id: "cameras",
                eyebrow: "LIVE CAMERAS",
                title: "Camera Wall",
                subtitle: "\(snapshot.totalCamerasCount) cameras · Mosaic & Patrol",
                symbolName: "video.fill",
                accent: UIColor(red: 0.09, green: 0.74, blue: 0.95, alpha: 1),
                deepLink: .cameras
            ),
            CardSpec(
                id: "assist",
                eyebrow: "ASSIST",
                title: "Ask Home Assistant",
                subtitle: "Voice & text commands from Apple TV",
                symbolName: "waveform.circle.fill",
                accent: UIColor(red: 0.54, green: 0.36, blue: 0.96, alpha: 1),
                deepLink: .assist
            ),
            CardSpec(
                id: "ambient",
                eyebrow: "LIVING ROOM",
                title: "Ambient Display",
                subtitle: "Clock, weather & live home status",
                symbolName: "moon.stars.fill",
                accent: UIColor(red: 0.22, green: 0.68, blue: 0.96, alpha: 1),
                deepLink: .ambient
            ),
        ]

        return specs.map { makeItem($0, keepingFiles: &keepingFiles) }
    }

    private static func sceneItems(
        from snapshot: HATVTopShelfSnapshot,
        keepingFiles: inout Set<String>
    ) -> [TVTopShelfSectionedItem] {
        snapshot.favoriteScenes.prefix(6).map { scene in
            let isScript = scene.entityID.hasPrefix("script.")
            return makeItem(
                CardSpec(
                    id: "scene-\(scene.entityID)",
                    eyebrow: isScript ? "SCRIPT" : "SCENE",
                    title: scene.title,
                    subtitle: "Select to run",
                    symbolName: isScript ? "play.circle.fill" : "theatermasks.fill",
                    accent: UIColor(red: 1.0, green: 0.75, blue: 0.03, alpha: 1),
                    deepLink: .runScene(entityID: scene.entityID)
                ),
                keepingFiles: &keepingFiles
            )
        }
    }

    private static func cameraItems(
        from snapshot: HATVTopShelfSnapshot,
        keepingFiles: inout Set<String>
    ) -> [TVTopShelfSectionedItem] {
        snapshot.favoriteCameras.prefix(6).map { camera in
            let thumbURL = HATVTopShelfStore.cameraSnapshotFileURL(for: camera.entityID)
            return makeItem(
                CardSpec(
                    id: "camera-\(camera.entityID)",
                    eyebrow: "LIVE CAMERA",
                    title: camera.title,
                    subtitle: camera.areaName ?? "Select to open fullscreen live stream",
                    symbolName: "video.fill",
                    accent: UIColor(red: 0.09, green: 0.74, blue: 0.95, alpha: 1),
                    deepLink: .camera(entityID: camera.entityID),
                    cameraSnapshotURL: thumbURL
                ),
                keepingFiles: &keepingFiles
            )
        }
    }

    private static func makeItem(
        _ spec: CardSpec,
        keepingFiles: inout Set<String>
    ) -> TVTopShelfSectionedItem {
        let item = TVTopShelfSectionedItem(identifier: spec.id)
        item.title = spec.title
        item.imageShape = .hdtv
        let action = TVTopShelfAction(url: spec.deepLink.url)
        item.displayAction = action
        item.playAction = action
        if let imageURL = renderCardImage(spec: spec, keepingFiles: &keepingFiles) {
            item.setImageURL(imageURL, for: .screenScale1x)
            item.setImageURL(imageURL, for: .screenScale2x)
        }
        return item
    }

    private static var cacheDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("hatv-top-shelf-v2", isDirectory: true)
    }

    private static func renderCardImage(
        spec: CardSpec,
        keepingFiles: inout Set<String>
    ) -> URL? {
        // Apple tvOS `.hdtv` sectioned Top Shelf native @2x canvas (908x512pt @2x = 1816x1024px)
        let size = CGSize(width: 1816, height: 1024)
        let thumbStamp: Int64 = {
            guard let url = spec.cameraSnapshotURL,
                  let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let mod = attrs[.modificationDate] as? Date else { return 0 }
            return Int64(mod.timeIntervalSince1970)
        }()

        let hashInput = "\(spec.id)|\(spec.eyebrow)|\(spec.title)|\(spec.subtitle)|\(thumbStamp)"
        let safeID = spec.id.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "-", options: .regularExpression)
        let fileName = "\(safeID)-\(fnv1aHex(hashInput)).jpg"
        keepingFiles.insert(fileName)

        let directory = cacheDirectory
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return nil
        }

        let fileURL = directory.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            return fileURL
        }

        return autoreleasepool {
            let snapshotThumb: UIImage? = {
                guard let url = spec.cameraSnapshotURL,
                      FileManager.default.fileExists(atPath: url.path) else { return nil }
                return UIImage(contentsOfFile: url.path)
            }()

            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true

            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                let cg = context.cgContext

                if let snapshotThumb, snapshotThumb.size.width > 0, snapshotThumb.size.height > 0 {
                    let scale = max(size.width / snapshotThumb.size.width, size.height / snapshotThumb.size.height)
                    let drawW = snapshotThumb.size.width * scale
                    let drawH = snapshotThumb.size.height * scale
                    let drawRect = CGRect(
                        x: (size.width - drawW) * 0.5,
                        y: (size.height - drawH) * 0.5,
                        width: drawW,
                        height: drawH
                    )
                    UIColor.black.setFill()
                    cg.fill(CGRect(origin: .zero, size: size))
                    snapshotThumb.draw(in: drawRect)

                    let scrimColors = [
                        UIColor.black.withAlphaComponent(0.10).cgColor,
                        UIColor.black.withAlphaComponent(0.86).cgColor,
                    ] as CFArray
                    if let scrim = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: scrimColors, locations: [0.25, 1.0]) {
                        cg.drawLinearGradient(
                            scrim,
                            start: CGPoint(x: 0, y: 0),
                            end: CGPoint(x: 0, y: size.height),
                            options: []
                        )
                    }
                } else {
                    let colors = [
                        UIColor(red: 0.05, green: 0.10, blue: 0.18, alpha: 1).cgColor,
                        UIColor(red: 0.02, green: 0.05, blue: 0.09, alpha: 1).cgColor,
                    ] as CFArray
                    if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                        cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
                    }

                    let glowCenter = CGPoint(x: size.width * 0.84, y: size.height * 0.20)
                    let glowColors = [spec.accent.withAlphaComponent(0.42).cgColor, UIColor.clear.cgColor] as CFArray
                    if let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0, 1]) {
                        cg.drawRadialGradient(glow, startCenter: glowCenter, startRadius: 16, endCenter: glowCenter, endRadius: 820, options: [])
                    }
                }

                let symbolConfig = UIImage.SymbolConfiguration(pointSize: 136, weight: .semibold)
                if let symbol = UIImage(systemName: spec.symbolName, withConfiguration: symbolConfig)?
                    .withTintColor(spec.accent, renderingMode: .alwaysOriginal) {
                    symbol.draw(in: CGRect(x: 120, y: 116, width: 168, height: 168))
                }

                let eyebrowAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 44, weight: .bold),
                    .foregroundColor: spec.accent,
                    .kern: 1.8,
                ]
                NSString(string: spec.eyebrow).draw(at: CGPoint(x: 120, y: 500), withAttributes: eyebrowAttrs)

                let titleAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 104, weight: .bold),
                    .foregroundColor: UIColor.white,
                ]
                NSString(string: spec.title).draw(
                    in: CGRect(x: 120, y: 568, width: size.width - 240, height: 210),
                    withAttributes: titleAttrs
                )

                let subtitleAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 54, weight: .medium),
                    .foregroundColor: UIColor.white.withAlphaComponent(0.82),
                ]
                NSString(string: spec.subtitle).draw(
                    in: CGRect(x: 120, y: 792, width: size.width - 240, height: 150),
                    withAttributes: subtitleAttrs
                )
            }

            guard let data = image.jpegData(compressionQuality: 0.90) else { return nil }
            do {
                try data.write(to: fileURL, options: .atomic)
                return fileURL
            } catch {
                return nil
            }
        }
    }

    private static func pruneStaleImages(keeping validNames: Set<String>) {
        let directory = cacheDirectory
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else { return }
        for entry in entries where !validNames.contains(entry.lastPathComponent) {
            try? FileManager.default.removeItem(at: entry)
        }
    }

    private static func fnv1aHex(_ text: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }
}
