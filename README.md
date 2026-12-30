# StreamKit Chat Reader

Chat Reader is the StreamKit app for reading Twitch and YouTube live chat aloud on Windows. Connect either platform or both. One queue keeps the voices from talking over each other.

[Download the Windows installer](https://github.com/mentegago/streamkit/releases/latest) · [Report a bug or request a language](https://github.com/mentegago/streamkit/issues) · [Developer guide](docs/architecture.md)

![StreamKit Chat Reader connected to Twitch and YouTube](screenshots/twitch-and-youtube.png)

## Connect your chat

On first launch, [choose the app language](screenshots/language.png). Pick English, Bahasa Indonesia, 日本語 or **System default**. Chat Reader also asks once after an upgrade if no app language is saved. Choosing **System default** counts as a saved choice. Saved chats resume after you choose.

- **Twitch** accepts a channel name. The chat can stay connected when the stream is offline.
- **YouTube** accepts an @handle, channel ID or channel URL. Chat Reader checks for a broadcast for up to 15 minutes. Press **Start** to look again after a stream ends.
- **One YouTube video** can be opened from the three-dot menu with **Use video ID**. Paste a video URL or ID. Chat Reader leaves your saved channel untouched and forgets the video on exit.

After you connect a channel, the other platform collapses to a single **Connect** action. Channels running at exit resume on launch. **Stop** clears that chat’s waiting messages. **Remove source** also removes the saved channel and keeps its user filter.

## Control speech

Click the speaker at the bottom center to expand the volume slider. Click the track, drag the handle, scroll or use the arrow keys. Hold **Shift** while dragging for finer changes. **Mute** remembers the last audible volume. Click the down arrow, press **Esc** or click outside to close the slider.

When messages are waiting, click the count to the left of the speaker to clear the queue for both chats. Speech already playing finishes normally.

Click **Settings** or press **Ctrl+,** to open [Settings](screenshots/settings.png) in the reader. In [narrow windows](screenshots/settings-compact.png), use the menu at the top to switch sections. Chat and speech continue while you edit. Use the back arrow, **Esc**, **Alt+Left** or your mouse’s back button to return. Closing the window exits Chat Reader.

Use **Settings → General → App language** to switch the interface to **English**, [**Bahasa Indonesia**](screenshots/user-filter-id.png) or [**日本語**](screenshots/settings-ja.png). **System default** follows Windows and falls back to English. The languages used to read chat are set separately under **Speech**.

| Section | What you can change |
| --- | --- |
| Speech | Choose automatic detection languages and when to read the sender’s name. |
| Message clean-up | Skip emotes, BetterTTV emotes, links and commands starting with `!`. |
| User filter | Block or allow Twitch usernames and YouTube channel IDs separately. YouTube IDs are case-sensitive. Re-enter older lowercased IDs for exact matching. |
| Word filter | Block or allow messages matching literal words or phrases in the original chat. |
| Find & replace | Drag rules into order. An empty replacement removes matching text. |
| Beat Saber | Announce `!bsr` requests. Turn off song names to hear “a song” instead of the title. |
| General | Choose the app language and theme, manage settings files and check for updates in builds with updates enabled. |

Click a switch or its row, or drag the white handle to change a setting. Chat detection starts with English, Indonesian and Japanese. **Show more languages** adds French, Thai, Arabic, Hindi and Russian. Enabled languages stay visible when you collapse the list.

The switch in each filter changes how the same list works. [**Block**](screenshots/user-filter.png) skips matches. [**Allow only**](screenshots/user-allow.png) reads matches. An empty allow list for users silences that chat. The word filter starts when you add the first word.

Speech uses Google TTS. The text prepared for speech goes to the provider, including sender names when enabled. Muting changes the playback volume. Stop the chat to stop processing its messages.

[Choose a chat](screenshots/first-launch.png) · [One channel](screenshots/one-source.png) · [Volume](screenshots/volume.png) · [Queue controls](screenshots/speaking.png) · [Light theme](screenshots/light.png) · [Speech settings](screenshots/settings.png) · [Light settings](screenshots/light-speech.png) · [User filter](screenshots/user-filter.png) · [Replacement editor](screenshots/replacements.png)

## Settings and updates

**Settings → General → Open settings folder** opens the folder containing `settings.json` and its backup. Exports omit session state. Import and reset ask for confirmation before replacing preferences and stopping both chats.

On the first launch after upgrading, Chat Reader looks in `Documents/Mentega StreamKit/Chat Reader`. If both legacy files exist, it imports `config.json` and shows the YouTube source. If only `config_youtube.json` exists, it imports those settings. Both original files stay intact.

Installed builds with an update key check for new releases on launch. Choose **Download** on the dashboard to start a download. A verified update installs at exit. Choose **Restart now** to install it sooner. See [Windows updates](docs/windows-updates.md) for packaging and release details.

## Develop on Windows

Use Flutter **3.41.7**, the Visual Studio C++ desktop toolchain and Node.js. This Flutter version matches the Windows build workflow. Run these commands from the repository root in PowerShell.

```powershell
flutter pub get
./tool/check.ps1
flutter run -d windows -t tool/demo.dart
```

The **StreamKit Chat Reader (offline demo)** launch target in VS Code uses simulated chats, silent playback and a separate `build/demo-profile` folder. It exercises the real UI, filters, queue and settings. For real services, use `flutter run -d windows`.

Run `./tool/test-windows.ps1` on a Windows desktop to test navigation, resizing and shutdown in an isolated profile. Add `-Audio` to exercise the Windows player with a silent local MP3. The [development guide](docs/architecture.md) covers the design system, window lifecycle, offline previews and how to add [inputs](docs/architecture.md#add-a-chat-source), [middleware](docs/architecture.md#add-a-middleware-rule) and [outputs](docs/architecture.md#add-a-speech-provider).

## Credits

Chat Reader began as a tool for [mentegagoreng’s streams](https://twitch.tv/mentegagoreng). The original platform-specific icons use the Twemoji butter graphic, copyright 2020 Twitter, Inc and other contributors, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The title bar, Windows icon and installer share the [Chat Reader mascot](assets/images/chat_reader.svg), a yellow chick shaped like a speech bubble. The language flags come from [flag](https://pub.dev/packages/flag). [Space Grotesk](https://github.com/google/fonts/tree/main/ofl/spacegrotesk) is bundled under the [SIL Open Font License](assets/fonts/OFL.txt).
