import Foundation
import Darwin

/// A short-lived handle keeps all lookups and moves relative to one directory.
final class Directory {
    let descriptor: Int32
    let id: FileID
    let sensitive: Bool
    let nameLimit: Int
    let url: URL

    init(_ url: URL) throws {
        let handle = try url.withUnsafeFileSystemRepresentation { path in
            guard let path else { throw FileIssue.unavailable }
            let fd = open(path, O_RDONLY | O_CLOEXEC | O_DIRECTORY | O_NOFOLLOW)
            guard fd >= 0 else { throw FileIssue.posix(errno) }
            return fd
        }
        do {
            var info = stat()
            guard fstat(handle, &info) == 0 else { throw FileIssue.posix(errno) }
            guard faccessat(handle, ".", W_OK | X_OK, 0) == 0 else { throw FileIssue.posix(errno) }
            var attributes = attrlist()
            attributes.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
            attributes.volattr = ATTR_VOL_INFO | attrgroup_t(ATTR_VOL_CAPABILITIES)
            // Darwin returns the packed length and exactly one volume capabilities record.
            var result = (UInt32(0), vol_capabilities_attr_t())
            guard fgetattrlist(handle, &attributes, &result, MemoryLayout.size(ofValue: result), 0) == 0
            else { throw FileIssue.posix(errno) }
            let caps = result.1
            guard (caps.valid.1 & caps.capabilities.1 & UInt32(VOL_CAP_INT_RENAME_EXCL)) != 0
            else { throw FileIssue.notExclusive }
            sensitive = (caps.valid.0 & caps.capabilities.0 & UInt32(VOL_CAP_FMT_CASE_SENSITIVE)) != 0
            let limit = fpathconf(handle, _PC_NAME_MAX)
            nameLimit = limit > 0 ? limit : 255
            id = FileID(info)
            descriptor = handle
            self.url = url
        } catch {
            close(handle)
            throw error
        }
    }

    deinit { close(descriptor) }

    func key(for name: String) -> String {
        sensitive ? name : name.folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    func lookup(_ name: String) throws -> stat? {
        guard name != ".", name != "..", !name.isEmpty, !name.contains("/"), !name.utf8.contains(0)
        else { throw FileIssue.invalidScheme }
        var result = stat()
        if fstatat(descriptor, name, &result, AT_SYMLINK_NOFOLLOW) == 0 { return result }
        let code = errno
        guard code == ENOENT else { throw FileIssue.posix(code) }
        return nil
    }

    func fingerprint(_ name: String) throws -> Fingerprint {
        guard let info = try lookup(name) else { throw FileIssue.unavailable }
        return try Fingerprint(info)
    }
}
