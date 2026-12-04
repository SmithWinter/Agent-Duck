import SwiftUI
import WidgetKit

/// The widget extension's entry point. The bundle is what makes the `.appex`
/// loadable; it holds the one widget Agent Duck ships.
@main
struct VibeduckWidgetBundle: WidgetBundle {
    var body: some Widget {
        ConversionWidget()
    }
}
