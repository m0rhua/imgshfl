import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum FileIssue: Error, Equatable, Sendable {
    case unavailable, duplicate, notRegular, remote, unsupported, mismatch, placeholder
    case access, changed, taken, notExclusive, tooLong, exhausted, invalidScheme, cancelled
    case io(Int32), uncertain
    case multipleImages, alreadyConverted, imageTooLarge, decode, encode, diskFull

    public var message: String {
        switch self {
        case .unavailable: "Datei nicht mehr verfügbar."
        case .duplicate: "Bereits ausgewählt."
        case .notRegular: "Ordner, Pakete und Verknüpfungen werden ausgelassen."
        case .remote: "Wähle ein Bild auf einem lokalen Laufwerk."
        case .unsupported: "Kein unterstütztes Bildformat."
        case .mismatch: "Bildinhalt und Dateiendung passen nicht zusammen."
        case .placeholder: "Lade das Bild zuerst im Finder auf diesen Mac."
        case .access: "Zugriff fehlt. Gib den Ordner frei oder prüfe die Schreibrechte."
        case .changed: "Die Datei oder ihr Ordner hat sich geändert. Wähle sie erneut aus."
        case .taken: "Der Name ist bereits belegt."
        case .notExclusive: "Dieses Laufwerk erlaubt kein sicheres Umbenennen."
        case .tooLong: "Der Name ist zu lang. Kürze das Präfix."
        case .exhausted: "Kein freier Name gefunden. Wähle einen längeren Code."
        case .invalidScheme: "Überprüfe das Namensschema."
        case .cancelled: "Vorgang gestoppt."
        case .io(let code): "Dateizugriff fehlgeschlagen (Fehler \(code))."
        case .uncertain: "Änderung nicht eindeutig prüfbar. Bitte im Finder kontrollieren."
        case .multipleImages: "Animationen und Bilder mit mehreren Seiten werden beim Konvertieren ausgelassen."
        case .alreadyConverted: "Das Bild liegt bereits im gewählten Zielformat vor."
        case .imageTooLarge: "Dieses Bild überschreitet die Größenbegrenzung für das Zielformat."
        case .decode: "Die Bilddaten konnten nicht vollständig gelesen werden."
        case .encode: "Die neue Bilddatei konnte nicht erstellt oder geprüft werden."
        case .diskFull: "Für die neue Datei fehlt Speicherplatz."
        }
    }

    var isFailure: Bool {
        switch self {
        case .io, .unavailable, .uncertain, .access, .decode, .encode, .diskFull: true
        default: false
        }
    }

    static func posix(_ code: Int32) -> Self {
        switch code {
        case EPERM, EACCES, EROFS: .access
        case ENOENT, ENOTDIR: .unavailable
        case ENAMETOOLONG: .tooLong
        case EEXIST, ENOTEMPTY: .taken
        case ENOTSUP, ENOSYS, EXDEV: .notExclusive
        case ELOOP: .notRegular
        case ENOSPC, EDQUOT: .diskFull
        default: .io(code)
        }
    }
}

struct FileID: Hashable, Sendable {
    let volume: dev_t
    let inode: ino_t
    let born: Int
    let nanos: Int

    init(_ info: stat) {
        volume = info.st_dev
        inode = info.st_ino
        born = info.st_birthtimespec.tv_sec
        nanos = info.st_birthtimespec.tv_nsec
    }
}

struct Fingerprint: Equatable, Sendable {
    let id: FileID
    let bytes: off_t
    let modified: Int
    let nanos: Int

    init(_ info: stat) throws {
        guard (info.st_mode & S_IFMT) == S_IFREG else { throw FileIssue.notRegular }
        guard info.st_flags & UInt32(SF_DATALESS) == 0 else { throw FileIssue.placeholder }
        id = FileID(info)
        bytes = info.st_size
        modified = info.st_mtimespec.tv_sec
        nanos = info.st_mtimespec.tv_nsec
    }
}

struct FileInspector: Sendable {
    enum Inspection: Sendable {
        case success(Fingerprint)
        case failure(FileIssue, Fingerprint? = nil)
    }

    func inspect(_ url: URL, converting: Conversion?) -> Inspection {
        do {
            let (fingerprint, source) = try checkedSource(url)
            if let converting {
                do { _ = try converting.validate(source) }
                catch let issue as FileIssue { return .failure(issue, fingerprint) }
            }
            return .success(fingerprint)
        } catch let issue as FileIssue { return .failure(issue) }
        catch { return .failure(.access) }
    }

