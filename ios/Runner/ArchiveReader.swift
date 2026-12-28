import Foundation

enum ArchiveError: Error {
  /// The password is missing or wrong.
  case password
  /// RAR and 7Z with a password: the library of iOS cannot open them.
  case protected
  case damaged(String)
}

/// Goes over the files of an archive with the libarchive of iOS.
struct ArchiveReader {
  let path: String
  let password: String?

  struct Entry {
    fileprivate let archive: OpaquePointer
    fileprivate let entry: OpaquePointer
    let index: Int

    var type: mode_t { archive_entry_filetype(entry) }
    var isFolder: Bool { type == S_IFDIR }
    /// Links and devices have nothing to show.
    var isFile: Bool { type == 0 || type == S_IFREG }
    var size: Int64 { archive_entry_size_is_set(entry) != 0 ? archive_entry_size(entry) : -1 }
    var modified: Int64 { Int64(archive_entry_mtime(entry)) * 1000 }
    var isLocked: Bool { archive_entry_is_encrypted(entry) != 0 }
    /// Locked in a way that iOS has no key for.
    var isProtected: Bool { isLocked && kind != Kind.zip }

    /// Empty for one compressed file: it has no name in it.
    var name: String {
      if kind == Kind.raw { return "" }
      guard let bytes = archive_entry_pathname(entry) else {
        return archive_entry_pathname_utf8(entry).map { String(cString: $0) } ?? ""
      }
      // Russian Windows writes ZIP files with the letters of DOS.
      return String(validatingUTF8: bytes)
        ?? String(data: Data(bytes: bytes, count: strlen(bytes)), encoding: .dosCyrillic) ?? ""
    }

    private var kind: Int32 { archive_format(archive) & Kind.mask }

    func write(to file: URL) throws {
      let target = open(file.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
      guard target >= 0 else { throw CocoaError(.fileWriteUnknown) }
      defer { close(target) }
      if archive_read_data_into_fd(archive, target) < Status.warning { throw failure(of: archive) }
    }
  }

  private enum Kind {
    static let mask: Int32 = 0xff0000
    static let zip: Int32 = 0x50000
    static let raw: Int32 = 0x90000
  }

  private enum Status {
    static let end: Int32 = 1
    static let warning: Int32 = -20
  }

  /// Until `visit` returns false.
  func read(_ visit: (Entry) throws -> Bool) throws {
    // Names are read with the letters of the thread, by default only English.
    let letters = newlocale(LC_CTYPE_MASK, "UTF-8", nil)
    let before = uselocale(letters)
    defer {
      uselocale(before)
      freelocale(letters)
    }
    guard let archive = archive_read_new() else { throw CocoaError(.fileReadUnknown) }
    defer { archive_read_free(archive) }
    _ = archive_read_support_filter_all(archive)
    _ = archive_read_support_format_all(archive)
    // Takes anything, so only for what is surely compressed.
    if try isCompressed() { _ = archive_read_support_format_raw(archive) }
    // An empty one is refused.
    if let password, !password.isEmpty { _ = archive_read_add_passphrase(archive, password) }
    guard archive_read_open_filename(archive, path, 64 * 1024) >= Status.warning else {
      throw failure(of: archive)
    }
    var index = 0
    while true {
      var entry: OpaquePointer?
      let status = archive_read_next_header(archive, &entry)
      if status == Status.end { return }
      guard status >= Status.warning, let entry else { throw failure(of: archive) }
      if try !visit(Entry(archive: archive, entry: entry, index: index)) { return }
      index += 1
    }
  }

  /// How GZ, BZ2, XZ, ZST and LZ4 files begin.
  private static let compressed: [[UInt8]] = [
    [0x1F, 0x8B], [0x42, 0x5A, 0x68], [0xFD, 0x37, 0x7A, 0x58, 0x5A, 0x00],
    [0x28, 0xB5, 0x2F, 0xFD], [0x04, 0x22, 0x4D, 0x18],
  ]

  private func isCompressed() throws -> Bool {
    let file = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
    defer { try? file.close() }
    let start = try file.read(upToCount: 6) ?? Data()
    return Self.compressed.contains { start.starts(with: $0) }
  }

  /// Into the new `folder`, which goes away again when something fails.
  func unpackAll(into folder: URL, onlyName: String) throws {
    let files = FileManager.default
    try files.createDirectory(at: folder, withIntermediateDirectories: false)
    do {
      try read { entry in
        guard let target = place(entry.name.isEmpty ? onlyName : entry.name, in: folder) else {
          return true
        }
        if entry.isFolder {
          try files.createDirectory(at: target, withIntermediateDirectories: true)
        } else if entry.isFile {
          try files.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
          try entry.write(to: target)
        }
        return true
      }
    } catch {
      try? files.removeItem(at: folder)
      throw error
    }
  }
}

private func failure(of archive: OpaquePointer) -> ArchiveError {
  let message = archive_error_string(archive).map { String(cString: $0) } ?? ""
  let words = message.lowercased()
  if words.contains("passphrase") { return .password }
  if words.contains("crypt") { return .protected }
  return .damaged(message)
}

/// Nil for a path that leads out of `folder`.
func place(_ path: String, in folder: URL) -> URL? {
  let parts = path.replacingOccurrences(of: "\\", with: "/").split(separator: "/")
    .filter { $0 != "." }
  if parts.isEmpty || parts.contains("..") { return nil }
  return parts.reduce(folder) { parent, name in
    parent.appendingPathComponent(name.replacingOccurrences(of: ":", with: "_"))
  }
}

extension String.Encoding {
  fileprivate static let dosCyrillic = String.Encoding(
    rawValue: CFStringConvertEncodingToNSStringEncoding(
      CFStringEncoding(CFStringEncodings.dosRussian.rawValue)))
}
