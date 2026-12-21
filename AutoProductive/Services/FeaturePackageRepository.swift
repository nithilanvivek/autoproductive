import CryptoKit
import Foundation

/// Downloads a selection into an isolated staging directory. A caller must
/// validate and activate the executable components before treating this as an
/// installation; staging alone does not change installed features.
struct FeaturePackageRepository {
    enum RepositoryError: LocalizedError {
        case duplicateID, missingPackage(String), incompatibleRelease
        var errorDescription: String? {
            switch self {
            case .duplicateID: "The feature catalogue has duplicate entries."
            case .missingPackage: "A selected feature is unavailable."
            case .incompatibleRelease: "The feature catalogue does not match this app version."
            }
        }
    }
    struct PreparedPackages {
        let directory: URL
        let packages: [FeaturePackageManifest.Package]
        let signedManifest: Data
    }

    let manifestURL: URL
    let publicKey: Curve25519.Signing.PublicKey
    let workingDirectory: URL
    var configuration: URLSessionConfiguration = .ephemeral
    var requiredVersion: String? = nil
    var requiredArchitecture: String? = nil

    var useWebsite = false
    var onFallback: (@MainActor @Sendable () -> Void)?

    // Make one real download attempt, including content verification. After a
    // failed attempt, skip GitHub for the rest of this feature change.
    private func download(_ url: URL, limit: Int, exactSize: Int? = nil, website: inout Bool,
                          verify: (Data) throws -> Void) async throws -> Data {
        try Task.checkCancellation()
        if !website, FeaturePackageDownloader.githubURL(for: url) != nil {
            do {
                let data = try await FeaturePackageDownloader.fetch(url, maximumBytes: limit,
                    expectedSize: exactSize, configuration: configuration, github: true)
                try verify(data)
                return data
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try Task.checkCancellation()
                website = true
                await onFallback?()
            }
        }
        try Task.checkCancellation()
        let data = try await FeaturePackageDownloader.fetch(url, maximumBytes: limit,
            expectedSize: exactSize, configuration: configuration)
        try verify(data)
        return data
    }

    private func verifiedCatalogue(_ envelope: Data) throws -> FeaturePackageManifest {
        let manifest = try FeaturePackageManifest.verify(envelope, publicKey: publicKey)
        if let version = requiredVersion {
            let prefix = "/apps/autoproductive/packages/\(version)/" + (requiredArchitecture.map { $0 + "/" } ?? "")
            guard manifest.packages.allSatisfy({ $0.version == version && $0.url.path.hasPrefix(prefix) }) else {
                throw RepositoryError.incompatibleRelease
            }
        }
        return manifest
    }

    /// Return the verified catalogue together with the exact signed bytes, so
    /// an installation can use the same release that the person reviewed.
    func catalogue() async throws -> (manifest: FeaturePackageManifest, signedManifest: Data, useWebsite: Bool) {
        var website = useWebsite
        let envelope = try await download(manifestURL, limit: 1_000_000, website: &website) {
            _ = try verifiedCatalogue($0)
        }
        return (try verifiedCatalogue(envelope), envelope, website)
    }

    func prepare(ids: Set<String>, reviewedManifest: Data? = nil) async throws -> PreparedPackages {
        var website = useWebsite
        let envelope: Data
        if let reviewedManifest {
            envelope = reviewedManifest
        } else {
            let result = try await catalogue()
            envelope = result.signedManifest
            website = result.useWebsite
        }
        // Even a caller-supplied snapshot is verified before its URLs or hashes
        // are trusted. An altered or untrusted snapshot cannot install anything.
        let manifest = try verifiedCatalogue(envelope)
        let byID = Dictionary(uniqueKeysWithValues: manifest.packages.map { ($0.id, $0) })
        let packages = try ids.sorted().map { id in
            guard let package = byID[id] else { throw RepositoryError.missingPackage(id) }
            return package
        }
        let staging = workingDirectory.appendingPathComponent("staging-" + UUID().uuidString, isDirectory: true)
        let store = FeaturePackageStore(directory: staging)
        do {
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
            for package in packages {
                try Task.checkCancellation()
                let bytes = try await download(package.url, limit: Int(package.size),
                    exactSize: Int(package.size), website: &website) {
                    guard FeaturePackageManifest.verifyPackage($0, matches: package) else {
                        throw FeaturePackageStore.StoreError.invalidContent
                    }
                }
                try store.stage(bytes, package: package)
            }
            return PreparedPackages(directory: staging, packages: packages, signedManifest: envelope)
        } catch {
            try? FileManager.default.removeItem(at: staging)
            throw error
        }
    }
}
