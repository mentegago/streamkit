extension YouTubeStringExtension on String {
  /// Store handles and channel IDs independently of the current broadcast.
  String? get youtubeChannel {
    var value = trim();
    if (value.contains('/')) {
      final uri =
          Uri.tryParse(value.contains('://') ? value : 'https://$value');
      if (uri == null ||
          !['http', 'https'].contains(uri.scheme) ||
          !['youtube.com', 'www.youtube.com', 'm.youtube.com']
              .contains(uri.host)) {
        return null;
      }
      final parts = uri.pathSegments.where((part) => part.isNotEmpty).toList();
      if (parts.isNotEmpty &&
          ['live', 'streams', 'videos', 'featured'].contains(parts.last)) {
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
    return RegExp(r'^@[\p{L}\p{M}\p{N}_.·-]{1,30}$', unicode: true)
            .hasMatch(value)
        ? value
        : null;
  }

  String? get youtubeVideoId {
    final String input = this;

    // Regular expression to validate a YouTube video ID
    final RegExp idRegExp = RegExp(r'^[a-zA-Z0-9_-]{11}$');

    // If input matches the video ID pattern, return it directly
    if (idRegExp.hasMatch(input)) {
      return input;
    }

    String url = input;

    // Add 'http://' if the scheme is missing
    if (!url.startsWith(RegExp(r'https?://'))) {
      url = 'http://$url';
    }

    // Try to parse the input as a URI
    Uri? uri = Uri.tryParse(url);

    if (uri != null) {
      // Handle youtube.com URLs
      if (uri.host == 'youtube.com' ||
          uri.host.endsWith('.youtube.com') ||
          uri.host == 'youtube-nocookie.com' ||
          uri.host.endsWith('.youtube-nocookie.com')) {
        // Check for 'v' parameter in query
        String? vId = uri.queryParameters['v'];
        if (vId != null && idRegExp.hasMatch(vId)) {
          return vId;
        }

        List<String> pathSegments = uri.pathSegments;

        // Handle '/embed/VIDEO_ID', '/v/VIDEO_ID', '/e/VIDEO_ID', '/live/VIDEO_ID'
        if (pathSegments.isNotEmpty) {
          int index = pathSegments.indexWhere((segment) =>
              segment == 'embed' ||
              segment == 'v' ||
              segment == 'e' ||
              segment == 'live' ||
              segment == 'video');

          if (index != -1) {
            // For '/video/VIDEO_ID/...'
            if (pathSegments[index] == 'video' &&
                pathSegments.length > index + 1) {
              String id = pathSegments[index + 1];
              if (idRegExp.hasMatch(id)) {
                return id;
              }
            }
            // For '/live/VIDEO_ID' or other patterns
            else if (pathSegments.length > index + 1) {
              String id = pathSegments[index + 1];
              if (idRegExp.hasMatch(id)) {
                return id;
              }
            }
          }
        }
      }

      // Handle youtu.be URLs
      if (uri.host == 'youtu.be' || uri.host == 'www.youtu.be') {
        List<String> pathSegments = uri.pathSegments;
        if (pathSegments.isNotEmpty) {
          String id = pathSegments[0];
          if (idRegExp.hasMatch(id)) {
            return id;
          }
        }
      }
    }

    return null;
  }
}
