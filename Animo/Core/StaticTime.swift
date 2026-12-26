import SwiftUI

extension EnvironmentValues {
    /// When set, views draw themselves frozen at that instant.
    /// Used by the previews and the film, which render one frame at a time.
    @Entry var staticTime: Double? = nil
}
