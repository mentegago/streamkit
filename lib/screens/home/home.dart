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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final repo = context.read<Config>().repository;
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
