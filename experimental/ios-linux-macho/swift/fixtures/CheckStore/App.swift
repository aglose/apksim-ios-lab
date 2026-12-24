import StoreKit

@main
struct CheckStore {
    static func main() async throws {
        let products = try await Product.products(for: ["example.monthly"])
        precondition(products.isEmpty)
        precondition(!AppStore.canMakePayments)
        for await _ in Transaction.currentEntitlements { fatalError("unexpected entitlement") }
        let statuses = try await Product.SubscriptionInfo.status(for: "example")
        precondition(statuses.isEmpty)
        let eligible = await Product.SubscriptionInfo.isEligibleForIntroOffer(for: "example")
        precondition(!eligible)
        precondition(Product.SubscriptionInfo.RenewalState.inGracePeriod.rawValue == 4)
        let latest = await Transaction.latest(for: "example.monthly")
        precondition(latest == nil)
        do {
            try await AppStore.sync()
            fatalError("unexpected sync")
        } catch StoreKitError.unsupported {}
        print("StoreKit unavailable as expected")
    }
}
