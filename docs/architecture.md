# Working on StreamKit Chat Reader

Chat Reader is a Windows desktop application in the StreamKit family. A small set of long-lived services runs the reader. Flutter renders their state and sends explicit commands. Start with the [offline demo](../tool/demo.dart) to see the real screens and queue without a network connection, live account or audio device.

## First ten minutes

Use Flutter 3.41.7 to match [the Windows build](../.github/workflows/build-release.yml). In PowerShell at the checkout root, run `flutter pub get` once. Use `flutter pub get --offline` if all locked packages are already cached.

| Task | Command |
| --- | --- |
| Regenerate UI translations | `flutter gen-l10n` |
| Check formatting, analyze and run Flutter and Node tests | `./tool/check.ps1` |
| Format before running the checks | `./tool/check.ps1 -Format` |
| Work on real screens with sample data | `flutter run -d windows -t tool/demo.dart` |
| Exercise navigation and shutdown with an isolated Windows profile | `./tool/test-windows.ps1` |
| Include playback through the Windows audio device | `./tool/test-windows.ps1 -Audio` |
| Exercise a particular feature | `flutter test test/speech_queue_test.dart` |
| Render the dashboard, editors, dialogs and update states | `flutter test tool/preview.dart` |
| Also render the Settings transition frame by frame at 60 fps | `flutter test --dart-define=SETTINGS_MOTION=true tool/preview.dart` |
| Render the speaker expanding and collapsing at 60 fps | `flutter test --dart-define=VOLUME_MOTION=true tool/preview.dart` |
| Export the Chat Reader mascot for Windows | `flutter test tool/export_icon.dart` |
| Start the production entry point | `flutter run -d windows` |

The demo seeds a profile in `build/demo-profile` the first time it runs. Both sources connect after a short delay, submit sample messages every seven seconds and simulate two seconds of playback per message. Try muting, clearing the queue, blocking the Twitch username `listener`, changing a channel or turning on the light theme. Settings persist across demo launches. The demo honors explicit file imports and exports. The production entry point uses the Windows application support directory and can resume real chats.

The preview command renders the actual Flutter widgets with local fonts at 960 × 592 logical pixels. It opens Settings from the reader and returns using the back arrow. It also checks the minimum window, a wide window and double text size. It writes PNGs to `build/previews`. Review the frames before copying the relevant files into [screenshots](../screenshots). The eight update images go under [screenshots/updates](../screenshots/updates). All these tools work with local fixtures.

The title bar uses [the mascot SVG](../assets/images/chat_reader.svg) directly. The [icon exporter](../tool/export_icon.dart) adds the rounded background for Windows and gives the face more room at 16–24 px. It writes `app_icon.png` (1024 px) and `app_icon.ico` (nine sizes from 16 to 256 px) to `build/previews`, alongside the unframed `mark.png` (256 px) and `chat-reader.png` (1024 px). Review the small sizes before copying the ICO to [the Windows runner](../windows/runner/resources/app_icon.ico). The installer uses the same ICO.

## What changed and why

| Earlier source of friction | Where the decision now lives |
| --- | --- |
| Startup, callbacks and service lifetime were spread between widgets and a composer. | [ReaderRuntime](../lib/app/reader_runtime.dart) constructs and owns one set of services. [StreamKitApp](../lib/app/streamkit_app.dart) bridges that lifetime to Flutter and the native window. |
| Large source controls duplicated platform-specific UI and state transitions. | [SourceRow](../lib/screens/home/widgets/source_row.dart) renders one connection snapshot. [SourceManager](../lib/services/sources/source_manager.dart) records user intent. [SourceSession](../lib/services/sources/source_session.dart) owns retries and timeouts. |
| Each middleware checked the message type and many copied the whole message to change one field. | [The ordered list](../lib/services/middlewares/reader_middleware.dart) defines the rules. [SpeechPipeline](../lib/services/speech/speech_pipeline.dart) runs them against one [SpeechContext](../lib/services/middlewares/middleware.dart) per message. |
| Repeated settings groups, dialogs and editors drifted in layout and behavior. | [Design components](../lib/design) handle visuals and interactions. [Settings widgets](../lib/screens/shared) bind those controls to preferences. The three list editors use [EditorPane](../lib/screens/settings/editor_pane.dart). |
| Exercising the interface depended on real services and a large widget test. | The [fixture](../test/support/reader_fixture.dart), offline demo and production app share the same runtime and provider wiring. Tests are grouped by behavior. |

