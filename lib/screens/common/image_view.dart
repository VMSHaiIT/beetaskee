import 'package:flutter/material.dart';

import '../../theme.dart';

/// Ảnh thu nhỏ giấy tờ, chạm để phóng to.
class DocThumb extends StatelessWidget {
  final String label;
  final String? url;
  const DocThumb({super.key, required this.label, required this.url});

  @override
  Widget build(BuildContext context) => Column(children: [
        GestureDetector(
          onTap: url == null
              ? null
              : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => Scaffold(
                              backgroundColor: Colors.black,
                              appBar: AppBar(
                                  backgroundColor: Colors.black,
                                  foregroundColor: Colors.white,
                                  title: Text(label)),
                              body: Center(
                                child: InteractiveViewer(
                                  child: Image.network(
                                    url!,
                                    webHtmlElementStrategy:
                                        WebHtmlElementStrategy.fallback,
                                  ),
                                ),
                              ),
                            )),
                  ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: 80,
              color: AppColors.bg,
              width: double.infinity,
              child: url == null
                  ? const Icon(Icons.image_not_supported_outlined, color: AppColors.grey)
                  : Image.network(
                      url!,
                      fit: BoxFit.cover,
                      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                    ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.grey)),
      ]);
}
