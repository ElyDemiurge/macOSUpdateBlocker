import SwiftUI

struct UpdatePolicyView: View {
    @Bindable var viewModel: AppViewModel

    @State private var showRawInspector = false
    @State private var pendingSecurityToggle: SecurityToggleTarget?

    private enum SecurityToggleTarget {
        case configData
        case criticalUpdate
    }

    var body: some View {
        Form {
            Section(LocalizedStringKey("section.system_updates")) {
                policyToggle(
                    titleKey: "policy.block_auto_check.title",
                    subtitleKey: "policy.block_auto_check.desc",
                    isOn: $viewModel.draftPolicy.blockAutomaticCheck
                )
                policyToggle(
                    titleKey: "policy.block_auto_download.title",
                    subtitleKey: "policy.block_auto_download.desc",
                    isOn: $viewModel.draftPolicy.blockAutomaticDownload
                )
                policyToggle(
                    titleKey: "policy.block_auto_install.title",
                    subtitleKey: "policy.block_auto_install.desc",
                    isOn: $viewModel.draftPolicy.blockAutomaticMacOSInstall
                )
            }
            .disabled(viewModel.isBusy)

            Section(LocalizedStringKey("section.security_updates")) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(LocalizedStringKey("policy.keep_config_data.title"))
                                .font(.body.weight(.medium))
                            StatusBadgePill(text: String(localized: "badge.recommended"), color: .green)
                        }
                        Text(LocalizedStringKey("policy.keep_config_data.desc"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { viewModel.draftPolicy.configDataInstall },
                            set: { newValue in
                                if newValue {
                                    viewModel.draftPolicy.configDataInstall = true
                                } else {
                                    pendingSecurityToggle = .configData
                                }
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(.green)
                }

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(LocalizedStringKey("policy.keep_critical.title"))
                                .font(.body.weight(.medium))
                            StatusBadgePill(text: String(localized: "badge.recommended"), color: .green)
                        }
                        Text(LocalizedStringKey("policy.keep_critical.desc"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { viewModel.draftPolicy.criticalUpdateInstall },
                            set: { newValue in
                                if newValue {
                                    viewModel.draftPolicy.criticalUpdateInstall = true
                                } else {
                                    pendingSecurityToggle = .criticalUpdate
                                }
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(.green)
                }
            }
            .disabled(viewModel.isBusy)

            Section(LocalizedStringKey("section.appstore_updates")) {
                policyToggle(
                    titleKey: "policy.block_appstore.title",
                    subtitleKey: "policy.block_appstore.desc",
                    isOn: $viewModel.draftPolicy.blockAppStoreAutoUpdate
                )
            }
            .disabled(viewModel.isBusy)

            Section {
                DisclosureGroup(
                    String(localized: "section.raw_plist"),
                    isExpanded: $showRawInspector
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(viewModel.plistEntries) { entry in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(entry.domain) · \(entry.key)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                if entry.isForcedByMDM {
                                    StatusBadgePill(text: "MDM", color: .purple)
                                }
                                Spacer()
                                Text(entry.rawValueDescription)
                                    .font(.caption.monospaced().weight(.semibold))
                                    .textSelection(.enabled)
                            }
                            if entry.id != viewModel.plistEntries.last?.id {
                                Divider()
                            }
                        }
                    }
                    .padding(.top, 8)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(LocalizedStringKey("nav.policy"))
        .confirmationDialog(
            String(localized: "confirm.disable_security.title"),
            isPresented: Binding(
                get: { pendingSecurityToggle != nil },
                set: { if !$0 { pendingSecurityToggle = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(String(localized: "action.confirm"), role: .destructive) {
                switch pendingSecurityToggle {
                case .configData:
                    viewModel.draftPolicy.configDataInstall = false
                case .criticalUpdate:
                    viewModel.draftPolicy.criticalUpdateInstall = false
                case .none:
                    break
                }
                pendingSecurityToggle = nil
            }
            Button(String(localized: "action.cancel"), role: .cancel) {
                pendingSecurityToggle = nil
            }
        } message: {
            Text(LocalizedStringKey("confirm.disable_security.message"))
        }
    }

    private func policyToggle(titleKey: String, subtitleKey: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(LocalizedStringKey(titleKey))
                    .font(.body.weight(.medium))
                Text(LocalizedStringKey(subtitleKey))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}
