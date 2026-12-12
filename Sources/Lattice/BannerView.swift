import SwiftUI

/// The bar at the top of the window for problems (spec §7): what failed and why,
/// Retry when it can run again, and a close button. It stays until dismissed or fixed.
struct BannerView: View {
    @Environment(AppModel.self) private var model
    let banner: Banner

    var body: some View {
        HStack(alignment: .center, spacing: Space.md) {
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .font(.title3)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(banner.title)
                    .font(.callout.weight(.semibold))
                Text(banner.message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .textSelection(.enabled)
            }
            Spacer(minLength: Space.md)
            if let retry = banner.retry {
                Button("Retry") {
                    model.banner = nil
                    retry()
                }
            }
            Button("Dismiss", systemImage: "xmark") { model.banner = nil }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Dismiss")
        }
        .padding(.horizontal, Space.lg)
        .padding(.vertical, Space.sm)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityElement(children: .contain)
        .gridArea("banner")
    }
}

extension View {
    /// Shows the model's banner above this view's content.
    func banner() -> some View {
        modifier(BannerInset())
    }
}

private struct BannerInset: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            if let banner = model.banner { BannerView(banner: banner) }
        }
    }
}