    private func checkedSource(_ url: URL) throws -> (Fingerprint, CGImageSource) {
        guard url.isFileURL, url.host.map({ $0.isEmpty || $0 == "localhost" }) ?? true,
              url.path.hasPrefix("/"), !url.path.utf8.contains(0) else { throw FileIssue.remote }
        var info = stat()
        try url.withUnsafeFileSystemRepresentation { path in
            guard let path else { throw FileIssue.unavailable }
            guard lstat(path, &info) == 0 else { throw FileIssue.posix(errno) }
        }
        let fingerprint = try Fingerprint(info)
        let values = try (url as NSURL).resourceValues(forKeys: [
            .volumeIsLocalKey, .isAliasFileKey, .ubiquitousItemDownloadingStatusKey
        ])
        guard values[.volumeIsLocalKey] as? Bool == true else { throw FileIssue.remote }
        if values[.isAliasFileKey] as? Bool == true { throw FileIssue.notRegular }
        if (values[.ubiquitousItemDownloadingStatusKey] as? String) == URLUbiquitousItemDownloadingStatus.notDownloaded.rawValue {
            throw FileIssue.placeholder
        }
        return (fingerprint, try ImagePolicy.source(url, expected: fingerprint))
    }
}

enum ImagePolicy {
    static var supportedExtensions: Set<String> { Set(types.keys) }
    private static let types: [String: Set<String>] = {
        var map = [String: Set<String>]()
        func family(_ extensions: String, _ types: String...) {
            for ext in extensions.split(separator: " ") { map[String(ext)] = Set(types) }
        }
        family("jpg jpeg jpe jfif", "public.jpeg")
        family("png apng", "public.png")
        family("heic heif hif", "public.heic", "public.heif", "public.heics")
        family("tiff tif", "public.tiff", "com.canon.tif-raw-image")
        family("gif", "com.compuserve.gif")
        family("bmp dib", "com.microsoft.bmp")
        family("webp", "org.webmproject.webp")
        family("avif", "public.avif", "public.avis")
        family("jp2 j2k", "public.jpeg-2000")
        family("jxl", "public.jpeg-xl")
        family("exr", "com.ilm.openexr-image")
        family("ico", "com.microsoft.ico")
        family("psd", "com.adobe.photoshop-image")
        family("tga", "com.truevision.tga-image")
        family("raw", "com.panasonic.raw-image", "com.leica.raw-image")
        family("rwl", "com.leica.rwl-raw-image")
        family("dng", "com.adobe.raw-image")
        family("cr2", "com.canon.cr2-raw-image")
        family("cr3", "com.canon.cr3-raw-image")
        family("crw", "com.canon.crw-raw-image")
        family("nef", "com.nikon.raw-image", "com.nikon.nefx-raw-image")
        family("nrw", "com.nikon.nrw-raw-image")
        family("arw", "com.sony.arw-raw-image", "com.sony.axr-raw-image")
        family("srf", "com.sony.raw-image")
        family("sr2", "com.sony.sr2-raw-image")
        family("raf", "com.fuji.raw-image")
        family("rw2", "com.panasonic.rw2-raw-image")
        family("orf", "com.olympus.or-raw-image")
        family("pef", "com.pentax.raw-image")
        family("3fr", "com.hasselblad.3fr-raw-image")
        family("iiq", "com.phaseone.raw-image")
        family("srw", "com.samsung.raw-image")
        return map
    }()

    static func source(_ url: URL, expected: Fingerprint) throws -> CGImageSource {
        guard let allowed = types[url.pathExtension.lowercased()] else { throw FileIssue.unsupported }
        guard expected.bytes > 0 else { throw FileIssue.mismatch }
        let file = try url.withUnsafeFileSystemRepresentation { path in
            guard let path else { throw FileIssue.unavailable }
            let fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
            guard fd >= 0 else { throw FileIssue.posix(errno) }
            return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        }
        var info = stat()
        guard fstat(file.fileDescriptor, &info) == 0, try Fingerprint(info) == expected else { throw FileIssue.changed }
        // Give Image I/O a read-only, seekable descriptor. No guessed type from the file name.
        var callbacks = CGDataProviderDirectCallbacks(
            version: 0, getBytePointer: nil, releaseBytePointer: nil,
            getBytesAtPosition: { context, buffer, offset, count in
                guard let context else { return 0 }
                let handle = Unmanaged<FileHandle>.fromOpaque(context).takeUnretainedValue()
                return max(0, pread(handle.fileDescriptor, buffer, count, offset))
            }, releaseInfo: { context in
                if let context { Unmanaged<FileHandle>.fromOpaque(context).release() }
            })
        let context = Unmanaged.passRetained(file)
        guard let provider = CGDataProvider(directInfo: context.toOpaque(),
                                           size: expected.bytes, callbacks: &callbacks) else {
            context.release()
            throw FileIssue.mismatch
        }
        guard let source = CGImageSourceCreateWithDataProvider(provider, [kCGImageSourceShouldCache: false] as CFDictionary),
              let type = CGImageSourceGetType(source) as String?,
              allowed.contains(type), UTType(type)?.conforms(to: .image) != false,
              CGImageSourceGetCount(source) > 0 else {
            throw FileIssue.mismatch
        }
        return source
    }
}
