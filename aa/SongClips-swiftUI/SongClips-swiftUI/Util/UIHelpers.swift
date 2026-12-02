//
//  UIHelpers.swift
//  SongClips4
//
//  Colors, bundle images, alerts and browser links shared by the SwiftUI screens.
//

import Observation
import SwiftUI
import UIKit

extension Color {
    /// Green used for the "add" row and the current song title.
    static let songClipsGreen = Color(red: 4.0 / 255.0, green: 143.0 / 255.0, blue: 1.0 / 255.0)
    /// Background of the player's control bars.
    static let controlBar = Color(white: 0.25)
}

extension UIDevice {
    static var isPad: Bool { current.userInterfaceIdiom == .pad }
}

/// A message to show in an alert.
struct AppAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String?
}

/// Alerts raised by model code; the root view presents `current`.
@Observable
final class Alerts {
    static let shared = Alerts()

    var current: AppAlert?

    static func show(_ message: String?, title: String?) {
        appLog.info("Alert: \(title ?? "", privacy: .public) \(message ?? "", privacy: .public)")
        shared.current = AppAlert(title: title ?? "", message: message)
    }

    static func showError(_ message: String) {
        show(message, title: "Error")
    }
}

/// Open a web address in the user's browser.
func openInBrowser(_ urlString: String?) {
    guard let urlString, let url = URL(string: urlString) else {
        appLog.error("openInBrowser: bad url \(urlString ?? "nil", privacy: .public)")
        return
    }
    UIApplication.shared.open(url)
}

/// Transport-bar button: an SF Symbol in white, dimmed while pressed.
struct IconButtonStyle: ButtonStyle {
    var height: CGFloat = 50

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

/// Plain text button with a simple outline border.
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(.white, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

/// Two-line navigation title: song label over details.
struct TitleView: View {
    let top: String
    let bottom: String

    var body: some View {
        VStack(spacing: 0) {
            Text(top)
                .font(.custom("Helvetica-Bold", size: 18))
            Text(bottom)
                .font(.custom("Helvetica", size: 14))
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .padding(.horizontal, 8)
        .frame(maxWidth: UIDevice.isPad ? 688 : 240)
        .background(Color(white: 0.667), in: RoundedRectangle(cornerRadius: 4))
    }
}

extension View {
    /// Black, opaque navigation bar, as in SongClips3.
    func songClipsNavigationBar() -> some View {
        toolbarBackground(.black, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}
