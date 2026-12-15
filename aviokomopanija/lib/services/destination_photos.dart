import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

const photoTypes = XTypeGroup(
  label: 'Fotografije',
  extensions: ['jpg', 'jpeg', 'png', 'webp'],
  mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
  uniformTypeIdentifiers: ['public.jpeg', 'public.png', 'org.webmproject.webp'],
);

Future<List<XFile>> selectPhotos(bool gallery) async {
  if (gallery) return openFiles(acceptedTypeGroups: [photoTypes]);
  final file = await openFile(acceptedTypeGroups: [photoTypes]);
  return [?file];
}

String _jpeg((int, int, Uint8List) input) {
  final (width, height, pixels) = input;
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: pixels.buffer,
    bytesOffset: pixels.offsetInBytes,
    numChannels: 4,
  );
  return 'data:image/jpeg;base64,${base64Encode(img.encodeJpg(image, quality: 80))}';
}

Future<String> preparePhoto(XFile file, {required bool gallery}) async {
  if (await file.length() > 20 * 1024 * 1024) {
    throw StateError('Odaberite fotografiju manju od 20 MB.');
  }
  final limit = gallery ? 800 : 1200;
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes()),
    getTargetSize: (w, h) {
      final longest = w > h ? w : h;
      final scale = longest > limit ? limit / longest : 1.0;
      return ui.TargetImageSize(
        width: (w * scale).round().clamp(1, limit),
        height: (h * scale).round().clamp(1, limit),
      );
    },
  );
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      final bytes = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      return await compute(_jpeg, (
        image.width,
        image.height,
        bytes!.buffer.asUint8List(),
      ));
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
