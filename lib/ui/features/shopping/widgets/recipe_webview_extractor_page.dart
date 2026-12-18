import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../generated/app_localizations.dart';
import '../../../../services/recipe_import_service.dart';

/// Opens a recipe URL in an in-app WebView (using the device's real browser
/// engine) so sites behind WAFs/bot-checks (e.g. HTTP 403) load normally, then
/// extracts the recipe's HTML/JSON-LD and returns an [ImportedRecipe].
class RecipeWebViewExtractorPage extends StatefulWidget {
  final String url;
  final RecipeImportService service;

  const RecipeWebViewExtractorPage({
    super.key,
    required this.url,
    required this.service,
  });

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  State<RecipeWebViewExtractorPage> createState() =>
      _RecipeWebViewExtractorPageState();
}

class _RecipeWebViewExtractorPageState
    extends State<RecipeWebViewExtractorPage> {
  WebViewController? _controller;
  late final bool _hasValidUrl;
  int _progress = 0;
  bool _isExtracting = false;
  bool _hasAutoExtracted = false;

  static bool _isAllowedNavigationUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;
    if (host == 'localhost' ||
        host == '::1' ||
        host.endsWith('.local') ||
        host.startsWith('127.') ||
        host.startsWith('10.') ||
        host.startsWith('192.168.') ||
        host.startsWith('169.254.')) {
      return false;
    }
    final parts = host.split('.');
    if (parts.length == 4 && parts[0] == '172') {
      final second = int.tryParse(parts[1]);
      if (second != null && second >= 16 && second <= 31) return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _hasValidUrl = RecipeImportService.isRecipeUrl(widget.url);
    if (!_hasValidUrl) return;

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri != null && _isAllowedNavigationUri(uri)) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onPageFinished: (_) {
            if (!_hasAutoExtracted) {
              _hasAutoExtracted = true;
              // Give client-side scripts a brief moment to hydrate JSON-LD/DOM
              Future.delayed(const Duration(milliseconds: 600), () {
                if (mounted) _tryExtract(manual: false);
              });
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  Future<void> _tryExtract({required bool manual}) async {
    final controller = _controller;
    if (!_hasValidUrl || controller == null || _isExtracting || !mounted) {
      return;
    }
    setState(() => _isExtracting = true);

    try {
      final rawResult = await controller.runJavaScriptReturningResult(
        'document.documentElement.outerHTML',
      );
      final html = _decodeJsString(rawResult);
      if (html == null || html.isEmpty) {
        if (manual && mounted) {
          _showSnack('Could not read page content yet.');
        }
        return;
      }

      final recipe = widget.service.parseHtml(html, url: widget.url);
      if (mounted) {
        Navigator.of(context).pop(recipe);
      }
    } catch (e) {
      if (manual && mounted) {
        _showSnack(e.toString());
      }
    } finally {
      if (mounted) setState(() => _isExtracting = false);
    }
  }

  String? _decodeJsString(Object? raw) {
    if (raw == null) return null;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.startsWith('"') && trimmed.endsWith('"')) {
        try {
          final decoded = json.decode(trimmed);
          if (decoded is String) return decoded;
        } catch (_) {}
      }
      return raw;
    }
    return raw.toString();
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sourceName = RecipeImportService.deriveSourceName(widget.url);

    return Scaffold(
      appBar: AppBar(
        title: Text(_hasValidUrl ? sourceName : l10n.importRecipe),
        actions: [
          if (_hasValidUrl)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                onPressed: _isExtracting
                    ? null
                    : () => _tryExtract(manual: true),
                icon: _isExtracting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_done, size: 18),
                label: Text(l10n.extractRecipe),
              ),
            ),
        ],
        bottom: _hasValidUrl && _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(value: _progress / 100),
              )
            : null,
      ),
      body: _hasValidUrl && _controller != null
          ? WebViewWidget(controller: _controller!)
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.link_off,
                      size: 48,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Please enter a valid http(s) recipe URL.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.cancel),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
