import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';

class VideoMediaPage extends StatefulWidget {
  final String title;
  final String videoUrl;
  const VideoMediaPage({super.key, required this.title, required this.videoUrl});

  @override
  State<VideoMediaPage> createState() => _VideoMediaPageState();
}

class _VideoMediaPageState extends State<VideoMediaPage> {
  late VideoPlayerController _video;
  ChewieController? _chewie;

  @override
  void initState() {
    super.initState();
    _video = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
      ..initialize().then((_) {
        _chewie = ChewieController(
          videoPlayerController: _video,
          autoPlay: true,
          looping: false,
          allowPlaybackSpeedChanging: true,
          aspectRatio: _video.value.aspectRatio,
        );
        if (mounted) setState(() {});
      });
  }

  @override
  void dispose() {
    _chewie?.dispose();
    _video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(widget.title)),
      body: Center(
        child: _chewie != null
            ? Chewie(controller: _chewie!)
            : const CircularProgressIndicator(color: Colors.white),
      ),
    );
  }
}
