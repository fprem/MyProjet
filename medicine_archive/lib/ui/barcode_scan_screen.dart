import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../scan/aic_code.dart';
import '../scan/barcode_scan.dart';
import '../scan/photo_barcode_reader.dart';
import '../l10n/l10n.dart';
import 'barcode_help.dart';

/// Opens [BarcodeScanScreen] and returns how it ended.
Future<BarcodeScan?> scanBarcodeLive(BuildContext context) => Navigator.push<BarcodeScan>(
  context,
  MaterialPageRoute(builder: (_) => const BarcodeScanScreen()),
);

/// The live camera, looking for the AIC barcode on the box. Pops with
/// [BarcodeRead] as soon as one is read, or [UsePhotoInstead].
class BarcodeScanScreen extends StatefulWidget {
  const BarcodeScanScreen({super.key});

  @override
  State<BarcodeScanScreen> createState() => _BarcodeScanScreenState();
}

class _BarcodeScanScreenState extends State<BarcodeScanScreen> {
  final _controller = MobileScannerController(formats: medicineBarcodeFormats);
  bool _done = false;

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final aic = AicCode.fromBarcode(barcode.rawValue ?? '');
      if (aic != null) {
        _done = true;
        Navigator.pop(context, BarcodeRead(aic));
        return;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(context.l10n.scanBarcode),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: const [BarcodeHelpButton()],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, _) => _CameraUnavailable(),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 300,
                height: 150,
                decoration: BoxDecoration(
                  border: Border.all(color: theme.colorScheme.primaryContainer, width: 3),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 32,
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 16,
                children: [
                  Text(
                    context.l10n.pointCamera,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(color: Colors.white),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.pop(context, const UsePhotoInstead()),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(context.l10n.noBarcodeTakePhoto),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// In place of the camera when it can't be used (most often: no permission).
/// The button to take a photo or go back stays below.
class _CameraUnavailable extends StatelessWidget {
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 32, 32, 160),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            const Icon(Icons.no_photography_outlined, color: Colors.white, size: 48),
            Semantics(
              liveRegion: true,
              child: Text(
                context.l10n.cameraUnavailable,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
