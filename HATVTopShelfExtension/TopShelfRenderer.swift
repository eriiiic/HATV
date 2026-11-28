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
    }

    static func makeContent(from snapshot: HATVTopShelfSnapshot?) -> TVTopShelfSectionedContent {
        let quickSection = TVTopShelfItemCollection(items: quickAccessItems(from: snapshot))
        quickSection.title = "Home Assistant"

        var sections: [TVTopShelfItemCollection<TVTopShelfSectionedItem>] = [quickSection]

        if let snapshot, !snapshot.favoriteCameras.isEmpty {
            let cameraSection = TVTopShelfItemCollection(items: cameraItems(from: snapshot))
            cameraSection.title = "Favorite Cameras"
            sections.append(cameraSection)
        }

        return TVTopShelfSectionedContent(sections: sections)
    }

    private static func quickAccessItems(from snapshot: HATVTopShelfSnapshot?) -> [TVTopShelfSectionedItem] {
        guard let snapshot else {
            return [
                makeItem(
                    CardSpec(
                        id: "onboarding",
                        eyebrow: "HOME ASSISTANT",
                        title: "Connect Your Home",
                        subtitle: "Open HATV to pair with your Home Assistant server.",
                        symbolName: "house.fill",
                        accent: UIColor(red: 0.0, green: 0.60, blue: 0.78, alpha: 1),
                        deepLink: .dashboards
                    )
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
                accent: UIColor(red: 0.0, green: 0.60, blue: 0.78, alpha: 1),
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
                id: "cameras",
                eyebrow: "LIVE CAMERAS",
                title: "Camera Wall",
                subtitle: "\(snapshot.totalCamerasCount) cameras available",
                symbolName: "video.fill",
                accent: UIColor(red: 0.09, green: 0.74, blue: 0.95, alpha: 1),
                deepLink: .cameras
            ),
            CardSpec(
                id: "assist",
                eyebrow: "ASSIST",
                title: "Ask Home Assistant",
                subtitle: "Run voice or text commands from Apple TV",
                symbolName: "waveform.circle.fill",
                accent: UIColor(red: 0.54, green: 0.36, blue: 0.96, alpha: 1),
                deepLink: .assist
            ),
        ]

        return specs.map(makeItem)
    }

    private static func cameraItems(from snapshot: HATVTopShelfSnapshot) -> [TVTopShelfSectionedItem] {
        snapshot.favoriteCameras.prefix(4).map { camera in
            makeItem(
                CardSpec(
                    id: "camera-\(camera.entityID)",
                    eyebrow: "LIVE",
                    title: camera.title,
                    subtitle: camera.areaName ?? "Tap to open fullscreen",
                    symbolName: "video.fill",
                    accent: UIColor(red: 0.09, green: 0.74, blue: 0.95, alpha: 1),
                    deepLink: .camera(entityID: camera.entityID)
                )
            )
        }
    }

    private static func makeItem(_ spec: CardSpec) -> TVTopShelfSectionedItem {
        let item = TVTopShelfSectionedItem(identifier: spec.id)
        item.title = spec.title
        item.imageShape = .hdtv
        item.displayAction = TVTopShelfAction(url: spec.deepLink.url)
        item.playAction = TVTopShelfAction(url: spec.deepLink.url)
        if let imageURL = renderCardImage(spec: spec) {
            item.setImageURL(imageURL, for: .screenScale1x)
            item.setImageURL(imageURL, for: .screenScale2x)
        }
        return item
    }

    private static func renderCardImage(spec: CardSpec) -> URL? {
        let size = CGSize(width: 960, height: 540)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let rect = CGRect(origin: .zero, size: size)

            let colors = [
                UIColor(red: 0.04, green: 0.09, blue: 0.16, alpha: 1).cgColor,
                UIColor(red: 0.02, green: 0.05, blue: 0.09, alpha: 1).cgColor,
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }

            let glowCenter = CGPoint(x: size.width * 0.85, y: size.height * 0.18)
            let glowColors = [spec.accent.withAlphaComponent(0.38).cgColor, UIColor.clear.cgColor] as CFArray
            if let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0, 1]) {
                cg.drawRadialGradient(glow, startCenter: glowCenter, startRadius: 10, endCenter: glowCenter, endRadius: 420, options: [])
            }

            let symbolConfig = UIImage.SymbolConfiguration(pointSize: 78, weight: .semibold)
            if let symbol = UIImage(systemName: spec.symbolName, withConfiguration: symbolConfig)?
                .withTintColor(spec.accent, renderingMode: .alwaysOriginal) {
                symbol.draw(in: CGRect(x: 68, y: 68, width: 96, height: 96))
            }

            let eyebrowAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 24, weight: .bold),
                .foregroundColor: spec.accent,
            ]
            NSString(string: spec.eyebrow).draw(at: CGPoint(x: 68, y: 248), withAttributes: eyebrowAttrs)

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 58, weight: .bold),
                .foregroundColor: UIColor.white,
            ]
            NSString(string: spec.title).draw(
                in: CGRect(x: 68, y: 288, width: size.width - 136, height: 110),
                withAttributes: titleAttrs
            )

            let subtitleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 30, weight: .medium),
                .foregroundColor: UIColor.white.withAlphaComponent(0.76),
            ]
            NSString(string: spec.subtitle).draw(
                in: CGRect(x: 68, y: 408, width: size.width - 136, height: 80),
                withAttributes: subtitleAttrs
            )
        }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hatv-top-shelf", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let safeID = spec.id.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "-", options: .regularExpression)
        let fileURL = directory.appendingPathComponent("\(safeID).png")
        guard let data = image.pngData() else { return nil }
        try? data.write(to: fileURL, options: .atomic)
        return fileURL
    }
}
