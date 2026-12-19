import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:mornye/services/downloaded_embedded_cover_resolver.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mornye/providers/settings_provider.dart';
import 'package:mornye/services/cover_cache_manager.dart';
import 'package:mornye/services/cover_store.dart';
import 'package:mornye/theme/app_motion.dart';
import 'package:mornye/widgets/app_icon.dart';
import 'package:mornye/widgets/cached_cover_image.dart';

class PlayerArtwork extends StatelessWidget {
  /// Shared decode for the mini player and the full player's blurred cover.
  static const miniCacheWidth = 132;

  static const _grownFrom = 0.94;

  /// An HTTP(S) URL, file URI, absolute local artwork path, or `network://`
  /// cover reference.
  final String? artUri;
  final String? trackAnimation;
  final ColorScheme colorScheme;
  final int? cacheWidth;
  final double iconSize;

  /// Fades a new cover in over the previous one once the new image has a
  /// frame, so a track change never shows an empty or half-decoded cover.
  /// Null, a zero duration or reduced motion swap the cover at once.
  final AppMotionSpec? crossfade;

  /// With [crossfade], the new cover also grows from 0.94 on this motion
  /// while it fades in.
  final AppMotionSpec? crossfadeScale;

  /// A song file on this device whose own artwork shows when [artUri]
  /// cannot load. Not read with [crossfade].
  final String? songFile;

  /// Null artwork during a native FLAC preparation is not confirmed absence.
  /// Keep the last visual only until the current song's result arrives.
  final bool embeddedArtworkPending;
  final bool holdPendingArtwork;

  /// The selected file's verified row image, for display only while the
  /// normal full-resolution pipeline catches up. Never a persisted cover.
  final String? pendingPreviewUri;

  const PlayerArtwork({
    super.key,
    required this.artUri,
    this.trackAnimation,
    required this.colorScheme,
    this.cacheWidth,
    this.iconSize = 40,
    this.crossfade,
    this.crossfadeScale,
    this.songFile,
    this.embeddedArtworkPending = false,
    this.holdPendingArtwork = false,
    this.pendingPreviewUri,
  });

  // A full-bleed cover is drawn about this tall against the screen's long side.
  static const _fullBleedHeight = 0.66;
  static const _transitionCacheMax = 2048;

  /// Share one full-size decode while artwork moves between player panels.
  /// A full-bleed cover is scaled to its box's height and cropped at the
  /// sides, so the decode must cover that height, not only the width.
  static int transitionCacheWidth(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final side = math.max(
      size.shortestSide,
      size.longestSide * _fullBleedHeight,
    );
    return (side * MediaQuery.devicePixelRatioOf(context)).round().clamp(
      1,
      _transitionCacheMax,
    );
  }

  Widget _placeholder() => Container(
    color: colorScheme.surfaceContainerHighest,
    child: AppIcon(
      Icons.music_note,
      size: iconSize,
      color: colorScheme.onSurfaceVariant,
    ),
  );

