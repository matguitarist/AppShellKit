import SwiftUI

/// Settings > General > Language: "System (Français)", then each translation named in itself, and a Restart Now
/// button once the choice differs from what this run uses.
///
///     Section { LanguagePicker() }                         // keeps and saves the choice itself
///     Section { LanguagePicker(selection: $model.language) } // the app's model saves it (language.apply())
public struct LanguagePicker: View {
    private let external: Binding<AppLanguage>?
    @State private var own = AppLanguage.current

    /// The picker keeps the choice and saves it as it changes.
    public init() {
        external = nil
    }

    /// The app keeps the choice; call `apply()` when it changes.
    public init(selection: Binding<AppLanguage>) {
        external = selection
    }

    private var selection: Binding<AppLanguage> {
        external ?? Binding(get: { own }, set: { new in
            own = new
            new.apply()
        })
    }

    public var body: some View {
        Picker(selection: selection) {
            Text("System (\(AppLanguage.systemName))", bundle: .module).tag(AppLanguage.system)
            ForEach(AppLanguage.available, id: \.self) { language in
                Text(verbatim: language.name).tag(language)
            }
        } label: {
            Text("Language", bundle: .module)
        }
        if selection.wrappedValue != AppLanguage.atLaunch {
            HStack {
                Text("The new language applies after a restart.", bundle: .module)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    AppLanguage.relaunch()
                } label: {
                    Text("Restart Now", bundle: .module)
                }
            }
        }
    }
}
