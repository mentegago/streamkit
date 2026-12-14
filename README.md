# 🧈 StreamKit Chat Reader 🧈

**This app is still in early stage.**

StreamKit reads Twitch and YouTube live chat aloud, individually or together. Both sources share a speech queue with automatic language detection.

![StreamKit Chat Reader connected to both Twitch and YouTube chats](screenshots/twitch-and-youtube.png)

StreamKit is designed for my streaming use cases ([https://twitch.tv/mentegagoreng](https://twitch.tv/mentegagoreng)), therefore some of the features will be tailored towards my needs, such as Beat Saber specific reading.

Feel free to suggest feature or report bug at the [Issues](https://github.com/mentegago/streamkit/issues) page or if you're a developer too and want to improve StreamKit, [submit a pull request](https://github.com/mentegago/streamkit/pulls).

If you're a streamer and need support for another language, please also submit in [Issues](https://github.com/mentegago/streamkit/issues). The currently supported languages (Indonesian, English, and Japanese) are based on my audiences.

## Usage
Install the Windows installer from [Releases](https://github.com/mentegago/streamkit/releases/latest). Choose Twitch or YouTube, then add the other source whenever you need it.

- Enter a Twitch channel name. Twitch resumes on launch if it was running at exit.
- Open Chat View with the bottom-left chat icon to read the latest 10,000 messages across both platforms. Scroll up to pause live scrolling. Click the new-message count or scroll to the bottom to catch up.
- Enter a YouTube @handle or channel URL. StreamKit looks for a live stream for up to 15 minutes and resumes the channel on launch if it was active at exit. When a stream ends, press Start to look again.
- To connect to a specific stream, open the YouTube three-dot menu and choose **Use video ID**. Paste a video URL or ID. The video ID is used only for that connection.
- Stop clears that source’s waiting messages. Remove source also hides its card and keeps its filters. A message already playing finishes normally.
- In Settings, set separate user lists for Twitch usernames and case-sensitive YouTube channel IDs. Re-enter legacy lowercased IDs for exact matching.
- On first launch, StreamKit imports settings from Documents/Mentega StreamKit/Chat Reader. If both files exist, it uses config.json and shows the YouTube card. If only config_youtube.json exists, it imports YouTube settings. Both original files stay intact.
- Settings → Configuration opens the application support directory containing settings.json and its backup. Exports exclude the session. Import and reset stop both chats.
- Settings → Updates controls automatic downloads and installation. By default, StreamKit installs a ready update when you close the app. Use **Restart now** to install it sooner.

## Building
This app is written with [Flutter on Desktop](https://flutter.dev/multi-platform/desktop). You'll need **Flutter** SDK to be installed as well as everything [required to build a Flutter Windows app](https://docs.flutter.dev/desktop#additional-windows-requirements). 

Use Flutter **3.50.3** to match CI. Chat View uses Flutter's experimental desktop windowing API, which can change between SDK releases. StreamKit enables it at startup.

Run `flutter pub get`, `flutter test` and `flutter build windows --release`. Twitch and YouTube share one Windows installer and one signed update feed at `streamkit-config/public/app.json`.

See [Windows updates](docs/windows-updates.md) for signing, deployment and testing.

## Credits
App icon is butter emoji from Twemoji.
Copyright 2020 Twitter, Inc and other contributors
Graphics licensed under CC-BY 4.0: https://creativecommons.org/licenses/by/4.0/
