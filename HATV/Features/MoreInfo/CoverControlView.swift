import HATVDesignSystem
import HATVModels
import SwiftUI

/// tvOS Cover / Shade / Garage control panel with Open, Stop, Close, and position presets.
struct CoverControlView: View {
    let entity: HAEntitySnapshot
    @Bindable var store: AppStore

    private let positions = [0, 25, 50, 75, 100]

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HATVGlassPanel {
                HStack(spacing: 18) {
                    Button {
                        Task { await store.callService(domain: "cover", service: "open_cover", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Open", systemImage: "chevron.up")
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.haInfo)

                    Button {
                        Task { await store.callService(domain: "cover", service: "stop_cover", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                    }
                    .buttonStyle(.glass)

                    Button {
                        Task { await store.callService(domain: "cover", service: "close_cover", entityIDs: [entity.entityID]) }
                    } label: {
                        Label("Close", systemImage: "chevron.down")
                    }
                    .buttonStyle(.glass)

                    Spacer()

                    if let position = entity.currentPosition {
                        HATVStatusPill(title: "Position \(position)%", symbolName: "blinds.horizontal.open", tint: .haInfo)
                    }
                }
            }
            .focusSection()

            if entity.currentPosition != nil {
                HATVGlassPanel {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Set Position")
                            .font(.headline)

                        HStack(spacing: 14) {
                            ForEach(positions, id: \.self) { pos in
                                Button("\(pos)%") {
                                    Task {
                                        await store.callService(
                                            domain: "cover",
                                            service: "set_cover_position",
                                            entityIDs: [entity.entityID],
                                            data: ["position": .number(Double(pos))]
                                        )
                                    }
                                }
                                .buttonStyle(.glass)
                                .tint(entity.currentPosition == pos ? .haInfo : .clear)
                            }
                        }
                    }
                }
                .focusSection()
            }
        }
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        CoverControlView(entity: HAEntitySnapshot(entityID: "cover.blinds", state: "open", attributes: ["current_position": .number(50)]), store: AppStore())
            .padding(40)
    }
}
