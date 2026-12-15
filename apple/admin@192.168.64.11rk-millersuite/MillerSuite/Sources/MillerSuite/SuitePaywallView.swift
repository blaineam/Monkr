#if canImport(SwiftUI) && canImport(StoreKit)
import SwiftUI
import StoreKit

/// Type-erased view slot so apps can hand in artwork or a live preview of their paid features.
public struct AnyViewBox {
    let make: @MainActor () -> AnyView
    public init<V: View>(_ view: @autoclosure @escaping @MainActor () -> V) { make = { AnyView(view()) } }
}

extension SuiteTheme.Design {
    var fontDesign: Font.Design { switch self { case .standard: .default; case .rounded: .rounded; case .serif: .serif; case .monospaced: .monospaced } }
}
extension Color {
    init(suiteHex hex: String) {
        let (r, g, b) = SuiteTheme.rgb(hex) ?? (0, 0, 0)
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}

/// Plans offered by one app: its own Miller Suite subscriptions plus an optional one-time lifetime item.
@MainActor @Observable
public final class SuitePaywallModel {
    public enum Kind: Int, Sendable { case monthly, yearly, lifetime }
    public struct Plan: Identifiable {
        public let id: String
        public let tier: SuiteTier?             // nil for the app's own lifetime
        public let kind: Kind
        public let displayPrice: String
        public let price: Decimal
        public let trialDays: Int?
        fileprivate let product: Product
    }

    public private(set) var plans: [Plan] = []
    public private(set) var message: String?
    public private(set) var busy = false
    public private(set) var purchased = false
    public var selected: String?
    public var onPurchased: (@MainActor () async -> Void)?

    private let bundleID: String
    private let family: AppFamily
    private let lifetimeProductID: String?
    private let ownSubscriptionIDs: [String]
    /// What the app's own plans are called in the list, e.g. "Luma": "Luma Monthly", "Luma Yearly".
    public let ownName: String?

    public init(bundleID: String, family: AppFamily, lifetimeProductID: String? = nil,
                ownSubscriptionIDs: [String] = [], ownName: String? = nil) {
        self.bundleID = bundleID; self.family = family; self.lifetimeProductID = lifetimeProductID
        self.ownSubscriptionIDs = ownSubscriptionIDs; self.ownName = ownName
    }

    /// Tiers shown, best first; the yearly plan of the first tier is selected by default.
    public func load() async {
        busy = true; defer { busy = false }
        var ids = StoreKitSuiteSource.productIDs(bundleID: bundleID, family: family)
        if let l = lifetimeProductID { ids.append(l) }
        ids.append(contentsOf: ownSubscriptionIDs)
        do {
            let products = try await Product.products(for: ids)
            plans = products.compactMap { p -> Plan? in
                if p.id == lifetimeProductID { return Plan(id: p.id, tier: nil, kind: .lifetime, displayPrice: p.displayPrice, price: p.price, trialDays: nil, product: p) }
                let own = ownSubscriptionIDs.contains(p.id)
                guard own || SuiteProductID.parse(p.id) != nil else { return nil }
                var days: Int?
                if let o = p.subscription?.introductoryOffer, o.paymentMode == .freeTrial {
                    switch o.period.unit { case .day: days = o.period.value; case .week: days = o.period.value * 7; default: break }
                }
                let yearly = own ? p.subscription?.subscriptionPeriod.unit == .year : SuiteProductID.parse(p.id)?.period == .yearly
                return Plan(id: p.id, tier: own ? nil : SuiteProductID.parse(p.id)?.tier, kind: yearly ? .yearly : .monthly, displayPrice: p.displayPrice, price: p.price, trialDays: days, product: p)
            }.sorted { (($0.tier?.rawValue ?? "~"), $0.kind.rawValue) < (($1.tier?.rawValue ?? "~"), $1.kind.rawValue) }
            if selected == nil { selected = plans.first(where: { $0.kind == .yearly })?.id ?? plans.first?.id }
            message = plans.isEmpty ? "Purchases are not available right now." : nil
        } catch { message = "Could not reach the App Store. Try again later." }
    }

    /// "Save N%" for a yearly plan against the same tier's monthly plan, from real StoreKit prices.
    public func savings(for plan: Plan) -> Int? {
        guard plan.kind == .yearly, let m = plans.first(where: { $0.tier == plan.tier && $0.kind == .monthly }) else { return nil }
        return suiteSavingsPercent(monthly: m.price, yearly: plan.price)
    }

