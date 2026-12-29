import Foundation

/// Catalog records can arrive from cached/source refresh responses. The
/// compatibility UI stores packages in dictionaries keyed by package ID, so
/// duplicate IDs for the same source must never reach it.
enum CatalogSanitizer {
    static func unique(_ records: [PackageRecord]) -> [PackageRecord] {
        var latest: [String: PackageRecord] = [:]
        latest.reserveCapacity(records.count)
        for record in records {
            let key = record.sourceID.uuidString.lowercased() + "/" + record.packageID
            if let existing = latest[key],
               DebVersion.compare(existing.version, record.version) >= 0 {
                continue
            }
            latest[key] = record
        }
        return Array(latest.values)
    }
}
