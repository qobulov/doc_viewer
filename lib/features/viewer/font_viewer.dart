import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../file_manager/local_file.dart';
import 'viewer_message.dart';
import 'viewer_scaffold.dart';

/// Whether all parts that a TTF or OTF file promises are inside of it.
bool isWholeFont(Uint8List bytes) {
  if (bytes.length < 12) return false;
  final data = ByteData.sublistView(bytes);
  const kinds = {0x00010000, 0x4F54544F, 0x74727565}; // 1.0, "OTTO", "true"
  if (!kinds.contains(data.getUint32(0))) return false;
  final count = data.getUint16(4);
  if (count == 0 || 12 + count * 16 > bytes.length) return false;
  return [
    for (var at = 12; at < 12 + count * 16; at += 16)
      data.getUint32(at + 8) + data.getUint32(at + 12),
  ].every((end) => end <= bytes.length);
}

/// Texts written in the font of the file.
class FontViewer extends StatefulWidget {
  const FontViewer({super.key, required this.file});

  final LocalFile file;

  @override
  State<FontViewer> createState() => _FontViewerState();
}

class _FontViewerState extends State<FontViewer> {
  static const _samples = [
    'Toshkent — go‘zal shahar',
    'The quick brown fox jumps over the lazy dog',
    'Съешь ещё этих мягких французских булок',
    'ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz',
    '0123456789 .,:;!?() + − × ÷ = % & @ #',
  ];

  // A font stays loaded, so each file needs a name of its own.
  late final _family = 'file:${widget.file.path}:${widget.file.size}';
  late final Future<void> _loaded = _load();

  Future<void> _load() async {
    final bytes = await File(widget.file.path).readAsBytes();
    // The loader does not tell when it has refused a font.
    if (!isWholeFont(bytes)) throw const FormatException('Not a font');
    final loader = FontLoader(_family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  @override
  Widget build(BuildContext context) => ViewerScaffold(
    file: widget.file,
    body: FutureBuilder(
      future: _loaded,
      builder: (context, state) => state.hasError
          ? ViewerMessage(
              title: context.l10n.cannotShowFont,
              detail: context.l10n.maybeDamaged,
            )
          : state.connectionState != ConnectionState.done
          ? const Center(child: CircularProgressIndicator.adaptive())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                for (final size in const [18.0, 28.0, 44.0]) ...[
                  Text(
                    '${size.round()}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  for (final sample in _samples)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        sample,
                        style: TextStyle(fontFamily: _family, fontSize: size),
                      ),
                    ),
                  const SizedBox(height: 16),
                ],
              ],
            ),
    ),
  );
}
