import SwiftUI

struct SettingsSidebar: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        List(SettingsSection.allCases, selection: selection) { section in
            Label {
                Text(section.title)
            } icon: {
                SettingsIcon(symbol: section.symbol, color: section.color)
            }
            .tag(section)
        }
        .listStyle(.sidebar)
    }

    private var selection: Binding<SettingsSection?> {
        Binding(get: { model.selection }, set: { if let section = $0 { model.selection = section } })
    }
}

struct SettingsDetail: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var uploader: Uploader

    var body: some View {
        switch model.selection {
        case .uploads: UploadsSettingsView(uploader: uploader)
        case .remoteServer: RemoteServerSettingsView()
        }
    }
}

/// Colored rounded-square icon, like System Settings.
struct SettingsIcon: View {
    let symbol: String
    let color: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(RoundedRectangle(cornerRadius: 5).fill(color.gradient))
    }
}

/// Explanatory text under a form section.
struct Footnote: View {
    let text: String
    var isError = false

    init(_ text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(isError ? Color.red : .secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