Flutter, Provider and the version 2 settings schema remain in place. A single process and two chat transports make constructor injection and a handful of `ChangeNotifier` objects sufficient. Local UI state such as an unsaved draft, selected tab or animation belongs to the widget. Create a shared service when more than one screen needs to observe the same state, or when a resource must outlive a route.

## One window, one runtime

[StreamKitApp](../lib/app/streamkit_app.dart) owns a [ReaderRuntime](../lib/app/reader_runtime.dart). `ReaderScope` supplies the settings, chat sessions, speech queue and updater above the navigator. Changing screens keeps all four alive.

```text
runApp → StreamKitApp → ReaderScope → ReaderApp
  MaterialApp → DesktopFrame → Navigator
    LanguagePickerScreen or HomeScreen
    SettingsScreen
    Dialogs
```

- The [language picker](../lib/screens/setup/language_picker.dart) is the home screen until a writable profile has a language choice. Only then does `ReaderRuntime.start()` resume saved chats and start the update and dictionary services. Read-only profiles go directly to the reader so the recovery notice is visible.
- [DesktopFrame](../lib/app/desktop_frame.dart) owns the caption, theme background and save-failure notice. Its navigator has a separate semantics container so a page transition keeps the window controls accessible. The [wordmark](../lib/design/streamkit_mark.dart) and window title use the same [brand names](../lib/app_brand.dart) in every locale.
- The Settings button and `Ctrl+,` share one command. `ReaderApp` pushes one [SettingsScreen](../lib/screens/settings/settings.dart) route above the reader. The reader retains channel drafts and mute memory. The volume menu closes when another route covers it. Settings switches between a sidebar and a dropdown while retaining the selected section.
- [SettingsRoute](../lib/design/settings_transition.dart) coordinates the reader, the Settings button and the incoming page. On wide windows a Flutter Hero expands the button into the sidebar. Compact windows animate the menu and controls separately. Reduced motion skips the transition. Section changes remain instant.
- Back returns to the reader. Esc dismisses a dialog first. Closing the window exits the app from either page. Flutter's [exit callback](https://api.flutter.dev/flutter/widgets/AppLifecycleListener/onExitRequested.html) handles cancelable exits. A native close during audio playback can bypass it, so the [Windows runner](../windows/runner/flutter_window.cpp) also waits for the `streamkit/reader/close` reply before destroying the engine. Both paths use the same shutdown future.

### Verify the desktop build

Keep the Windows [resource](../windows/runner/Runner.rc) `ProductName` stable because `path_provider_windows` uses it to find existing preferences. The visible file description and [installer](../installer/installer.iss) use the full product name. When creating a shortcut, Setup can rename an old `StreamKit.lnk` if it opens this installation without arguments and the new name is available.

[The Windows smoke test](../tool/test-windows.ps1) uses a [dedicated entry point](../tool/windows_smoke.dart) and an isolated profile. It checks first launch, the original window handle and navigator, navigation during playback, changes to language and theme, and resizing across the sidebar breakpoint. It closes the window directly from Settings before the save timer fires and verifies the final preferences on disk.

