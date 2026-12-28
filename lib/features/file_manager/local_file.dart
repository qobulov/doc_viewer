import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

/// Pictures that Android and Flutter can draw themselves.
const previewedImages = {
  'jpg', 'jpeg', 'jfif', 'png', 'webp', 'gif', 'bmp', 'ico', //
  'heic', 'heif', 'avif',
};

/// Pictures that are turned into PNG first.
const convertedImages = {'tif', 'tiff', 'psd', 'tga'};

enum FileCategory {
  pdf(Icons.picture_as_pdf_rounded, Color(0xFFC93F3F), {'pdf'}),
  office(Icons.article_rounded, Color(0xFF2F66B5), {
    'docx', 'docm', 'dotx', 'dotm', 'doc', 'dot', 'odt', 'ott', 'rtf', //
    'xlsx', 'xlsm', 'xltx', 'xltm', 'xls', 'xlt', 'ods', 'ots',
    'pptx', 'pptm', 'ppsx', 'potx', 'ppt', 'pps', 'pot', 'odp', 'otp',
  }),
  books(Icons.menu_book_rounded, Color(0xFF8A5A3C), {'epub', 'fb2'}),
  images(Icons.image_rounded, Color(0xFF8E55B8), {
    ...previewedImages,
    ...convertedImages,
  }),
  video(Icons.play_arrow_rounded, Color(0xFFB8437A), {
    'mp4', 'm4v', 'mkv', 'webm', 'mov', '3gp', '3g2', 'avi', 'flv', //
    'mpg', 'mpeg', 'm2ts', 'vob',
  }),
  audio(Icons.music_note_rounded, Color(0xFF3F7F8C), {
    'mp3', 'm4a', 'm4b', 'aac', 'ogg', 'oga', 'opus', 'wav', 'flac', //
    'amr', 'mka', 'ac3', 'mid', 'midi',
  }),
  text(Icons.notes_rounded, Color(0xFF55708A), {
    'txt', 'md', 'markdown', 'csv', 'tsv', 'log', 'json', 'xml', //
    'srt', 'vtt', 'vcf', 'ics', 'eml', 'nfo', 'tex',
  }),
  code(Icons.code_rounded, Color(0xFF0E7C7C), {
    'yaml', 'yml', 'toml', 'ini', 'conf', 'cfg', 'env', 'properties', 'lock', //
    'dockerfile', 'containerfile', 'tf', 'tfvars', 'hcl', 'nix', 'service',
    'sh', 'bash', 'zsh', 'fish', 'bat', 'cmd', 'ps1',
    'go', 'mod', 'sum', 'py', 'rb', 'php', 'pl', 'lua', 'r', 'jl', 'ex', 'exs',
    'js', 'mjs', 'cjs', 'jsx', 'ts', 'tsx', 'vue', 'svelte', 'astro',
    'html', 'htm', 'css', 'scss', 'sass', 'less', 'svg', 'graphql', 'gql',
    'java', 'kt', 'kts', 'gradle', 'groovy', 'scala', 'dart', 'swift', 'm',
    'c', 'h', 'cc', 'cpp', 'cxx', 'hpp', 'cs', 'fs', 'vb', 'rs', 'zig', 'asm',
    'sql', 'prisma', 'proto', 'jsonl', 'json5', 'jsonc', 'ipynb', 'plist',
    'tmpl', 'tpl', 'j2', 'ejs', 'hbs', 'mk', 'cmake', 'diff', 'patch', 'http',
    'gitignore', 'dockerignore', 'gitattributes', 'editorconfig',
  }),
  archives(Icons.folder_zip_rounded, Color(0xFFA9702E), {
    'zip', 'rar', '7z', 'tar', 'tgz', 'gz', 'bz2', 'tbz2', 'xz', 'txz', //
    'zst', 'lz4', 'jar', 'war', 'apk', 'apks', 'xapk', 'aab', 'aar', 'ipa',
    'cbz', 'cbr', 'cab', 'iso', 'deb', 'rpm', 'cpio', 'whl',
  }),
  fonts(Icons.text_fields_rounded, Color(0xFF7A5C99), {'ttf', 'otf'}),
  certificates(Icons.verified_user_rounded, Color(0xFF4C6A92), {
    'pfx',
    'p12',
    'cer',
    'crt',
  }),
  other(Icons.insert_drive_file_rounded, Color(0xFF7A7A85), {});