  /// What shows when the cover cannot load: the artwork inside [songFile]
  /// when there is one, otherwise the placeholder.
  Widget _unavailable(Widget placeholder) {
    if (songFile == null) return placeholder;
    return EmbeddedCoverFallback(
      key: ValueKey(artUri),
      songFile: songFile,
      placeholder: placeholder,
      builder: (_, preview) => Image(
        image: coverImageProvider(preview, cacheWidth: cacheWidth)!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final animation = trackAnimation;
    if (animation != null &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled) {
      return Consumer(
        builder: (context, ref, _) {
          if (!ref.watch(
            settingsProvider.select((s) => s.motionArtworkEnabled),
          )) {
            return _still(context);
          }
          return Image(
            key: ValueKey(animation),
            image: coverImageProvider(animation, cacheWidth: cacheWidth)!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _still(context),
          );
        },
      );
    }
    return _still(context);
  }

  Widget _still(BuildContext context) {
    final uri = embeddedArtworkPending && artUri == null
        ? pendingPreviewUri
        : artUri;
    if (holdPendingArtwork) {
      return _PendingPlayerCover(
        uri: uri,
        pending: embeddedArtworkPending,
        builder: _buildCover,
      );
    }
    return _buildCover(context, uri);
  }

  Widget _buildCover(BuildContext context, String? uri) {
    final motion = crossfade;
    if (motion != null &&
        motion.duration > Duration.zero &&
        !MediaQuery.disableAnimationsOf(context)) {
      return _ArtworkCrossfade(
        artUri: uri,
        motion: motion,
        scale: crossfadeScale,
        builder: _layer,
      );
    }
    final placeholder = _placeholder();

    final prepared = _prepared(uri);
    if (prepared != null) return prepared;
    if (isHttpCoverUrl(uri)) {
      return CachedNetworkImage(
        imageUrl: uri!,
        fit: BoxFit.cover,
        cacheManager: CoverCacheManager.instance,
        memCacheWidth: cacheWidth,
        fadeInDuration: Duration.zero,
        fadeOutDuration: const Duration(milliseconds: 0),
        useOldImageOnUrlChange: true,
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => _unavailable(placeholder),
      );
    }
    final image = coverImageProvider(uri, cacheWidth: cacheWidth);
    if (image == null) {
      return pendingCover(
        uri,
        placeholder: placeholder,
        builder: (context) => _buildCover(context, uri),
      );
    }
    return Image(
      image: image,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => _unavailable(placeholder),
    );
  }

  Widget? _prepared(String? uri) {
    final path = coverFilePath(uri);
    if (path == null) return null;
    if (PlaybackArtworkCache.hasImage(path, cacheWidth)) {
      return _PreparedPlaybackImage(path: path, width: cacheWidth!);
    }
    return null;
  }

  /// One cover of a crossfade. [onShown] runs once it shows something final:
  /// its first frame, an error or the placeholder of a cover without image.
  Widget _layer(BuildContext context, String? uri, VoidCallback onShown) {
    final prepared = _prepared(uri);
    if (prepared != null) {
      onShown();
      return prepared;
    }
    final placeholder = _placeholder();
    final image = coverImageProvider(uri, cacheWidth: cacheWidth);
    if (image == null) {
      if (!CoverStore.fetches(uri)) onShown();
      return pendingCover(
        uri,
        placeholder: placeholder,
        builder: (context) => _layer(context, uri, onShown),
      );
    }
    return Image(
      image: image,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      frameBuilder: (_, child, frame, synchronous) {
        if (frame == null && !synchronous) return placeholder;
        onShown();
        return child;
      },
      errorBuilder: (_, _, _) {
        onShown();
        return placeholder;
      },
    );
  }
}

class _PendingPlayerCover extends StatefulWidget {
  const _PendingPlayerCover({
    required this.uri,
    required this.pending,
    required this.builder,
  });
  final String? uri;
  final bool pending;
  final Widget Function(BuildContext, String?) builder;

  @override
  State<_PendingPlayerCover> createState() => _PendingPlayerCoverState();
}

class _PendingPlayerCoverState extends State<_PendingPlayerCover> {
  String? _last;
  @override
  Widget build(BuildContext context) {
    if (!widget.pending || widget.uri != null) _last = widget.uri;
    return widget.builder(
      context,
      widget.pending ? widget.uri ?? _last : widget.uri,
    );
  }
}

class _PreparedPlaybackImage extends StatefulWidget {
  const _PreparedPlaybackImage({required this.path, required this.width});
  final String path;
  final int width;

  @override
  State<_PreparedPlaybackImage> createState() => _PreparedPlaybackImageState();
}

class _PreparedPlaybackImageState extends State<_PreparedPlaybackImage> {
  ui.Image? _image;
  @override
  void initState() {
    super.initState();
    _image = PlaybackArtworkCache.imageForPath(widget.path, widget.width);
  }

  @override
  void didUpdateWidget(covariant _PreparedPlaybackImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path == widget.path &&
        oldWidget.width == widget.width &&
        _image != null) {
      return;
    }
    final next = PlaybackArtworkCache.imageForPath(widget.path, widget.width);
    _image?.dispose();
    _image = next;
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image != null) {
      return RawImage(
        image: image,
        fit: BoxFit.cover,
        filterQuality: ui.FilterQuality.medium,
      );
    }
    return Image(
      image: coverImageProvider(widget.path, cacheWidth: widget.width)!,
      fit: BoxFit.cover,
      gaplessPlayback: true,
    );
  }
}

class _ArtworkLayer {
  _ArtworkLayer(this.uri, this.opacity, {this.swaps = false});

  final String? uri;
  final AnimationController opacity;

  /// Arrived while the crossfade was hidden: shows at once when it can.
  final bool swaps;
  final key = UniqueKey();
  bool shown = false;
}

/// Keeps the previous cover under the new one until the new one has a frame,
/// then fades the new one in over it.
class _ArtworkCrossfade extends StatefulWidget {
  const _ArtworkCrossfade({
    required this.artUri,
    required this.motion,
    required this.scale,
    required this.builder,
  });

  final String? artUri;
  final AppMotionSpec motion;
  final AppMotionSpec? scale;
  final Widget Function(BuildContext, String?, VoidCallback onShown) builder;

