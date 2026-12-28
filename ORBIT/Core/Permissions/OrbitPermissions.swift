import Foundation

/// Optional macOS permissions used progressively by ORBIT modules.
public enum OrbitPermissionKind: String, CaseIterable, Identifiable, Sendable {
    case accessibility
    case screenRecording

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .accessibility: "Accessibility"
        case .screenRecording: "Screen Recording"
        }
    }

    public var rationale: String {
        switch self {
        case .accessibility:
            "Required to inspect, focus, and position individual windows across apps."
        case .screenRecording:
            "Required to capture window titles and thumbnails where macOS restricts metadata."
        }
    }
}

public enum OrbitPermissionState: String, Sendable {
    case granted
    case notGranted
    case unknown

    public var isGranted: Bool { self == .granted }

    public var displayName: String {
        switch self {
        case .granted: "Granted"
        case .notGranted: "Not granted"
        case .unknown: "Unknown"
        }
    }
}

public struct OrbitPermissionSnapshot: Equatable, Sendable {
    public let accessibility: OrbitPermissionState
    public let screenRecording: OrbitPermissionState
    public let checkedAt: Date

    public init(
        accessibility: OrbitPermissionState,
        screenRecording: OrbitPermissionState,
        checkedAt: Date = .now
    ) {
        self.accessibility = accessibility
        self.screenRecording = screenRecording
        self.checkedAt = checkedAt
    }

    public static let unknown = OrbitPermissionSnapshot(
        accessibility: .unknown,
        screenRecording: .unknown
    )

    public func state(for kind: OrbitPermissionKind) -> OrbitPermissionState {
        switch kind {
        case .accessibility: accessibility
        case .screenRecording: screenRecording
        }
    }
}
