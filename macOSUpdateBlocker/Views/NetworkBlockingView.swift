import SwiftUI

struct NetworkBlockingView: View {
    @Bindable var viewModel: AppViewModel

    @State private var customDomainInput: String = ""
    @State private var customDomainFeedbackKey: String?
    @State private var showPreviewSheet: Bool = false
    @State private var showHighImpactConfirm: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                InfoBannerView(
                    icon: "exclamationmark.triangle.fill",
                    tint: .orange,
                    title: String(localized: "network.banner.title"),
                    message: String(localized: "network.banner.body")
                )

                presetGroupsSection

                customDomainsSection

                managementOptionsSection
            }
            .padding(24)
        }
        .navigationTitle(LocalizedStringKey("nav.network"))
        .sheet(isPresented: $showPreviewSheet) {
            hostsPreviewSheet
        }
        .confirmationDialog(
            String(localized: "confirm.enable_high_impact.title"),
            isPresented: $showHighImpactConfirm,
            titleVisibility: .visible
        ) {
            Button(String(localized: "action.confirm"), role: .destructive) {
                viewModel.toggleHostsGroup(.mobileAsset, enabled: true)
            }
            Button(String(localized: "action.cancel"), role: .cancel) {}
        } message: {
            Text(LocalizedStringKey("confirm.enable_high_impact.message"))
        }
    }

    private var presetGroupsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LocalizedStringKey("network.section.groups"))
                .font(.headline)
                .padding(.horizontal, 4)

            LiquidGlassCard(cornerRadius: 18) {
                VStack(spacing: 16) {
                    ForEach(HostsRuleGroupID.allCases) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 8) {
                                        Text(LocalizedStringKey(group.titleKey))
                                            .font(.body.weight(.semibold))
                                        if group.isHighImpact {
                                            StatusBadgePill(
                                                text: String(localized: "badge.high_impact"),
                                                color: .orange
                                            )
                                        }
                                    }
                                    Text(LocalizedStringKey(group.descriptionKey))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Toggle(
                                    "",
                                    isOn: Binding(
                                        get: { viewModel.draftNetwork.enabledGroups.contains(group) },
                                        set: { newValue in
                                            if group.isHighImpact && newValue {
                                                showHighImpactConfirm = true
                                            } else {
                                                viewModel.toggleHostsGroup(group, enabled: newValue)
                                            }
                                        }
                                    )
                                )
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .tint(group.isHighImpact ? .orange : .accentColor)
                                .disabled(viewModel.isBusy)
                            }

                            domainTagList(group.domains)
                        }

                        if group != HostsRuleGroupID.allCases.last {
                            Divider()
                        }
                    }
                }
            }
        }
    }

    private var customDomainsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LocalizedStringKey("network.section.custom"))
                .font(.headline)
                .padding(.horizontal, 4)

            LiquidGlassCard(cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        TextField(
                            String(localized: "network.custom.placeholder"),
                            text: $customDomainInput
                        )
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: customDomainInput) { _, _ in
                            customDomainFeedbackKey = nil
                        }
                        .onSubmit(submitCustomDomain)

                        Button(String(localized: "network.custom.add")) {
                            submitCustomDomain()
                        }
                        .buttonStyle(.glass)
                        .disabled(viewModel.isBusy || customDomainInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if let feedbackKey = customDomainFeedbackKey {
                        Text(LocalizedStringKey(feedbackKey))
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    if viewModel.draftNetwork.customDomains.isEmpty {
                        Text(LocalizedStringKey("network.custom.empty"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(viewModel.draftNetwork.customDomains, id: \.self) { domain in
                                HStack {
                                    Text(domain)
                                        .font(.callout.monospaced())
                                    Spacer()
                                    Button {
                                        viewModel.removeCustomDomain(domain)
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(viewModel.isBusy)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
            }
        }
    }

    private var managementOptionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LocalizedStringKey("network.section.options"))
                .font(.headline)
                .padding(.horizontal, 4)

            LiquidGlassCard(cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(LocalizedStringKey("network.flush_dns.title"))
                                .font(.body.weight(.medium))
                            Text(LocalizedStringKey("network.flush_dns.desc"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: $viewModel.draftNetwork.flushDNSCache)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider()

                    HStack(spacing: 12) {
                        Button {
                            showPreviewSheet = true
                        } label: {
                            Label(String(localized: "network.preview_button"), systemImage: "doc.text.magnifyingglass")
                        }
                        .buttonStyle(.glass)

                        if viewModel.hasBackupFiles {
                            Button {
                                viewModel.openBackupFolder()
                            } label: {
                                Label(String(localized: "network.open_backups_button"), systemImage: "folder")
                            }
                            .buttonStyle(.glass)
                        }

                        Button(role: .destructive) {
                            viewModel.stageClearAllHostsRules()
                        } label: {
                            Text(LocalizedStringKey("network.clear_all_button"))
                        }
                        .buttonStyle(.glass)
                        .disabled(viewModel.isBusy || viewModel.draftNetwork.activeDomainCount == 0)
                    }
                }
            }
        }
    }

    private var hostsPreviewSheet: some View {
        let previewText = viewModel.managedHostsPreview()

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(LocalizedStringKey("network.preview.title"))
                    .font(.title3.weight(.semibold))
                Spacer()
                Button(String(localized: "action.close")) {
                    showPreviewSheet = false
                }
                .buttonStyle(.glass)
            }

            if previewText.isEmpty {
                ContentUnavailableView(
                    String(localized: "network.preview.empty"),
                    systemImage: "checkmark.circle"
                )
            } else {
                ScrollView {
                    Text(previewText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(14)
                }
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(20)
        .frame(minWidth: 520, minHeight: 340)
    }

    private func domainTagList(_ domains: [String]) -> some View {
        let columns = [GridItem(.adaptive(minimum: 180), spacing: 6, alignment: .leading)]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(domains, id: \.self) { domain in
                Text(domain)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
    }

    private func submitCustomDomain() {
        switch viewModel.addCustomDomain(customDomainInput) {
        case .added:
            customDomainInput = ""
            customDomainFeedbackKey = nil
        case .alreadyInCustomList:
            customDomainFeedbackKey = "network.custom.duplicate"
        case .alreadyCoveredByEnabledGroup:
            customDomainFeedbackKey = "network.custom.covered_by_group"
        case .invalidFormat:
            customDomainFeedbackKey = "network.custom.invalid"
        }
    }
}
