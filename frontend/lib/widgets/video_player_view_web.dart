import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/widgets.dart';

class VideoPlayerView extends StatelessWidget {
  final String videoUrl;
  final String posterUrl;

  const VideoPlayerView({
    required this.videoUrl,
    required this.posterUrl,
    super.key,
  });

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    key: ValueKey(videoUrl),
    tagName: 'video',
    onElementCreated: (Object element) {
      final jsEl = element as JSObject;
      jsEl.setProperty('src'.toJS, videoUrl.toJS);
      jsEl.setProperty('poster'.toJS, posterUrl.toJS);
      jsEl.setProperty('controls'.toJS, true.toJS);
      jsEl.setProperty('playsInline'.toJS, true.toJS);
      jsEl.setProperty('preload'.toJS, 'metadata'.toJS);

      final style = jsEl.getProperty<JSObject>('style'.toJS);
      style.setProperty('width'.toJS, '100%'.toJS);
      style.setProperty('height'.toJS, '100%'.toJS);
      style.setProperty('objectFit'.toJS, 'contain'.toJS);
      style.setProperty('backgroundColor'.toJS, '#000'.toJS);
      style.setProperty('borderRadius'.toJS, '10px'.toJS);
    },
  );
}