    public var selectedPlan: Plan? { plans.first { $0.id == selected } }

    public func buySelected() async {
        guard let plan = selectedPlan else { return }
        busy = true; defer { busy = false }
        do {
            switch try await plan.product.purchase() {
            case .success(let result):
                if case .verified(let tx) = result { await tx.finish(); purchased = true; await onPurchased?() }
                else { message = "The purchase could not be verified." }
            case .pending: message = "The purchase is waiting for approval."
            case .userCancelled: break
            @unknown default: break
            }
        } catch { message = "The purchase did not complete." }
    }

    public func restore() async {
        busy = true; defer { busy = false }
        do { try await AppStore.sync(); await onPurchased?(); message = "Purchases restored." }
        catch { message = "Could not restore purchases." }
    }
}

/// Themeable Miller Suite paywall: hero, benefit rows with previews, big plan cards, one CTA, restore and legal.
public struct SuitePaywallView: View {
    @State private var model: SuitePaywallModel
    private let content: SuitePaywallContent
    private let theme: SuiteTheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var appeared = false

    public init(model: SuitePaywallModel, content: SuitePaywallContent, theme: SuiteTheme = .neutralDark) {
        _model = State(initialValue: model); self.content = content; self.theme = theme
    }

    private var animated: Bool { theme.motion != .none && !reduceMotion }
    private var accent: LinearGradient { LinearGradient(colors: theme.accent.map(Color.init(suiteHex:)), startPoint: .topLeading, endPoint: .bottomTrailing) }
    private func title(_ size: CGFloat, _ w: Font.Weight = .bold) -> Font { .system(size: size, weight: w, design: theme.titleDesign.fontDesign) }
    private var body14: Font { .system(.subheadline, design: theme.bodyDesign.fontDesign) }

    public var body: some View {
        ZStack {
            LinearGradient(colors: theme.background.count > 1 ? theme.background.map(Color.init(suiteHex:)) : [Color(suiteHex: theme.background.first ?? "#000000")] * 2,
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            ScrollView {
                let wide = hSize == .regular
                Group {
                    if wide {
                        HStack(alignment: .top, spacing: 32) { VStack(alignment: .leading, spacing: 24) { hero; features }.frame(maxWidth: .infinity)
                            VStack(spacing: 16) { plans; cta; footer }.frame(maxWidth: 440) }
                    } else {
                        VStack(alignment: .leading, spacing: 24) { hero; features; plans; cta; footer }
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 28).frame(maxWidth: 980).frame(maxWidth: .infinity)
            }
            VStack { HStack { Spacer(); Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.title2).symbolRenderingMode(.hierarchical) }
                .buttonStyle(.plain).foregroundStyle(Color(suiteHex: theme.textSecondary)).accessibilityLabel("Close").padding(16) }; Spacer() }
        }
        .foregroundStyle(Color(suiteHex: theme.textPrimary))
        .task { await model.load() }
        .onAppear { if animated { withAnimation(.spring(duration: 0.7, bounce: 0.25)) { appeared = true } } else { appeared = true } }
    }

