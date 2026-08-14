import SwiftUI

struct AboutSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        AboutView(
            metadata: model.metadata,
            diagnostics: { model.diagnosticsReport() }
        )
    }
}
