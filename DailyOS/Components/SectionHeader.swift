import SwiftUI

struct SectionHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.dsHeadline)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: DS.Spacing.s)
            trailing()
        }
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// Large page title used at the top of each section.
struct PageHeader<Trailing: View>: View {
    let title: String
    var eyebrow: String?
    var subtitle: String?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: DS.Spacing.l) {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                if let eyebrow {
                    Text(eyebrow)
                        .font(.dsCaption)
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                }
                Text(title).font(.dsLargeTitle)
                if let subtitle {
                    Text(subtitle).font(.dsBody).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: DS.Spacing.l)
            trailing()
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, eyebrow: String? = nil, subtitle: String? = nil) {
        self.init(title: title, eyebrow: eyebrow, subtitle: subtitle) { EmptyView() }
    }
}
