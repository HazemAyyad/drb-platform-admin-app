import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

void main() {
  final source = File(
    'android/app/src/main/res/drawable-nodpi/drb_icon_foreground.png',
  );
  final sourceImage = img.decodeImage(source.readAsBytesSync());
  if (sourceImage == null ||
      sourceImage.width != 720 ||
      sourceImage.height != 720) {
    throw StateError('Expected a 720 × 720 source at ${source.path}');
  }

  final launcher = img
      .copyCrop(
        sourceImage,
        x: 120,
        y: 120,
        width: 480,
        height: 480,
      )
      .convert(numChannels: 3);
  final maskable = img
      .copyCrop(
        sourceImage,
        x: 90,
        y: 90,
        width: 540,
        height: 540,
      )
      .convert(numChannels: 3);
  final storePicker = img.copyCrop(
    sourceImage,
    x: 140,
    y: 207,
    width: 440,
    height: 305,
    radius: 26,
  );
  File('assets/images/drb_store_picker.png')
      .writeAsBytesSync(img.encodePng(storePicker));
  const androidDensities = {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  };
  for (final entry in androidDensities.entries) {
    _writePng(
      'android/app/src/main/res/mipmap-${entry.key}/ic_launcher.png',
      launcher,
      entry.value,
    );
  }

  for (final platform in ['ios', 'macos']) {
    final directory = '$platform/Runner/Assets.xcassets/AppIcon.appiconset';
    final catalog =
        jsonDecode(File('$directory/Contents.json').readAsStringSync())
            as Map<String, dynamic>;
    final sizes = <String, int>{};
    for (final entry in catalog['images'] as List<dynamic>) {
      final filename = entry['filename'] as String?;
      if (filename == null) continue;
      final points = double.parse((entry['size'] as String).split('x').first);
      final scale = int.parse((entry['scale'] as String).replaceAll('x', ''));
      sizes[filename] = (points * scale).round();
    }
    for (final entry in sizes.entries) {
      _writePng('$directory/${entry.key}', launcher, entry.value);
    }
  }

  _writePng('web/favicon.png', launcher, 32);
  final manifest = jsonDecode(File('web/manifest.json').readAsStringSync())
      as Map<String, dynamic>;
  for (final entry in manifest['icons'] as List<dynamic>) {
    final size = int.parse((entry['sizes'] as String).split('x').first);
    final artwork = entry['purpose'] == 'maskable' ? maskable : launcher;
    _writePng('web/${entry['src']}', artwork, size);
  }

  final sizes = <int>[16, 32, 48, 64, 128, 256];
  final pngEntries = sizes
      .map((size) => _IconEntry(size, _encodePng(launcher, size)))
      .toList(growable: false);
  final output = File('windows/runner/resources/app_icon.ico');
  output.writeAsBytesSync(_buildIco(pngEntries));
  stdout.writeln(
      'Generated DRB launcher icons and the store picker image.');
}

void _writePng(String path, img.Image source, int size) {
  File(path).writeAsBytesSync(_encodePng(source, size));
}

Uint8List _encodePng(img.Image source, int size) {
  return img.encodePng(img.copyResize(
    source,
    width: size,
    height: size,
    interpolation: img.Interpolation.average,
  ));
}

Uint8List _buildIco(List<_IconEntry> entries) {
  final headerSize = 6 + entries.length * 16;
  final totalSize = headerSize +
      entries.fold<int>(0, (sum, entry) => sum + entry.pngBytes.length);
  final data = ByteData(totalSize);
  var offset = 0;

  void writeUint8(int value) => data.setUint8(offset++, value);
  void writeUint16(int value) {
    data.setUint16(offset, value, Endian.little);
    offset += 2;
  }

  void writeUint32(int value) {
    data.setUint32(offset, value, Endian.little);
    offset += 4;
  }

  writeUint16(0);
  writeUint16(1);
  writeUint16(entries.length);

  var imageOffset = headerSize;
  for (final entry in entries) {
    writeUint8(entry.size == 256 ? 0 : entry.size);
    writeUint8(entry.size == 256 ? 0 : entry.size);
    writeUint8(0);
    writeUint8(0);
    writeUint16(1);
    writeUint16(32);
    writeUint32(entry.pngBytes.length);
    writeUint32(imageOffset);
    imageOffset += entry.pngBytes.length;
  }

  final bytes = data.buffer.asUint8List();
  var pngOffset = headerSize;
  for (final entry in entries) {
    bytes.setRange(
        pngOffset, pngOffset + entry.pngBytes.length, entry.pngBytes);
    pngOffset += entry.pngBytes.length;
  }
  return bytes;
}

class _IconEntry {
  const _IconEntry(this.size, this.pngBytes);

  final int size;
  final Uint8List pngBytes;
}
