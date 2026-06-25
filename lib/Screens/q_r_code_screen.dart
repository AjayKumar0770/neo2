import 'package:live_caption/exports.dart';

class QRCodeScreen extends StatelessWidget {
  const QRCodeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text("QRCode"),
        backgroundColor: const Color(0xFF0F121D),
      ),
    );
  }
}
