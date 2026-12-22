import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the camera and returns the first barcode / QR code it reads
/// (null if closed). The camera runs only while this screen is open.
Future<String?> scanBarcode(
  BuildContext context, {
  required String title,
  String? hint,
}) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _ScanScreen(title: title, hint: hint),
  ),
);

class _ScanScreen extends StatefulWidget {
  const _ScanScreen({required this.title, this.hint});
  final String title;
  final String? hint;

  @override
  State<_ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<_ScanScreen> {
  final _c = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _done = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: Text(widget.title),
      actions: [
        IconButton(
          tooltip: 'Light',
          onPressed: _c.toggleTorch,
          icon: const Icon(Icons.flashlight_on_outlined),
        ),
      ],
    ),
    body: Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: _c,
          onDetect: (capture) {
            final v = capture.barcodes
                .map((b) => b.rawValue)
                .whereType<String>()
                .where((s) => s.trim().isNotEmpty)
                .firstOrNull;
            if (v == null || _done) return;
            _done = true;
            Navigator.pop(context, v.trim());
          },
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                error.errorCode == MobileScannerErrorCode.permissionDenied
                    ? 'Calm Tasks needs the camera to scan. Allow it in '
                          'the phone’s Settings › Apps › Calm Tasks.'
                    : 'The camera didn’t start.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
        Center(
          child: Container(
            width: 260,
            height: 170,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 3),
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        if (widget.hint != null)
          Positioned(
            left: 24,
            right: 24,
            bottom: 48,
            child: Text(
              widget.hint!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
          ),
      ],
    ),
  );
}
