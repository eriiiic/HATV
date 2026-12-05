import HATVDesignSystem
import HATVModels
import SwiftUI
import UIKit

/// Full-screen Multi-Camera Live Mosaic supporting `2×2` Quad Live, `1+3` Spotlight, `3×2`, and `3×3`
/// security matrix layouts, audio-follows-focus, 350ms debounced focus streaming, pagination, and auto-page cycling.
struct CameraMosaicView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let presentation: AppStore.MosaicPresentation
    @Bindable var store: AppStore

    @State private var layout: CameraMosaicLayout
    @State private var orderedIDs: [String]
    @State private var currentPage: Int = 0
    @State private var audioFollowsFocus = false
    @State private var isAutoCyclingPages = false
    @State private var showControlsBar = true
    @State private var debouncedFocusedCameraID: String?
    @FocusState private var focusedCameraID: String?

    init(presentation: AppStore.MosaicPresentation, store: AppStore) {
        self.presentation = presentation
        self.store = store
        _layout = State(initialValue: presentation.initialLayout)
        _orderedIDs = State(initialValue: presentation.cameraIDs)
    }

    private var pageCount: Int {
        let cap = max(1, layout.capacityPerPage)
        return max(1, Int(ceil(Double(orderedIDs.count) / Double(cap))))
    }

    private var currentPageCameraIDs: [String] {
        let cap = max(1, layout.capacityPerPage)
        let safePage = min(max(0, currentPage), pageCount - 1)
        let start = safePage * cap
        let end = min(orderedIDs.count, start + cap)
        guard start < end else { return [] }
        return Array(orderedIDs[start..<end])
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            VStack(spacing: 12) {
                if showControlsBar {
                    mosaicToolbar
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                mosaicGrid
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 24)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: showControlsBar)
        .onPlayPauseCommand {
            showControlsBar.toggle()
        }
        .task(id: focusedCameraID) {
            guard let target = focusedCameraID else {
                debouncedFocusedCameraID = nil
                return
            }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            debouncedFocusedCameraID = target
        }
        .task(id: isAutoCyclingPages) {
            guard isAutoCyclingPages, pageCount > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled else { break }
                currentPage = (currentPage + 1) % pageCount
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private var mosaicToolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: layout.symbolName)
                    .foregroundStyle(Color.haAccent)
                Text("Camera Mosaic")
                    .font(HATypography.cardTitle)
                if pageCount > 1 {
                    Text("· Page \(currentPage + 1)/\(pageCount)")
                        .font(HATypography.caption)
                        .foregroundStyle(Color.secondary)
                }
            }

            Spacer()

            ForEach(CameraMosaicLayout.allCases, id: \.self) { candidate in
                Button {
                    layout = candidate
                    currentPage = 0
                    store.setPreferredMosaicLayout(candidate)
                } label: {
                    Label(candidate.title, systemImage: candidate.symbolName)
                }
                .buttonStyle(HAPillButtonStyle(isSelected: layout == candidate, tint: .haPrimary))
            }

            Button {
                audioFollowsFocus.toggle()
            } label: {
                Label(
                    audioFollowsFocus ? "Audio: Focused" : "Muted",
                    systemImage: audioFollowsFocus ? "speaker.wave.2.fill" : "speaker.slash.fill"
                )
            }
            .buttonStyle(HAPillButtonStyle(isSelected: audioFollowsFocus, tint: .haAccent))

            if pageCount > 1 {
                Button {
                    currentPage = (currentPage - 1 + pageCount) % pageCount
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(HAPillButtonStyle())
                .accessibilityLabel("Previous Camera Page")

                Button {
                    currentPage = (currentPage + 1) % pageCount
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(HAPillButtonStyle())
                .accessibilityLabel("Next Camera Page")

                Button {
                    isAutoCyclingPages.toggle()
                } label: {
                    Label("Cycle", systemImage: "repeat")
                }
                .buttonStyle(HAPillButtonStyle(isSelected: isAutoCyclingPages, tint: .haPrimary))
            }

            Button {
                dismiss()
            } label: {
                Label("Close", systemImage: "xmark")
            }
            .buttonStyle(HAPillButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(red: 0.10, green: 0.11, blue: 0.13).opacity(0.94), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .focusSection()
    }

    @ViewBuilder
    private var mosaicGrid: some View {
        let cameras = currentPageCameraIDs

        switch layout {
        case .spotlight1Plus3 where cameras.count >= 2:
            GeometryReader { geo in
                let spacing: CGFloat = 12
                let primaryWidth = (geo.size.width - spacing) * 0.67
                let sideWidth = (geo.size.width - spacing) * 0.33
                let sideCameras = Array(cameras.dropFirst())
                let sideHeight = (geo.size.height - spacing * CGFloat(max(0, sideCameras.count - 1))) / CGFloat(max(1, sideCameras.count))

                HStack(spacing: spacing) {
                    mosaicCell(for: cameras[0], index: 0, isSpotlight: true)
                        .frame(width: primaryWidth, height: geo.size.height)

                    VStack(spacing: spacing) {
                        ForEach(Array(sideCameras.enumerated()), id: \.element) { offset, camID in
                            mosaicCell(
                                for: camID,
                                index: offset + 1,
                                isSpotlight: false,
                                promoteAction: {
                                    promoteCameraToFront(camID)
                                }
                            )
                            .frame(width: sideWidth, height: sideHeight)
                        }
                    }
                }
            }

        case .matrix3x2:
            fixedGrid(cameras: cameras, columns: 3, rows: 2)

        case .matrix3x3:
            fixedGrid(cameras: cameras, columns: 3, rows: 3)

        default:
            fixedGrid(cameras: cameras, columns: 2, rows: 2)
        }
    }

    private func fixedGrid(cameras: [String], columns: Int, rows: Int) -> some View {
        GeometryReader { geo in
            let spacing: CGFloat = 12
            let cellWidth = (geo.size.width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
            let cellHeight = (geo.size.height - spacing * CGFloat(rows - 1)) / CGFloat(rows)

            VStack(alignment: .leading, spacing: spacing) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: spacing) {
                        ForEach(0..<columns, id: \.self) { col in
                            let index = row * columns + col
                            if index < cameras.count {
                                mosaicCell(for: cameras[index], index: index, isSpotlight: false)
                                    .frame(width: cellWidth, height: cellHeight)
                            } else {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.white.opacity(0.03))
                                    .frame(width: cellWidth, height: cellHeight)
                            }
                        }
                    }
                }
            }
        }
    }

    private func preferredResolution(isSpotlight: Bool) -> CGSize {
        if isSpotlight {
            return CGSize(width: 1920, height: 1080)
        }
        switch layout {
        case .quad2x2, .spotlight1Plus3:
            return CGSize(width: 1280, height: 720)
        case .matrix3x2, .matrix3x3:
            return CGSize(width: 960, height: 540)
        }
    }

    private func mosaicCell(
        for cameraID: String,
        index: Int,
        isSpotlight: Bool,
        promoteAction: (() -> Void)? = nil
    ) -> some View {
        let shouldStreamLive = (index < layout.maxSimultaneousHLSStreams) || (debouncedFocusedCameraID == cameraID)
        let shouldPlayAudio = audioFollowsFocus && (focusedCameraID == cameraID)
        let openFullscreen = {
            store.presentCamera(entityID: cameraID, within: orderedIDs)
        }

        return CameraMosaicCellView(
            cameraID: cameraID,
            store: store,
            preferLiveHLS: shouldStreamLive,
            isAudioEnabled: shouldPlayAudio,
            isSpotlight: isSpotlight,
            maxStreamResolution: preferredResolution(isSpotlight: isSpotlight),
            onSelect: {
                if let promoteAction {
                    promoteAction()
                } else {
                    openFullscreen()
                }
            },
            onOpenFullscreen: openFullscreen,
            onPromoteToSpotlight: promoteAction
        )
        .focused($focusedCameraID, equals: cameraID)
    }

    private func promoteCameraToFront(_ cameraID: String) {
        let cap = max(1, layout.capacityPerPage)
        let pageStart = currentPage * cap
        guard let existingIndex = orderedIDs.firstIndex(of: cameraID),
              pageStart < orderedIDs.count else { return }
        orderedIDs.swapAt(pageStart, existingIndex)
    }
}

#Preview {
    CameraMosaicView(
        presentation: .init(
            cameraIDs: ["camera.front_door", "camera.backyard", "camera.garage", "camera.living"],
            initialLayout: .quad2x2
        ),
        store: AppStore()
    )
}
