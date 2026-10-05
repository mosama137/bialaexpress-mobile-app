import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../theme/app_colors.dart';
import 'app_loading_indicator.dart';

/// Simple in-app WebView screen for showing a single URL (e.g. the privacy
/// policy) without leaving the app.
class WebViewScreen extends StatefulWidget {
  final String url;
  final String title;

  const WebViewScreen({super.key, required this.url, required this.title});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) => setState(() => _isLoading = true),
          onPageFinished: (_) => setState(() => _isLoading = false),
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    const titleStyle = TextStyle(
      fontFamily: 'Cairo',
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
    );
    final media = MediaQuery.of(context);
    final titlePainter =
        TextPainter(
          text: TextSpan(text: widget.title, style: titleStyle),
          textDirection: TextDirection.rtl,
          textScaler: media.textScaler,
          maxLines: 2,
          ellipsis: '…',
        )..layout(
          maxWidth: (media.size.width - media.padding.horizontal - 144).clamp(
            1.0,
            double.infinity,
          ),
        );
    final toolbarHeight = (titlePainter.height + 16).clamp(
      kToolbarHeight,
      double.infinity,
    );
    titlePainter.dispose();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.white,
        appBar: AppBar(
          toolbarHeight: toolbarHeight,
          backgroundColor: AppColors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_forward_ios_rounded,
              color: AppColors.textPrimary,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: MediaQuery(
            data: media,
            child: Text(
              widget.title,
              softWrap: true,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: titleStyle,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_isLoading) const Center(child: AppLoadingIndicator()),
            ],
          ),
        ),
      ),
    );
  }
}