  @override
  State<_ArtworkCrossfade> createState() => _ArtworkCrossfadeState();
}

class _ArtworkCrossfadeState extends State<_ArtworkCrossfade>
    with TickerProviderStateMixin {
  /// Bottom to top; the last is the current cover. A cover still fading in
  /// when the next one arrives keeps fading from where it is, so a skip in
  /// the middle of a fade never jumps.
  late final _layers = [_ArtworkLayer(widget.artUri, _opacity(1))];
  _ArtworkLayer get _current => _layers.last;

  /// The opaque base, one cover still fading in and the newest one.
  static const _maxLayers = 3;

  /// One linear timeline per cover: the fade and the growth each run their
  /// own curve over their own share of it.
  Duration get _total {
    final scale = widget.scale?.duration ?? Duration.zero;
    return scale > widget.motion.duration ? scale : widget.motion.duration;
  }

  Animation<double> _part(_ArtworkLayer layer, AppMotionSpec motion) {
    final total = _total.inMicroseconds;
    final share = total == 0 ? 1.0 : motion.duration.inMicroseconds / total;
    return layer.opacity.drive(
      CurveTween(curve: Interval(0, share, curve: motion.curve)),
    );
  }

  AnimationController _opacity(double value) =>
      AnimationController(vsync: this, value: value, duration: _total);

  /// Whether the crossfade showed when it last checked. A cover that comes
  /// while it is hidden, as under the full player, or in the frame it shows
  /// again, swaps instead of fading in late.
  bool _onScreen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onScreen = TickerMode.valuesOf(context).enabled;
  }

  @override
  void didUpdateWidget(_ArtworkCrossfade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.artUri == _current.uri) return;
    // A cover that never showed is dropped, so rapid skips fade from the
    // last cover on screen rather than from a placeholder.
    if (!_current.shown && _layers.length > 1) {
      _layers.removeLast().opacity.dispose();
    }
    if (_layers.length >= _maxLayers) {
      // Skips faster than a fade: settle the newest cover on screen into
      // the base before the next one fades in over it.
      final base = _current..opacity.value = 1;
      for (final layer in _layers.take(_layers.length - 1)) {
        layer.opacity.dispose();
      }
      _layers
        ..clear()
        ..add(base);
    }
    _layers.add(_ArtworkLayer(widget.artUri, _opacity(0), swaps: !_onScreen));
    _showWhenUnavailable(_current);
  }

  /// Covers under a fully faded-in one no longer show.
  void _dropBelow(_ArtworkLayer layer) {
    final index = _layers.indexOf(layer);
    if (index <= 0) return;
    setState(() {
      for (final hidden in _layers.take(index)) {
        hidden.opacity.dispose();
      }
      _layers.removeRange(0, index);
    });
  }

  /// A network cover the store cannot fetch never draws a frame: fade its
  /// placeholder in once the fetch fails, so the previous song's cover does
  /// not stay on screen.
  void _showWhenUnavailable(_ArtworkLayer layer) {
    final uri = layer.uri;
    if (!CoverStore.fetches(uri) || coverFilePath(uri) != null) return;
    void show([Object? _]) {
      if (!mounted || !identical(layer, _current)) return;
      _show(layer);
      SchedulerBinding.instance.ensureVisualUpdate();
    }

    unawaited(
      CoverStore.instance.file(uri).then((path) {
        if (path == null) show();
      }, onError: show),
    );
  }

  void _show(_ArtworkLayer layer) {
    if (layer.shown) return;
    layer.shown = true;
    // Runs during build: start the fade once this frame is done.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_layers.contains(layer)) return;
      if (layer.swaps) {
        layer.opacity.value = 1;
        _dropBelow(layer);
        return;
      }
      final fade = layer.opacity.animateTo(1);
      fade.whenCompleteOrCancel(() {
        if (!mounted || !_layers.contains(layer)) return;
        if (layer.opacity.isCompleted) _dropBelow(layer);
      });
    });
  }

  @override
  void dispose() {
    for (final layer in _layers) {
      layer.opacity.dispose();
    }
    super.dispose();
  }

  Widget _build(BuildContext context, _ArtworkLayer layer) {
    Widget child = widget.builder(context, layer.uri, () => _show(layer));
    if (widget.scale case final scale?) {
      child = ScaleTransition(
        scale: _part(
          layer,
          scale,
        ).drive(Tween(begin: PlayerArtwork._grownFrom, end: 1.0)),
        child: child,
      );
    }
    return KeyedSubtree(
      key: layer.key,
      child: FadeTransition(opacity: _part(layer, widget.motion), child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [for (final layer in _layers) _build(context, layer)],
    );
  }
}
