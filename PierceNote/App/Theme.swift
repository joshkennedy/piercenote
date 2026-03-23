import SwiftUI

/// Centralized design tokens (Clearly pattern).
/// All colors use system semantic colors for automatic dark/light mode.
enum Theme {
    // MARK: - Spacing (8pt grid)

    static let spacingXS: CGFloat = 4
    static let spacingSM: CGFloat = 8
    static let spacingMD: CGFloat = 16
    static let spacingLG: CGFloat = 24
    static let spacingXL: CGFloat = 32
    static let spacing2XL: CGFloat = 48

    // MARK: - Border Radius

    static let radiusSM: CGFloat = 6
    static let radiusMD: CGFloat = 10
    static let radiusLG: CGFloat = 14
    static let radiusXL: CGFloat = 20

    // MARK: - Layout

    static let sidebarWidth: CGFloat = 200
    static let inspectorWidth: CGFloat = 280
    static let minWindowWidth: CGFloat = 960
    static let minWindowHeight: CGFloat = 600
    static let minWorkspaceWidth: CGFloat = 480

    // MARK: - Status Colors

    static let statusSuccess = Color.green
    static let statusActive = Color.blue
    static let statusPending = Color.yellow
    static let statusError = Color.red
    static let statusPartial = Color.orange

    // MARK: - Convenience

    static func statusColor(for status: RecordingStatus) -> Color {
        switch status {
        case .complete: statusSuccess
        case .transcribing, .generating: statusActive
        case .pending: statusPending
        case .error: statusError
        case .completedWithErrors: statusPartial
        }
    }

    static func statusColor(for status: OutputStatus) -> Color {
        switch status {
        case .complete: statusSuccess
        case .generating: statusActive
        case .pending: statusPending
        case .error: statusError
        }
    }
}
