import 'package:live_caption/exports.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text("Settings"),
        backgroundColor: const Color(0xFF0F121D),
      ),
      body: ListView.builder(
        itemCount: 1,
        itemBuilder: (context, index) => ListTile(
          title: Text("Enable Floating Window"),
          trailing: Switch(value: false, onChanged: (change) {}),
        ),
      ),
    );
  }
}
