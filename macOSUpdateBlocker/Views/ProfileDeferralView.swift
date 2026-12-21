import SwiftUI

struct ProfileDeferralView: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                InfoBannerView(
                    icon: viewModel.mdmStatus == .enrolled ? "checkmark.seal.fill" : "info.circle.fill",
                    tint: viewModel.mdmStatus == .enrolled ? .green : .blue,
                    title: String(localized: String.LocalizationValue(viewModel.mdmStatus.titleKey)),
                    message: String(localized: String.LocalizationValue(viewModel.mdmStatus.hintKey))
                )

                VStack(alignment: .leading, spacing: 10) {
                    Text(LocalizedStringKey("profile.section.deferral"))
                        .font(.headline)
                        .padding(.horizontal, 4)

                    LiquidGlassCard(cornerRadius: 18) {
                        VStack(alignment: .leading, spacing: 18) {
                            sliderRow(
                                titleKey: "profile.major_days",
                                value: $viewModel.profileConfig.majorOSDelayDays
                            )

                            Divider()

                            sliderRow(
                                titleKey: "profile.minor_days",
                                value: $viewModel.profileConfig.minorOSDelayDays
                            )

                            Divider()

                            Toggle(
                                LocalizedStringKey("profile.include_su_payload"),
                                isOn: $viewModel.profileConfig.includeSoftwareUpdateRestrictions
                            )
                            .toggleStyle(.switch)

                            Divider()

                            HStack(spacing: 12) {
                                Button {
                                    viewModel.exportDeferralProfile()
                                } label: {
                                    Label(String(localized: "profile.export_button"), systemImage: "square.and.arrow.down")
                                }
                                .buttonStyle(.glassProminent)
                                .disabled(
                                    viewModel.profileConfig.majorOSDelayDays == 0
                                        && viewModel.profileConfig.minorOSDelayDays == 0
                                        && !viewModel.profileConfig.includeSoftwareUpdateRestrictions
                                )

                                Button {
                                    viewModel.openDeviceManagementSettings()
                                } label: {
                                    Label(String(localized: "profile.open_settings_button"), systemImage: "gearshape")
                                }
                                .buttonStyle(.glass)
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
        .navigationTitle(LocalizedStringKey("nav.profiles"))
    }

    private func sliderRow(titleKey: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(LocalizedStringKey(titleKey))
                    .font(.body.weight(.medium))
                Spacer()
                Text(String(format: String(localized: "profile.days.format"), Int64(value.wrappedValue)))
                    .font(.body.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.blue)
            }

            Slider(
                value: Binding(
                    get: { Double(value.wrappedValue) },
                    set: { value.wrappedValue = Int($0.rounded()) }
                ),
                in: 0...90,
                step: 1
            )

            HStack {
                Text("0")
                Spacer()
                Text("30")
                Spacer()
                Text("60")
                Spacer()
                Text("90")
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.tertiary)
        }
    }
}
