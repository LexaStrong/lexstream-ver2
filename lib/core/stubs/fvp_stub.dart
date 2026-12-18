import 'package:video_player/video_player.dart';

void registerWith({Map<String, dynamic>? options}) {}

extension FvpControllerStub on VideoPlayerController {
  void setAudioTracks(List<int> tracks) {}
  void setVideoTracks(List<int> tracks) {}
  void setSubtitleTracks(List<int> tracks) {}
  void setBufferRange({int? min, int? max}) {}
  List<int> getActiveVideoTracks() => const [];
  List<int> getActiveAudioTracks() => const [];
  dynamic getMediaInfo() => null;
}
