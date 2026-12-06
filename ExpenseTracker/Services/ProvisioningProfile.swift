import Foundation

enum ProvisioningProfile {
    enum Result {
        case expires(Date)
        case unavailable(String)
    }

    /// Read once: the embedded profile cannot change while the app runs.
    static let current: Result = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") else {
            return .unavailable("No embedded provisioning profile found (normal in the Simulator or for App Store builds).")
        }
        guard let data = try? Data(contentsOf: url) else {
            return .unavailable("The provisioning profile could not be read.")
        }
        let text = String(data: data, encoding: .isoLatin1) ?? ""
        guard let start = text.range(of: "<?xml"),
              let end = text.range(of: "</plist>", range: start.lowerBound..<text.endIndex)
        else {
            return .unavailable("The provisioning profile has an unexpected format.")
        }
        let xml = String(text[start.lowerBound..<end.upperBound])
        guard let xmlData = xml.data(using: .isoLatin1),
              let plist = try? PropertyListSerialization.propertyList(from: xmlData, options: [], format: nil) as? [String: Any],
              let expiration = plist["ExpirationDate"] as? Date
        else {
            return .unavailable("The provisioning profile could not be parsed.")
        }
        return .expires(expiration)
    }()
}
