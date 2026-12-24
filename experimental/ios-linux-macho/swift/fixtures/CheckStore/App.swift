import Foundation
import StoreKit

@main
struct CheckStore {
    static func main() async throws {
        // Discount parameters are local data. No signature validation or purchase is requested.
        let nonce = UUID()
        let discount = SKPaymentDiscount(identifier: "discount", keyIdentifier: "key", nonce: nonce,
                                         signature: "fixture", timestamp: 1234)
        let mutable = SKMutablePayment()
        mutable.productIdentifier = "example.monthly"
        precondition(mutable.paymentDiscount == nil)
        mutable.paymentDiscount = discount
        let payment = mutable.copy() as! SKPayment
        mutable.paymentDiscount = nil
        let copy = payment.mutableCopy() as! SKMutablePayment
        let kept = copy.paymentDiscount!
        precondition(kept.identifier == "discount" && kept.keyIdentifier == "key")
        precondition(kept.nonce == nonce && kept.signature == "fixture" && kept.timestamp == 1234)
        copy.paymentDiscount = nil
        precondition(payment.paymentDiscount != nil && mutable.paymentDiscount == nil)
        #if compiler(>=6.2)
        let options = Product.PurchaseOption.promotionalOffer("discount", compactJWS: "fixture")
        precondition(options.count == 2)
        #endif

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