    @ViewBuilder private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let h = content.hero {
                h.make().frame(maxWidth: .infinity).frame(height: 220).clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius + 6))
                    .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius + 6).strokeBorder(Color(suiteHex: theme.surfaceStroke)))
                    .accessibilityHidden(true)
            }
            Text("MILLER SUITE").font(.caption.weight(.heavy)).tracking(2).foregroundStyle(accent)
            Text(content.headline).font(title(34)).fixedSize(horizontal: false, vertical: true)
            Text(content.covers).font(body14).foregroundStyle(Color(suiteHex: theme.textSecondary))
        }
        .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 14)
    }

    private var features: some View {
        VStack(spacing: 12) {
            ForEach(content.features) { f in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: f.symbol).font(.title3.weight(.semibold)).foregroundStyle(accent).frame(width: 40, height: 40)
                        .background(Color(suiteHex: theme.surfaceStroke).opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(f.title).font(title(16, .semibold))
                        Text(f.detail).font(body14).foregroundStyle(Color(suiteHex: theme.textSecondary))
                        if let p = f.preview { p.make().frame(maxWidth: .infinity).frame(height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 12)).padding(.top, 6).accessibilityHidden(true) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(14).background(surfaceFill, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).strokeBorder(Color(suiteHex: theme.surfaceStroke)))
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var surfaceFill: AnyShapeStyle {
        theme.surfaceStyle == .glass ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Color(suiteHex: theme.surface))
    }

    private var plans: some View {
        VStack(spacing: 12) {
            ForEach(model.plans) { plan in
                let isSel = model.selected == plan.id
                Button {
                    if animated { withAnimation(.spring(duration: 0.35, bounce: 0.3)) { model.selected = plan.id } } else { model.selected = plan.id }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(planTitle(plan)).font(title(17, .semibold))
                                if let s = model.savings(for: plan) {
                                    Text("Save \(s)%").font(.caption.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 3)
                                        .background(accent, in: Capsule()).foregroundStyle(Color(suiteHex: theme.onAccent))
                                }
                            }
                            Text(planSubtitle(plan)).font(body14).foregroundStyle(Color(suiteHex: theme.textSecondary))
                        }
                        Spacer()
                        Text(plan.displayPrice).font(title(20))
                        Image(systemName: isSel ? "checkmark.circle.fill" : "circle").font(.title3)
                            .foregroundStyle(isSel ? AnyShapeStyle(accent) : AnyShapeStyle(Color(suiteHex: theme.textSecondary)))
                    }
                    .padding(16).background(surfaceFill, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
                    .overlay(RoundedRectangle(cornerRadius: theme.cornerRadius).strokeBorder(isSel ? AnyShapeStyle(accent) : AnyShapeStyle(Color(suiteHex: theme.surfaceStroke)), lineWidth: isSel ? 2.5 : 1))
                    .scaleEffect(isSel && animated ? 1.02 : 1)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine).accessibilityAddTraits(isSel ? [.isButton, .isSelected] : .isButton)
            }
            if let m = model.message { Text(m).font(.footnote).foregroundStyle(Color(suiteHex: theme.textSecondary)).multilineTextAlignment(.center) }
        }
    }

    private func planTitle(_ p: SuitePaywallModel.Plan) -> String {
        switch p.kind {
        case .lifetime: "Lifetime"
        case .monthly, .yearly:
            (p.tier.map { $0 == .suite ? "Suite" : $0 == .playerWon ? "Player Won" : "Ultimate" } ?? (model.ownName ?? "")) + (p.kind == .yearly ? " Yearly" : " Monthly")
        }
    }
    private func planSubtitle(_ p: SuitePaywallModel.Plan) -> String {
        switch p.kind {
        case .lifetime: "One time, yours for good"
        case .yearly: p.trialDays.map { "\($0)-day free trial, then yearly" } ?? "Billed yearly"
        case .monthly: "Billed monthly"
        }
    }

    private var cta: some View {
        VStack(spacing: 10) {
            Button { Task { await model.buySelected() } } label: {
                Text(ctaTitle).font(title(18)).frame(maxWidth: .infinity).padding(.vertical, 16)
                    .foregroundStyle(Color(suiteHex: theme.onAccent)).background(accent, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
                    .shadow(color: Color(suiteHex: theme.accent.first ?? "#000000").opacity(0.4), radius: 14, y: 6)
            }
            .buttonStyle(.plain).disabled(model.busy || model.selectedPlan == nil).opacity(model.busy ? 0.6 : 1)
            Button("Restore purchases") { Task { await model.restore() } }.buttonStyle(.plain).font(body14)
                .foregroundStyle(Color(suiteHex: theme.textSecondary)).disabled(model.busy)
        }
    }

    private var ctaTitle: String {
        guard let p = model.selectedPlan else { return "Unlock" }
        if p.kind == .lifetime { return "Unlock for good" }
        if let d = p.trialDays { return "Try \(d) days free" }
        return "Unlock"
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Text(content.supportNote).font(.footnote).foregroundStyle(Color(suiteHex: theme.textSecondary))
                .accessibilityIdentifier(SuiteCopy.accessibilityID)
            Text(SuiteCopy.subscriptionOnly).font(.caption).foregroundStyle(Color(suiteHex: theme.textSecondary))
            HStack(spacing: 18) {
                if let t = content.termsURL { Link("Terms of Use", destination: t) }
                if let p = content.privacyURL { Link("Privacy Policy", destination: p) }
            }.font(.caption)
        }
    }
}

private func * (lhs: [Color], rhs: Int) -> [Color] { Array(repeating: lhs[0], count: rhs) }
#endif
