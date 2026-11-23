import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../core/localization/app_language.dart';
import '../services/listing_video_service.dart';
import '../widgets/listing_images.dart';

class ListingVideoScreen extends StatefulWidget {
  const ListingVideoScreen({
    super.key,
    required this.source,
    this.trimDuration,
    this.allowLocal = false,
  });

  final String source;
  final Duration? trimDuration;
  final bool allowLocal;

  @override
  State<ListingVideoScreen> createState() => _ListingVideoScreenState();
}

class _ListingVideoScreenState extends State<ListingVideoScreen> {
  VideoPlayerController? _controller;
  late final Future<void> _loading = _initialize();

  VideoPlayerController get _player => _controller!;

  Future<void> _initialize() async {
    final source = widget.source;
    if (isRemoteListingMedia(source)) {
      _controller = VideoPlayerController.networkUrl(Uri.parse(source));
    } else if (widget.allowLocal) {
      _controller = VideoPlayerController.file(File(source));
    } else {
      throw const FormatException('Invalid video URL');
    }
    await _player.initialize();
  }

  int _start = 0;

  String _time(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  void dispose() {
    unawaited(_controller?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = widget.trimDuration;
    final selecting = duration != null;
    final length = ListingVideoService.clipSeconds;
    final lastStart = selecting ? duration.inSeconds - length : 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          selecting
              ? context.tr('Choose the video clip', 'ভিডিওর অংশ বাছুন')
              : context.tr('Property video', 'বাসার ভিডিও'),
        ),
      ),
      body: FutureBuilder<void>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(
                context.tr(
                  'This video could not be opened.',
                  'ভিডিওটি খোলা যায়নি।',
                ),
              ),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ColoredBox(
                    color: Colors.black,
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: _player.value.aspectRatio,
                        child: VideoPlayer(_player),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (selecting) ...[
                Text(
                  context.tr(
                    'Choose where your $length-second clip starts.',
                    '$length সেকেন্ডের ভিডিও কোথা থেকে শুরু হবে, সেটি বাছুন।',
                  ),
                ),
                const SizedBox(height: 8),
                Text('${_time(_start)} – ${_time(_start + length)}'),
                if (lastStart > 0)
                  Slider(
                    max: lastStart.toDouble(),
                    value: _start.toDouble(),
                    label: _time(_start),
                    onChanged: (value) =>
                        setState(() => _start = value.round()),
                    onChangeEnd: (_) =>
                        _player.seekTo(Duration(seconds: _start)),
                  ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, _start),
                  child: Text(
                    context.tr('Use this clip', 'এই অংশ ব্যবহার করুন'),
                  ),
                ),
              ] else ...[
                VideoProgressIndicator(_player, allowScrubbing: true),
                const SizedBox(height: 8),
                ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: _player,
                  builder: (context, value, _) => IconButton(
                    tooltip: value.isPlaying
                        ? context.tr('Pause', 'থামান')
                        : context.tr('Play', 'চালান'),
                    onPressed: value.isPlaying ? _player.pause : _player.play,
                    icon: Icon(
                      value.isPlaying
                          ? Icons.pause_circle_rounded
                          : Icons.play_circle_rounded,
                    ),
                    iconSize: 40,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
