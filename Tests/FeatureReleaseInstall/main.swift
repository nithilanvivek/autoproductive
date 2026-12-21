import CryptoKit
import Darwin
import Foundation

final class ReleaseStub: URLProtocol {
    static var requests: [URL] = []
    static var responses: [String: Data] = [:]
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        if let url = request.url { Self.requests.append(url) }
        guard let url = request.url, let data = Self.responses[url.path] else {
            client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist)); return
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
            headerFields: ["Content-Length": String(data.count)])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main struct Tests {
    static func main() async throws {
        if let result = FeatureToolValidation.runIfRequested() { exit(result) }
        guard FeatureComponentSupport.componentVersion(for: "1.3-test") == "1.1",
              FeatureComponentSupport.componentVersion(for: "1.4-test") == "1.1",
              FeatureComponentSupport.componentVersion(for: "1.5-test") == "1.1",
              FeatureComponentSupport.componentVersion(for: "1.7-test") == "1.6-test",
              FeatureComponentSupport.componentVersion(for: "1.0") == "1.0-release",
              FeatureComponentSupport.componentVersion(for: "1.1") == "1.0-release",
              FeatureComponentSupport.componentVersion(for: "1.2") == "1.0-release",
              FeatureComponentSupport.componentVersion(for: "1.3") == "1.3" else {
            fatalError("Test-only component version mapping is incorrect")
        }
        let release = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let version = CommandLine.arguments[2]
        let architecture = CommandLine.arguments.count > 4 ? CommandLine.arguments[4] : nil
        let suffix = architecture.map { "/\($0)" } ?? ""
        let plistData = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3]))
        let plist = try PropertyListSerialization.propertyList(from: plistData, format: nil) as! [String: Any]
        let key = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: plist["SUPublicEDKey"] as! String)!)
        let envelope = try Data(contentsOf: release.appendingPathComponent("releases/\(version)\(suffix)/features.json"))
        let manifest = try FeaturePackageManifest.verify(envelope, publicKey: key)
        let manifestURL = URL(string: "https://nithi.land/apps/autoproductive/releases/\(version)\(suffix)/features.json")!
        ReleaseStub.responses[manifestURL.path] = envelope
        for package in manifest.packages {
            ReleaseStub.responses[package.url.path] = try Data(contentsOf: release.appendingPathComponent("packages/\(version)\(suffix)/\(package.id).package"))
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let config = URLSessionConfiguration.ephemeral
        if ProcessInfo.processInfo.environment["AUTOPRODUCTIVE_TEST_LIVE_RELEASE"] != "1" {
            config.protocolClasses = [ReleaseStub.self]
        }
        let repository = FeaturePackageRepository(manifestURL: manifestURL, publicKey: key,
            workingDirectory: root.appendingPathComponent("staging"), configuration: config, requiredVersion: version, requiredArchitecture: architecture)
        let generations = FeaturePackageGenerations(root: root.appendingPathComponent("features"), publicKey: key)
        let installer = FeatureInstallationCoordinator(repository: repository, generations: generations)
        let expected = FeatureComponentSupport.actionIDs.union(FeatureComponentSupport.toolIDs)
        let simulate = version == "1.0-release" && architecture != nil && config.protocolClasses?.first == ReleaseStub.self
        var switches = 0
        let notice: @MainActor @Sendable () -> Void = { switches += 1 }
        let setup = try await FeatureInstallationSession.begin(installer: installer, expected: expected, previous: nil, onFallback: notice)
        let initialSelection: Set<String> = ["action.wait", "tool.finderCut"]
        try await setup.install(initialSelection)
        guard let initial = try generations.current(), initial.selection?.selected == initialSelection,
              Set(initial.packages.map(\.id)) == initialSelection else {
            fatalError("Fresh installation included unselected features")
        }
        if simulate {
            guard switches == 1, ReleaseStub.requests.filter({ $0.host == "github.com" }).count == 1 else {
                fatalError("Missing GitHub catalog should switch the whole transaction once")
            }
            ReleaseStub.responses[FeaturePackageDownloader.githubURL(for: manifestURL)!.path] = envelope
            for package in manifest.packages {
                ReleaseStub.responses[FeaturePackageDownloader.githubURL(for: package.url)!.path] = ReleaseStub.responses[package.url.path]
            }
            ReleaseStub.requests = []
        }
        let installAll = try await FeatureInstallationSession.begin(installer: installer, expected: expected, previous: initial.selection, onFallback: notice)
        try await installAll.install(expected)
        guard let all = try generations.current(), all.selection?.selected == expected else { fatalError("Full installation failed") }
        guard try await FeatureComponentDispatcher.transformClipboard("z\na", using: "sortLines", generations: generations) == "a\nz" else {
            fatalError("Installed clipboard action failed")
        }
        try await FeatureComponentDispatcher.wait(0.01, generations: generations)
        let keep: Set<String> = ["action.wait", "tool.finderCut"]
        if simulate {
            guard switches == 1, ReleaseStub.requests.count == expected.count + 1,
                  ReleaseStub.requests.allSatisfy({ $0.host == "github.com" }) else { fatalError("Healthy GitHub was bypassed") }
            let wait = manifest.packages.first { $0.id == "action.wait" }!
            ReleaseStub.responses[FeaturePackageDownloader.githubURL(for: wait.url)!.path] = Data(repeating: 0, count: Int(wait.size))
            ReleaseStub.requests = []
        }
        let management = try await FeatureInstallationSession.begin(installer: installer, expected: expected, previous: all.selection, onFallback: notice)
        try await management.install(keep)
        guard let reduced = try generations.current(), reduced.selection?.selected == keep,
              Set(reduced.packages.map(\.id)) == keep, !FileManager.default.fileExists(atPath: all.directory.path) else {
            fatalError("Removing unselected packages failed")
        }
        if simulate {
            guard switches == 2, ReleaseStub.requests.map({ $0.host }) == ["github.com", "github.com", "nithi.land", "nithi.land"] else {
                fatalError("A corrupt package during removal must trigger one visible switch")
            }
            let wait = manifest.packages.first { $0.id == "action.wait" }!
            let good = ReleaseStub.responses.removeValue(forKey: wait.url.path)!
            do { try await management.install(keep); fatalError("Both downloads failed") }
            catch is URLError {}
            guard try generations.current()?.directory == reduced.directory else { fatalError("Failed installation changed active files") }
            ReleaseStub.responses[wait.url.path] = good
            ReleaseStub.responses[FeaturePackageDownloader.githubURL(for: manifestURL)!.path] = Data("bad catalog".utf8)
        }
        // Reopen the saved generation as a later app launch would, and make
        // sure the feature-management checkboxes reflect the last change.
        let reopened = FeaturePackageGenerations(root: root.appendingPathComponent("features"), publicKey: key)
        guard let reopenedSelection = try reopened.current()?.selection else { fatalError("Saved selection is missing") }
        let nextVisit = try await FeatureInstallationSession.begin(installer: installer, expected: expected, previous: reopenedSelection, onFallback: notice)
        guard nextVisit.initiallySelected == keep else { fatalError("Feature preferences did not reflect deletion") }
        let reinstalled = keep.union(["action.notification"])
        try await nextVisit.install(reinstalled)
        if simulate && switches != 4 { fatalError("Invalid GitHub catalog must fall back before reinstallation") }
        guard let savedAgain = try reopened.current()?.selection, savedAgain.selected == reinstalled else {
            fatalError("Feature preferences did not reflect installation")
        }
        let finalVisit = try await FeatureInstallationSession.begin(installer: installer, expected: expected, previous: savedAgain)
        guard finalVisit.initiallySelected == reinstalled else { fatalError("Reinstalled feature was not selected on the next visit") }
        print("Passed real \(version) catalogue installation, action execution and feature removal in isolated storage.")
    }
}