  const FileCategory(this.icon, this.color, this.extensions);

  final IconData icon;

  /// Tells the types apart at a glance; readable on light and dark.
  final Color color;
  final Set<String> extensions;

  String labelIn(AppLocalizations l10n) => switch (this) {
    pdf => 'PDF',
    office => 'Office',
    books => l10n.categoryBooks,
    images => l10n.categoryImages,
    video => l10n.categoryVideo,
    audio => l10n.categoryAudio,
    text => l10n.categoryText,
    code => l10n.categoryCode,
    archives => l10n.categoryArchives,
    fonts => l10n.categoryFonts,
    certificates => l10n.categoryCertificates,
    other => l10n.categoryOther,
  };

  /// A copy of a recent file stays in the app. A signature key must not, and
  /// films would push everything else out.
  bool get staysInRecent => switch (this) {
    video || audio || fonts || certificates || other => false,
    _ => true,
  };

  /// These viewers only read, so a file with a path needs no copy.
  bool get isOnlyRead => switch (this) {
    video || audio || fonts || other => true,
    _ => false,
  };

  /// These have no extension; "Dockerfile.dev" is a Dockerfile too.
  static final _codeName = RegExp(
    r'^(dockerfile|containerfile|makefile|jenkinsfile|vagrantfile|procfile|'
    r'gemfile|rakefile|caddyfile|justfile|\.env)(\.|$)|^\.[^.]+(rc|ignore)$',
    caseSensitive: false,
  );

  static FileCategory of(String name) {
    if (_codeName.hasMatch(name)) return code;
    // ".gitignore" is only an extension.
    final extension = extensionOf(name.startsWith('.') ? 'x$name' : name);
    return values.firstWhere(
      (category) => category.extensions.contains(extension),
      orElse: () => other,
    );
  }
}

/// Lower case, without the dot; empty when the name has none.
String extensionOf(String name) {
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot + 1).toLowerCase();
}

class LocalFile {
  LocalFile({
    required this.name,
    required this.path,
    required this.size,
    this.page = 1,
    this.uri,
    this.modified = 0,
    this.isOriginal = false,
  });

  final String name;
  final String path;
  final int size;

  /// The page of a PDF where the user stopped.
  final int page;

  /// The original in a folder the user added; null for any other file.
  final String? uri;

  /// When the original was changed last, as it was opened; 0 when unknown.
  final int modified;

  /// The path is the user's own file, not a copy that the app may move.
  final bool isOriginal;

  LocalFile copyWith({String? path, int? size, int? page, int? modified}) =>
      LocalFile(
        name: name,
        path: path ?? this.path,
        size: size ?? this.size,
        page: page ?? this.page,
        uri: uri,
        modified: modified ?? this.modified,
        isOriginal: isOriginal,
      );

  String get extension => extensionOf(name);

  /// The name without the extension.
  String get baseName =>
      extension.isEmpty ? name : name.substring(0, name.lastIndexOf('.'));

  bool get isMarkdown => extension == 'md' || extension == 'markdown';

  /// Shown as a page or as code.
  bool get isWebPage => const {'html', 'htm', 'svg'}.contains(extension);

  /// Where the user stopped; null at the start.
  String? placeIn(AppLocalizations l10n) => page <= 1
      ? null
      : category == FileCategory.books
      ? l10n.chapterNumber(page)
      : l10n.pageNumber(page);

  String get kindAndSize => [
    if (extension.isNotEmpty) extension.toUpperCase(),
    formatSize(size),
  ].join(' · ');

  FileCategory get category => FileCategory.of(name);

  /// The picker copies a file to a new path each time, so the path cannot tell
  /// that the same document was opened again.
  bool isSameDocument(LocalFile other) => uri != null && other.uri != null
      ? uri == other.uri
      : name == other.name && size == other.size;
}

String formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}
