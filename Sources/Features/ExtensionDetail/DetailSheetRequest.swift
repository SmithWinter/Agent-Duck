import Foundation

/// A request, from outside the main window, to open one extension's dossier. The
/// menu bar and the menu commands live outside the window tree, so they cannot
/// reach its sheet state; they post here instead and the window's recent panel
/// opens the sheet. The request is one-shot: the window clears it after opening,
/// so a click never opens the same sheet twice.
@MainActor
final class DetailSheetRequest: ObservableObject {
    static let shared = DetailSheetRequest()

    /// The record to open. Nil when nothing is waiting.
    @Published private(set) var recordID: ConversionRecord.ID?

    /// Injectable so a test drives its own instance rather than the app's.
    init(recordID: ConversionRecord.ID? = nil) {
        self.recordID = recordID
    }

    /// Posts `recordID` for the window to open, and brings that window forward —
    /// a request made from the menu bar arrives while the window may be closed.
    func request(_ recordID: ConversionRecord.ID) {
        self.recordID = recordID
        // The test host has no window of its own to bring forward.
        guard !TestHost.isRunning else { return }
        MainWindow.show()
    }

    /// Called by the window once it has opened the sheet, or when the record is
    /// gone from the history and there is nothing to open.
    func clear() {
        guard recordID != nil else { return }
        recordID = nil
    }
}
