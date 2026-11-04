import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

String decodeQrImage(Uint8List bytes) {
  img.Image? decodedImage;
  try {
    decodedImage = img.decodeImage(bytes);
  } on RangeError {
    throw const FormatException('The selected file is not a supported image.');
  } on FormatException {
    throw const FormatException('The selected file is not a supported image.');
  }

  if (decodedImage == null) {
    throw const FormatException('The selected file is not a supported image.');
  }

  final rgbaImage = decodedImage.convert(numChannels: 4);
  final pixelBytes = rgbaImage.getBytes(order: img.ChannelOrder.abgr);
  final pixels = Int32List.view(
    pixelBytes.buffer,
    pixelBytes.offsetInBytes,
    pixelBytes.lengthInBytes ~/ Int32List.bytesPerElement,
  );
  final source = RGBLuminanceSource(rgbaImage.width, rgbaImage.height, pixels);
  final bitmap = BinaryBitmap(GlobalHistogramBinarizer(source));
  return QRCodeReader().decode(bitmap).text;
}
