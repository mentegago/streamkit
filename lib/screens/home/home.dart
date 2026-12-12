import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/config_model.dart';
import '../../services/sources/source_manager.dart';
import 'package:streamkit_tts/screens/home/widgets/announcement_information.dart';
import 'package:streamkit_tts/screens/home/widgets/footer.dart';
import 'package:streamkit_tts/screens/home/widgets/main_control.dart';
import 'package:streamkit_tts/widgets/window_container.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final repo = context.read<Config>().repository;
      if (repo.alternate != null) {
        final youtube = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
                    title: const Text('Choose shared settings'),
                    content: const Text(
                        'Your Twitch and YouTube preferences differ. Choose which speech and cleanup settings to use. Both user filters and the original files will be kept.'),
                    actions: [
                      for (final yt in [false, true])
                        TextButton(
                            onPressed: () => Navigator.pop(ctx, yt),
                            child: Text(yt ? 'Use YouTube' : 'Use Twitch'))
                    ]));
        final selected = youtube == true ? repo.alternate! : repo.current;
        repo.alternate = null;
        repo.update(selected, immediate: true);
      }
      if (!mounted) return;
      context.read<SourceManager>().resume();
      if (repo.notice != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(repo.notice!)));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: WindowContainer(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: Stack(
            children: [
              Column(children: [
                AnnouncementInformation(),
                Expanded(child: Center(child: MainControl())),
                SizedBox(height: 64)
              ]),
              Align(
                alignment: Alignment.bottomCenter,
                child: Footer(),
              )
            ],
          ),
        ),
      ),
      // backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
    );
  }
}
