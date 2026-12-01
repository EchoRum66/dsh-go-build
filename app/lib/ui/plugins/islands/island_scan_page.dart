// 网页岛的 `scan()`：一页全屏扫码，扫到就把内容交回去，返回 / 取消回 null。
//
// 只做一件事：把相机里的码读成字符串。用什么码（二维码、条形码）由
// mobile_scanner 决定，读出来的字原样交给页面，页面自己判断是不是它要的。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class IslandScanPage extends StatefulWidget {
  const IslandScanPage({super.key});

  /// 打开扫码页，等它扫到（或取消）。
  static Future<String?> open(BuildContext context) =>
      Navigator.of(context).push<String>(MaterialPageRoute<String>(builder: (_) => const IslandScanPage()));

  @override
  State<IslandScanPage> createState() => _IslandScanPageState();
}

class _IslandScanPageState extends State<IslandScanPage> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode, BarcodeFormat.ean13, BarcodeFormat.code128],
  );
  StreamSubscription<BarcodeCapture>? _barcodes;
  bool _done = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _barcodes = _controller.barcodes.listen(_onCapture, onError: _onError);
  }

  void _onCapture(BarcodeCapture capture) {
    if (_done || !mounted) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.isNotEmpty) {
        _done = true;
        Navigator.of(context).pop(value);
        return;
      }
    }
  }

  void _onError(Object error) {
    if (!mounted) return;
    setState(() => _problem = error is MobileScannerException ? error.errorCode.name : 'failed');
  }

  @override
  void dispose() {
    unawaited(_barcodes?.cancel());
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: problem == null
          ? MobileScanner(controller: _controller)
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  problem,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ),
    );
  }
}
