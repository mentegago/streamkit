extension YouTubeStringExtension on String {
  /// Store handles and channel IDs independently of the current broadcast.
  String? get youtubeChannel {
    var value = trim();
    if (value.contains('/')) {
      final uri = Uri.tryParse(value.contains('://') ? value : 'https://$value');
      if (uri == null ||
          !['http', 'https'].contains(uri.scheme) ||
          !['youtube.com', 'www.youtube.com', 'm.youtube.com'].contains(uri.host)) {
        return null;
      }
      final parts = uri.pathSegments.where((part) => part.isNotEmpty).toList();
      if (parts.isNotEmpty && ['live', 'streams', 'videos', 'featured'].contains(parts.last)) {
        parts.removeLast();
      }
      if (parts.length == 1 && parts.first.startsWith('@')) {
        value = parts.first;
      } else if (parts.length == 2 && parts.first == 'channel') {
        value = parts.last;
      } else {
        return null;
      }
    }
    if (RegExp(r'^UC[a-zA-Z0-9_-]{22}$').hasMatch(value)) return value;
    return RegExp(r'^@[\p{L}\p{M}\p{N}_.·-]{1,30}$', unicode: true).hasMatch(value)
        ? value
        : null;
  }

  String? get youtubeVideoId {
    final input = trim();
    final id = RegExp(r'^[a-zA-Z0-9_-]{11}$');
    if (id.hasMatch(input)) return input;
    final uri = Uri.tryParse(input.contains('://') ? input : 'https://$input');
    if (uri == null || !{'http', 'https'}.contains(uri.scheme)) return null;

    final host = uri.host;
    final parts = uri.pathSegments;
    if (host == 'youtu.be' || host == 'www.youtu.be') {
      return parts.isNotEmpty && id.hasMatch(parts.first) ? parts.first : null;
    }
    if (!const [
      'youtube.com',
      'youtube-nocookie.com',
    ].any((domain) => host == domain || host.endsWith('.$domain'))) {
      return null;
    }

    final video = uri.queryParameters['v'];
    if (video != null && id.hasMatch(video)) return video;
    final prefix = parts.indexWhere(const {'embed', 'v', 'e', 'live', 'video'}.contains);
    if (prefix < 0 || prefix + 1 >= parts.length) return null;
    final candidate = parts[prefix + 1];
    return id.hasMatch(candidate) ? candidate : null;
  }
}
