import SwiftUI

struct MainSplitView: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detailContent
                .overlay(alignment: .top) {
                    if let toast = viewModel.toast {
                        ToastBannerView(message: toast) {
                            withAnimation(.snappy) {
                                viewModel.toast = nil
                            }
                        }
                        .padding(.top, 12)
                        .padding(.horizontal, 20)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if viewModel.hasPendingChanges {
                        pendingChangesBar
                            .padding(.horizontal, 20)
                            .padding(.bottom, 16)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.snappy, value: viewModel.hasPendingChanges)
                .animation(.snappy, value: viewModel.toast)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    viewModel.requestRefresh()
                } label: {
                    Label(String(localized: "action.refresh"), systemImage: "arrow.clockwise")
                }
                .disabled(viewModel.isBusy)
            }
        }
        .confirmationDialog(
            String(localized: "confirm.refresh_discard.title"),
            isPresented: $viewModel.showRefreshDiscardConfirm,
            titleVisibility: .visible
        ) {
            Button(String(localized: "action.discard_and_refresh"), role: .destructive) {
                Task { await viewModel.refreshAll(showToast: true) }
            }
            Button(String(localized: "action.cancel"), role: .cancel) {}
        } message: {
            Text(LocalizedStringKey("confirm.refresh_discard.message"))
        }
    }

    private var sidebar: some View {
        List(NavigationSection.allCases, selection: $viewModel.selectedSection) { section in
            NavigationLink(value: section) {
                HStack {
                    Label(LocalizedStringKey(section.titleKey), systemImage: section.systemImage)
                    Spacer()
                    if section == .network && viewModel.liveNetwork.activeDomainCount > 0 {
                        Text("\(viewModel.liveNetwork.activeDomainCount)")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 195, ideal: 215, max: 250)
        .safeAreaInset(edge: .bottom) {
            let status = viewModel.overallProtectionStatus
            HStack(spacing: 8) {
                Circle()
                    .fill(status.tintColor)
                    .frame(width: 8, height: 8)
                Text(LocalizedStringKey(status.shortLabelKey))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: Capsule())
            .padding(12)
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch viewModel.selectedSection {
        case .overview:
            OverviewView(viewModel: viewModel)
        case .policy:
            UpdatePolicyView(viewModel: viewModel)
        case .network:
            NetworkBlockingView(viewModel: viewModel)
        case .badgeCache:
            BadgeAndCacheView(viewModel: viewModel)
        case .profiles:
            ProfileDeferralView(viewModel: viewModel)
        }
    }

    private var pendingChangesBar: some View {
        HStack(spacing: 14) {
            Image(systemName: "lock.shield.fill")
                .font(.title3)
                .foregroundStyle(.blue)

            VStack(alignment: .leading, spacing: 2) {
                Text(
                    String(
                        format: String(localized: "unsaved.changes.format"),
                        Int64(viewModel.pendingChangesCount)
                    )
                )
                .font(.subheadline.weight(.semibold))

                Text(LocalizedStringKey("unsaved.auth_hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(String(localized: "action.discard_changes")) {
                viewModel.discardDraftChanges()
            }
            .buttonStyle(.glass)
            .disabled(viewModel.isBusy)

            Button {
                Task { await viewModel.applyDraftChanges() }
            } label: {
                if viewModel.isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .padding(.horizontal, 8)
                } else {
                    Label(String(localized: "action.apply_changes"), systemImage: "checkmark.shield")
                }
            }
            .buttonStyle(.glassProminent)
            .disabled(viewModel.isBusy)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 16, y: 6)
    }
}
