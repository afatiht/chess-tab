import Foundation

/// İşin süresi (saniye). Sınırı aşarsa en çok iki kez daha ölçer ve en kısasını verir:
/// paylaşılan makine tek bir ölçümü duraklatabilir, gerçek bir yavaşlık ise her ölçümde görünür.
func shortestTime(within limit: Double, _ work: () throws -> Void) rethrows -> Double {
    var shortest = Double.infinity
    for _ in 0..<3 where shortest >= limit {
        let start = DispatchTime.now().uptimeNanoseconds
        try work()
        shortest = min(shortest, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9)
    }
    return shortest
}
