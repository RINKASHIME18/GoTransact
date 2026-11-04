import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:geotransact_habit_tracker/utils/qr_image_decoder.dart';
import 'package:zxing2/qrcode.dart';

void main() {
  test('decodes a generated handshake QR image', () {
    const payload = 'handshake:post-123:seller-456';
    const scale = 8;
    final matrix = Encoder.encode(payload, ErrorCorrectionLevel.h).matrix!;
    final qrImage = img.Image(
      width: matrix.width * scale,
      height: matrix.height * scale,
      numChannels: 4,
    );
    img.fill(qrImage, color: img.ColorRgba8(255, 255, 255, 255));

    for (var x = 0; x < matrix.width; x++) {
      for (var y = 0; y < matrix.height; y++) {
        if (matrix.get(x, y) == 1) {
          img.fillRect(
            qrImage,
            x1: x * scale,
            y1: y * scale,
            x2: x * scale + scale - 1,
            y2: y * scale + scale - 1,
            color: img.ColorRgba8(0, 0, 0, 255),
          );
        }
      }
    }

    final pngBytes = Uint8List.fromList(img.encodePng(qrImage));
    expect(decodeQrImage(pngBytes), payload);
  });

  test('rejects a file that is not an image', () {
    expect(
      () => decodeQrImage(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<FormatException>()),
    );
  });
}
