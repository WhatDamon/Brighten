public enum OSDDismissalAction {
    case preserve
    case cancel
    case restart
}

public enum OSDDismissalPolicy {
    public static func action(
        isVisible: Bool,
        isPinned: Bool,
        isHovered: Bool,
        isEditing: Bool
    ) -> OSDDismissalAction {
        // An already fading panel must retain its pending orderOut cleanup.
        guard isVisible else { return .preserve }
        return isPinned || isHovered || isEditing ? .cancel : .restart
    }
}
