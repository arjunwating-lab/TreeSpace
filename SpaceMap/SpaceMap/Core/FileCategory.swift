import Foundation

enum FileCategory: String, CaseIterable, Identifiable {
    case video, photo, audio, document, archive, code, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .video: return "Videos"
        case .photo: return "Photos & images"
        case .audio: return "Audio"
        case .document: return "Documents"
        case .archive: return "Archives & installers"
        case .code: return "Code & data"
        case .other: return "Other"
        }
    }

    var symbol: String {
        switch self {
        case .video: return "film"
        case .photo: return "photo"
        case .audio: return "music.note"
        case .document: return "doc.text"
        case .archive: return "archivebox"
        case .code: return "curlybraces"
        case .other: return "doc"
        }
    }

    init(fileName: String) {
        let ext = (fileName as NSString).pathExtension.lowercased()
        self = Self.byExtension[ext] ?? .other
    }

    private static let byExtension: [String: FileCategory] = {
        let groups: [(FileCategory, String)] = [
            (.video, "mp4 mov m4v mkv avi webm wmv flv mpg mpeg 3gp ts mts m2ts"),
            (.photo, "jpg jpeg png heic heif gif webp tif tiff bmp dng raw cr2 cr3 nef arw raf orf rw2 svg psd avif jxl"),
            (.audio, "mp3 m4a aac wav aif aiff flac alac ogg opus caf m4b wma mid midi amr"),
            (.document, "pdf doc docx xls xlsx ppt pptx pages numbers key txt rtf md csv epub mobi odt ods odp html htm tex"),
            (.archive, "zip rar 7z tar gz tgz bz2 xz zst dmg iso ipa pkg apk deb cbz cbr"),
            (.code, "swift m h c cpp py js jsx tsx java kt go rs rb php sh json xml yaml yml plist sqlite db sql css log"),
        ]
        var map: [String: FileCategory] = [:]
        for (category, extensions) in groups {
            for ext in extensions.split(separator: " ") { map[String(ext)] = category }
        }
        return map
    }()
}
