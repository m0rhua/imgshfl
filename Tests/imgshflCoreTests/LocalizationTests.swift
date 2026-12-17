import Foundation
import Testing

private let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources")

private func strings(_ language: String) throws -> [String: String] {
    let path = resources.appendingPathComponent("\(language).lproj/Localizable.strings")
    return try PropertyListDecoder().decode([String: String].self, from: Data(contentsOf: path))
}

@Test func bundleAndTranslatedHelpUseProductSpelling() throws {
    let data = try Data(contentsOf: resources.appendingPathComponent("Info.plist"))
    let info = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    let name = "imgshfl"
    for key in ["CFBundleName", "CFBundleDisplayName", "CFBundleExecutable"] {
        #expect(info[key] as? String == name)
    }
    #expect(info["CFBundleIdentifier"] as? String == "local.m0rhua." + name)
    #expect(info["CFBundleIconFile"] as? String == "AppIcon.icns")
    let version = try #require(info["CFBundleShortVersionString"] as? String)
    let readme = try String(contentsOf: resources.deletingLastPathComponent().appendingPathComponent("README.md"), encoding: .utf8)
    #expect(readme.contains("<h1 align=\"center\">" + name + "</h1>"))
    #expect(readme.contains(version + " Beta"))
    for language in ["de", "en", "fr", "es"] {
        let table = try strings(language)
        for entry in table.values where entry.localizedCaseInsensitiveContains(name) {
            #expect(entry.contains(name), "\(language) · \(entry)")
        }
        #expect(table["Über „imgshfl“"]?.contains(name) == true)
        let help = table[name + "-Hilfe"]
        #expect(help?.contains(name) == true)
    }
}

@Test func readmeSharesEnglishScreenshotsAcrossLanguages() throws {
    let root = resources.deletingLastPathComponent()
    let readme = try String(contentsOf: root.appendingPathComponent("README.md"), encoding: .utf8)
    let sections = readme.components(separatedBy: "\n## ").dropFirst()
    let headings = sections.map { String($0.prefix(while: { $0 != "\n" })) }
    #expect(headings == ["English", "Deutsch", "Français", "Español"])
    let english = try #require(sections.first)
    for name in ["Rename", "Settings", "Convert"] {
        let link = "Docs/\(name).png"
        #expect(english.contains(link))
        #expect(readme.components(separatedBy: link).count == 2)
        #expect(FileManager.default.isReadableFile(atPath: root.appendingPathComponent(link).path))
    }
}

@Test func translationsMatchAppLanguagesAndFormatArguments() throws {
    let plist = try PropertyListSerialization.propertyList(
        from: Data(contentsOf: resources.appendingPathComponent("Info.plist")), format: nil
    ) as? [String: Any]
    let languages = try #require(plist?["CFBundleLocalizations"] as? [String])
    #expect(Set(languages) == ["de", "en", "fr", "es"])
    let reference = try strings("de")
    try #require(!reference.isEmpty)
    for language in languages {
        let translations = try strings(language)
        #expect(Set(translations.keys) == Set(reference.keys), "Keys in \(language)")
        for (key, translation) in translations {
            #expect(!translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(language) · \(key)")
            let placeholders = key.components(separatedBy: "%@").count - 1
            #expect(translation.components(separatedBy: "%@").count == placeholders + 1, "\(language) · \(key)")
            if placeholders > 0 {
                #expect(!translation.replacingOccurrences(of: "%@", with: "").contains("%"), "\(language) · \(key)")
            }
        }
    }
}
