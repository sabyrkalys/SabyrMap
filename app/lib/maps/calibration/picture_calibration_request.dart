import 'package:flutter_riverpod/flutter_riverpod.dart';

final pictureCalibrationProvider = NotifierProvider<PictureCalibrationRequest, String?>(PictureCalibrationRequest.new);

class PictureCalibrationRequest extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? path) => state = path;
}