The test also requests the native accessibility tree, exercises the volume tooltip and popup and checks the engine log for failed AXTree updates. When combining tooltips and menus, keep their overlay parents in separate semantics nodes. See [the Flutter issue](https://github.com/flutter/flutter/issues/182444). Logs and the test profile stay in an isolated directory under `build`. The default build replaces the debug executable. The optional `-Release` switch writes a test executable to the release directory. Always rebuild the production target before packaging.

Use `-Audio` on a desktop with an audio device. The test times the real decoder warm-up, then supplies a two-second [silent MP3](../tool/fixtures/silence.mp3) in place of a speech provider response. It checks that the first clip plays through, a second starts and closing the reader leaves no speech files. The fixture is outside the app assets. Recreate it with `ffmpeg -f lavfi -i "anullsrc=r=24000:cl=mono" -t 2 -map_metadata -1 -b:a 32k tool/fixtures/silence.mp3`.

## Follow one message

**Input → Middleware → Output** is the extension model for the reader. A source produces chat, ordered Dart functions decide what to say, and an output prepares speech. The queue handles scheduling across sources. The reader and demo use the same middleware list.

```text
TwitchChatSource / YouTubeChatSource
            │ SourceEvents
       SourceSession ──► SourceManager ──► connection snapshot for one row
            │ ChatMessage
            ▼
       SpeechQueue ──► SpeechPipeline.process
            │              │ one SpeechContext per message
            │              ▼
            │          readerMiddleware, in registration order
            ◄──────────────┘ SpeechRequest (text, language) or skip
            │ prepare in parallel, play one at a time
            ▼
       SpeechOutput.prepare ──► deferred playback ──► Mp3Player
```

1. [ChatTarget](../lib/models/chat_target.dart) validates the channel or temporary video. [TwitchMessageMapper](../lib/services/sources/twitch_message_mapper.dart) converts the package’s messages into `ChatMessage` objects, including UTF-16 offsets for emotes. Starting a chat replaces one session. Each attempt gets a fresh transport and callbacks. A callback from an older attempt cannot update the new one. Report a `SourceProblem` for the user-facing reason and a `SourceFailure` for the retry policy. The session supplies the delay. The row translates the reason and delay in the current locale.
2. YouTube can search for a broadcast for up to 15 minutes. After resolution, reconnects target that video. The first poll is history and is skipped on every connection. [YouTubePage and YouTubeBatch](../lib/services/sources/youtube_parser.dart) isolate the upstream HTML and JSON shapes.
3. The queue calls the pipeline at arrival. [readerMiddleware](../lib/services/middlewares/reader_middleware.dart) specifies the order. The existing Twitch owner commands are considered first. Ordinary user and word filters see original chat text. Enabled `!bsr` requests run before the general command filter. Emote and URL removal precede ordered replacements, language overrides, reactions, detection, optional sender names, pronunciation dictionaries and final cleanup.
4. [SpeechQueue](../lib/services/speech/speech_queue.dart) retains the newest ten waiting messages across both sources, with arrival order breaking timestamp ties. A synchronous skip takes no slot. An asynchronous lookup reserves its place. A busy queue defers new audio preparation until a slot in the download pool is free. Out-of-order completions cannot overtake the head of the queue.
5. [SpeechOutput](../lib/services/outputs/speech_output.dart) prepares a playback command. [GoogleTtsOutput](../lib/services/outputs/google_tts_output.dart) keeps the MP3 bytes in memory. Only [Mp3Player](../lib/services/outputs/mp3_player.dart) creates a file when playback starts, and it removes that file after success, failure or interruption. Late and cancelled commands never touch disk. Clear and Stop leave active speech alone. Muting sets the output volume to zero while processing continues.

On Windows, `Mp3Player` disables automatic audio session activation and plays [a short silent asset](../assets/silence.mp3) at startup. Pausing at the end keeps the decoder available for the first message. Speech waits for this attempt, even if it arrives during startup. A failed warm-up releases the device so the next request can retry. Each clip must reach `ready` before playback and `completed` after the play request. Windows can report `idle` during startup. [Playback tests](../test/mp3_player_test.dart) cover those transitions, timeouts and shutdown.

The source rows show their own connection state. [OutputControls](../lib/screens/home/widgets/output_controls.dart) centers the speaker and Settings between equal spaces. The queue action uses the space on the left only while messages are waiting. It shows a compact count when text is enlarged or space is limited. Keep chat text and generated speech URLs out of logs and status widgets.

## Build a screen from the design system

Use the smallest layer that owns the behavior.

| Layer | Use it for |
| --- | --- |
| [StreamKitTheme](../lib/design/streamkit_theme.dart) | Dark and light surfaces, text styles, radii, control states, platform accents and the butter-yellow controls. Read them through `context.colors`, `context.type`, `context.caption`, `context.mono` and `context.accents`. |
| [AssetIcon](../lib/design/asset_icon.dart) | Single-color SVG icons that inherit size and color from the surrounding control. The control supplies the accessible label. |
| [Panels](../lib/design/panels.dart) | `SectionHeader` with an optional action, `Panel` surfaces, `EmptyState` and `Tag`. Use `Panel.list` for rows with inset dividers. A lazy list uses `Panel.decoration(context)` for the same border. |
| [SetupChoices](../lib/design/setup_choices.dart) | A centered heading and full-row buttons shared by the language and chat pickers. Pass the language's own locale for its label. [LanguageFlag](../lib/design/language_flag.dart) supplies the same decorative flag in setup and Settings. |
| [Controls](../lib/design/controls.dart) | `ControlGroup` uses `ControlRows` to divide visible controls. `ControlRows` can animate height changes and respects reduced motion. `ControlRow` handles a command and `ToggleRow` a boolean. `ChoiceBar<T>` and the settings sidebar share `SelectionButton` so the old selection clears in one frame. `ControlLayout` aligns custom bodies with these rows. |
| [Dialogs](../lib/design/dialogs.dart) | `EditDialog<T>` validates on Enter and primary action, saves a local draft and returns one typed result. `confirmAction` asks before changes such as a reset. |
| [ExpandingIconButton](../lib/design/expanding_icon_button.dart) | An icon that opens a panel above the command bar. The button stays in place and handles focus, dismissal, reversible motion and reduced motion. The panel sizes to its contents at the requested width. |
| [VolumeFader](../lib/design/volume_fader.dart) | A linear 0–100 control with keyboard, wheel, track clicks and fine drag support. Switches and the fader share the ridged [SliderCap](../lib/design/slider_cap.dart). [OutputControls](../lib/screens/home/widgets/output_controls.dart) supplies the speaker, panel contents and mute memory. |
| [Shared screen bindings](../lib/screens/shared) | `SettingToggle` connects a preference to a switch. `SourceLogo` and `SourceGlyph` supply the platform identity in dialogs and on the reader. These widgets can use Chat Reader models. |
| [EditorPane](../lib/screens/settings/editor_pane.dart) | The empty state, add button, scrolling and lazy list for user, word and replacement rules. Pass `onReorder` for ordered lists. Keep the individual fields and validation in each feature. |

Keep `lib/design` independent of Provider, app settings and chat services. [SourceList](../lib/screens/home/widgets/source_list.dart) keeps one vertical list at all widths and keys its rows by source to retain drafts. [CenteredContent](../lib/design/centered_content.dart) measures the list and any update notice together. The list stays centered until the notice needs more space. A short window scrolls the group. On a screen without a bottom bar, pass the title bar height as `topInset`.

Each `ToggleRow` exposes one focus and accessibility target. The handle stays white as it moves. Theme colors `inactiveTrack` and `activeTrack` indicate state, with red and green accents for filter modes. Dragging previews the position and commits at most one change on release.

Selection changes should only affect paint. `SelectionButton` draws its border without adding padding or shifting the label on press. [SourceRow](../lib/screens/home/widgets/source_row.dart) reserves space for the widest translated action and both speech states. The [preview test](../tool/preview.dart) checks the sidebar, stream title and button positions with desktop fonts.

### Translate a screen

Use [Flutter’s generated localizations](https://docs.flutter.dev/ui/internationalization) through `context.l10n`. `ReaderApp` watches `Settings.appLanguage` and installs the generated delegates for every route. The system option passes a null locale, so Flutter handles regional preferences and falls back to English. Chat detection and the speech queue use `Settings.languages` independently.

An absent `appearance.language` means setup is pending. Migration and shutdown preserve that distinction. Use `SettingsController.chooseAppLanguage` to save even an explicit `system` choice immediately. Importing an older export keeps the current language. Resetting preferences selects the system language.

1. Add a complete message to [app_en.arb](../lib/l10n/app_en.arb). Use a meaningful key, typed placeholders and translator notes where context matters. Give translators control over word order. Keep service results typed until the widget can translate them.
2. Add the same key and placeholders to [app_id.arb](../lib/l10n/app_id.arb) and [app_ja.arb](../lib/l10n/app_ja.arb). Keep channel names, chat messages, server announcements and user-entered rules intact.
3. Run `flutter gen-l10n` and use the generated getter or method. [l10n.yaml](../l10n.yaml) writes generated Dart under `lib/l10n/generated`. The check script regenerates those ignored files and runs [catalog and widget tests](../test/localization_test.dart).
4. To add another UI language, add its catalog and language code to [AppLanguage](../lib/models/enums/app_language.dart). Set `languageName` to the language’s own name and supply its [icon](../lib/screens/shared/app_language_icon.dart). Review the offline previews and check the reader and Settings at minimum size with large text.

### Add a preference

1. In [app_settings.dart](../lib/models/app_settings.dart), define a `SettingKey<T>` with a stable JSON path and a fallback. Use `normalize` for bounds or immutable collection copies on both edits and imports. Reserve `encode` and `decode` for the JSON representation. Add the key to `Settings._all` so it survives a round trip. For fields common to all platforms, use `SourceKeys` and its `_keys` list.
2. Connect the key to a screen. Here is the entire binding for skipping links.

```dart
SettingToggle(
  title: context.l10n.skipLinks,
  icon: const Icon(Icons.link_rounded),
  setting: Settings.ignoreUrls,
)
```

3. Read the key from the message snapshot at the relevant point in the pipeline. Add a round-trip test, a behavior test and a widget test if the setting affects another control.

For other input types, use `context.watchSetting(key)` for rendering and `context.setSetting(key, value)` in handlers. Use `context.select` for small immutable views of chat or queue state. Keep editor changes local until the dialog succeeds. [RuleEditor](../lib/services/rule_editor.dart) resolves a saved rule against the newest list by ID so editing a replacement preserves its position.

### Add a chat source

Extend [MessageSource](../lib/models/enums/message_source.dart), add its keys in `Settings.forSource`, and define the validation and identity rules for its targets and users. Supply the platform icon, accent, localized connection hint and initial filter selection. Review the first-launch layout if the number of sources changes.

Implement [SourceService](../lib/services/sources/source_service.dart) and register it in `ReaderRuntime.load`. A transport owns one attempt. Report connected only when chat is ready, skip history, use a stable ID and UTC send time, and cancel the timer, subscription and client in `close`. Let `SourceSession` handle reconnects. Test a delayed callback after Stop, a failed attempt, retry, and an overlap with the other source.

### Add a middleware rule

Write a function with the [Middleware](../lib/services/middlewares/middleware.dart) signature. For example, a chat reader could skip messages from its own bot.

```dart
MiddlewareResult skipOwnBot(SpeechContext context) {
  if (context.chat.username.toLowerCase() == 'streamkit_bot') {
    return MiddlewareResult.skip;
  }
  return MiddlewareResult.next;
}
```

Add `skipOwnBot,` after `filterUsers,` in [readerMiddleware](../lib/services/middlewares/reader_middleware.dart). That single list controls the order in both production and the offline demo. A rule that needs a service can capture it in a closure, as [beatSaberRequests](../lib/services/middlewares/commands.dart) does with the song lookup.

- Read `context.chat` for the original input and `context.settings` for the preferences at arrival. Update `context.text` and `context.language` in place. The pipeline creates a fresh draft for each message and passes the same draft through every step. Do not retain it after returning.
- Return `next` to continue, `skip` to drop the message or `finish` to send the draft to the output in queue order without further rules. The final request only contains text and language. If detection is omitted and no rule sets a language, it uses English.
- Keep ordinary filters synchronous so they reject messages before those messages take queue slots. An asynchronous step returns `Future<MiddlewareResult>`. Await all edits before returning. Steps within a message run in order while separate messages can overlap.
- Insert text transformations after `removeEmotes` because the offsets refer to the original text. Place command handlers after the user and word filters and before `skipCommands`.
- The queue allows ten seconds for the chain to resolve. A failure skips just that message. Stop, Clear, eviction, timeout and shutdown prevent later rules from resuming. I/O already in flight may still complete.

Test a rule directly with a `SpeechContext` or supply a small list to `SpeechPipeline`. See the [middleware tests](../test/middleware_test.dart) for examples with synchronous and asynchronous steps.

### Add a speech provider

Implement `SpeechOutput.prepare(SpeechRequest)` and `close()`. Return a `PreparedSpeech` callback that can be discarded without cleanup. For MP3 responses reuse `Mp3Player` and delegate shutdown to `player.close()`. For other formats acquire resources inside the callback and release them in `finally`. Ensure closing the provider interrupts playback and cancels subscriptions. Wire it in `ReaderRuntime.load`. The legacy `speech.ttsSource` key remains readable for compatibility. The production app currently uses Google TTS.

## Persistence and shutdown

[SettingsRepository](../lib/services/settings_repository.dart) owns serialized writes, a 500 ms debounce, validation, a backup and legacy migration. A newer schema opens in session-only mode. Damaged files are preserved for recovery. File selection and export live in [SettingsFiles](../lib/services/settings_files.dart). Imports parse a candidate first. Confirmation replaces settings and clears both resume flags in one update.

`ReaderRuntime.shutdown` is shared by the window close button, OS exit and update restart. It disconnects sources without clearing resume preferences, flushes settings, closes speech and hands verified updates to the helper. A direct YouTube video is never a saved target. The [Windows release guide](windows-updates.md) covers the signing key, installer and helper fixture.

## Choose a test

| Change | Start with |
| --- | --- |
| Profile, migration, restart or file operations | [First launch](../test/first_launch_test.dart), [settings repository](../test/settings_repository_test.dart), [runtime](../test/runtime_test.dart) |
| Connect, cancel, retry, metadata or polling | [Source manager](../test/source_manager_test.dart), [source controls](../test/source_controls_test.dart), [Twitch messages](../test/twitch_message_mapper_test.dart), [Twitch metadata](../test/twitch_metadata_repository_test.dart), [YouTube](../test/youtube_test.dart), [page parsing](../test/youtube_parser_test.dart) |
| Chat processing, language or audio | [Middleware](../test/middleware_test.dart), [pipeline](../test/speech_pipeline_test.dart), [detection](../test/language_detection_service_test.dart), [queue](../test/speech_queue_test.dart), [Google adapter](../test/google_tts_output_test.dart) |
| Navigation, layout, keyboard or editors | [Settings navigation](../test/settings_navigation_test.dart), [reader app](../test/reader_app_test.dart), [design controls](../test/design_controls_test.dart), [settings](../test/settings_widgets_test.dart), [editors](../test/editor_test.dart), [demo](../test/demo_test.dart) |
| Update behavior | [App and metadata](../test/update_test.dart), [release tooling](../tool/release.test.mjs) |

For a production build, run `flutter build windows --release --no-pub` from the repository root.

The executable needs its adjacent DLLs and `data` directory. Local builds without an update key hide update actions. Before shipping, check live Twitch and YouTube, actual sound output, a restart with running channels and a packaged update on Windows. Offline tests use simulated external services.
