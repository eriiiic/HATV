import CoreImage.CIFilterBuiltins
import HATVDesignSystem
import HATVModels
import HATVNetworking
import SwiftUI
import UIKit

/// Displays the live QR code and 6-digit PIN hosted by `LocalPairingServer` so the user
/// can authenticate from their iPhone over the local network.
struct PairingQRCardView: View {
    private static let ciContext = CIContext()

    let pairingServer: LocalPairingServer
    let selectedServer: DiscoveredServer?
    let isConnecting: Bool

    var body: some View {
        HATVGlassPanel(tint: .haAccent, padding: 34) {
            VStack(spacing: 24) {
                HStack {
                    Label("Sign In with iPhone", systemImage: "iphone.radiowaves.left.and.right")
                        .font(HATypography.cardTitle)
                    Spacer()
                    if !pairingServer.pinCode.isEmpty {
                        HATVStatusPill(title: "PIN \(pairingServer.pinCode)", symbolName: "lock.fill", tint: .haAccent)
                    }
                }

                if isConnecting {
                    VStack(spacing: 18) {
                        ProgressView()
                            .scaleEffect(1.4)
                            .tint(Color.haAccent)
                        Text("Connecting to Home Assistant…")
                            .font(HATypography.cardTitle)
                    }
                    .frame(width: 280, height: 280)
                } else if let pairingURL = pairingServer.pairingURL,
                          let qrImage = generateQRCode(from: pairingURL.absoluteString) {
                    VStack(spacing: 16) {
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 270, height: 270)
                            .padding(18)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .accessibilityLabel("Pairing QR Code for \(pairingURL.host ?? "Apple TV"), PIN \(pairingServer.pinCode)")

                        Text(pairingURL.absoluteString)
                            .font(.caption.monospaced())
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                    }
                } else if let error = pairingServer.lastError {
                    VStack(spacing: 12) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.largeTitle)
                            .foregroundStyle(Color.haWarning)
                        Text(error)
                            .font(HATypography.callout)
                            .foregroundStyle(Color.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(height: 280)
                } else {
                    ProgressView("Starting local pairing…")
                        .frame(height: 280)
                }

                VStack(alignment: .leading, spacing: 10) {
                    if let selectedServer {
                        Label("Signs in to \(selectedServer.name)", systemImage: "checkmark.seal.fill")
                            .font(HATypography.callout)
                            .foregroundStyle(Color.haSuccess)
                    }

                    PairingStepRow(number: 1, text: "Scan the code with your iPhone Camera, on the same Wi-Fi.")
                    PairingStepRow(number: 2, text: "Check the PIN matches, then sign in to Home Assistant.")
                    PairingStepRow(number: 3, text: "Apple TV connects on its own.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private struct PairingStepRow: View {
        let number: Int
        let text: String

        var body: some View {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(number)")
                    .font(HATypography.captionBold)
                    .monospacedDigit()
                    .foregroundStyle(Color.haAccent)
                    .frame(width: 22, alignment: .leading)
                Text(text)
                    .font(HATypography.caption)
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func generateQRCode(from string: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"

        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = Self.ciContext.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

#Preview {
    ZStack {
        HATVAmbientBackground()
        PairingQRCardView(
            pairingServer: LocalPairingServer(),
            selectedServer: nil,
            isConnecting: false
        )
        .frame(width: 560)
    }
}
