enum MessageSource {
  twitch('Twitch'),
  youtube('YouTube');

  const MessageSource(this.label);
  final String label;
}
