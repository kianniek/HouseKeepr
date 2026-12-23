import 'dart:async';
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
  bool _canGoBack = false;
  bool _canGoForward = false;
  String? _lastError;

  static final RegExp _challengePagePattern = RegExp(
    r'(just a moment|checking your browser|attention required|'
    r'verify you are human|ddos-guard|cf-challenge|cf_chl_opt|'
    r'enable javascript and cookies|access denied|http-equiv=["\x27]refresh["\x27])',
    caseSensitive: false,
  );

  static bool _isAllowedNavigationUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return false;
    final host = uri.host.trim();
    if (host.isEmpty) return false;
    if (RecipeImportService.isBlockedHost(host)) return false;
    return RecipeImportService.isRecipeUrl(uri.toString());
  }

  static bool _looksLikeChallengeOrRedirect(String html) {
    if (html.trim().length < 400) return true;
    final sample = html.length > 8192 ? html.substring(0, 8192) : html;
    return _challengePagePattern.hasMatch(sample);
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
          onPageStarted: (_) {
            if (mounted && _lastError != null) {
              setState(() => _lastError = null);
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == false) return;
            if (mounted) {
              setState(() => _lastError = error.description);
            }
          },
          onPageFinished: (_) {
            unawaited(_updateNavigationState());
            if (!_hasAutoExtracted) {
              // Give client-side scripts a brief moment to hydrate JSON-LD/DOM
              Future.delayed(const Duration(milliseconds: 600), () {
                if (mounted && !_hasAutoExtracted) {
                  _tryExtract(manual: false);
                }
              });
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  void dispose() {
    unawaited(_clearWebViewSession());
    super.dispose();
  }

  Future<void> _clearWebViewSession() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await WebViewCookieManager().clearCookies();
    } catch (_) {}
    try {
      await controller.clearLocalStorage();
    } catch (_) {}
    try {
      await controller.clearCache();
    } catch (_) {}
  }

  Future<void> _updateNavigationState() async {
    final controller = _controller;
    if (controller == null || !mounted) return;
    try {
      final canBack = await controller.canGoBack();
      final canForward = await controller.canGoForward();
      if (mounted) {
        setState(() {
          _canGoBack = canBack;
          _canGoForward = canForward;
        });
      }
    } catch (_) {}
  }

  Future<void> _tryExtract({required bool manual}) async {
    final controller = _controller;
    if (!_hasValidUrl || controller == null || _isExtracting || !mounted) {
      return;
    }
    if (!manual && _progress < 100) {
      return;
    }
    setState(() => _isExtracting = true);

    try {
      final currentUrl = await controller.currentUrl();
      final effectiveUrl = (currentUrl != null && currentUrl.isNotEmpty)
          ? currentUrl
          : widget.url;
      if (!manual && !RecipeImportService.isRecipeUrl(effectiveUrl)) {
        return;
      }

      final rawResult = await controller.runJavaScriptReturningResult(
        'document.documentElement.outerHTML',
      );
      final html = _decodeJsString(rawResult);
      if (html == null || html.isEmpty) {
        if (manual && mounted) {
          _showSnack(AppLocalizations.of(context).couldNotReadPageContent);
        }
        return;
      }

      if (!manual && _looksLikeChallengeOrRedirect(html)) {
        // Wait for the user or redirect to finish instead of latching.
        return;
      }

      final recipe = widget.service.parseHtml(html, url: effectiveUrl);
      if (!manual) {
        _hasAutoExtracted = true;
      }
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
    final colorScheme = Theme.of(context).colorScheme;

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
          ? Column(
              children: [
                if (_lastError != null)
                  Material(
                    color: colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 18,
                            color: colorScheme.onErrorContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _lastError!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colorScheme.onErrorContainer,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              setState(() => _lastError = null);
                              _controller?.reload();
                            },
                            child: Text(l10n.retry),
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(child: WebViewWidget(controller: _controller!)),
              ],
            )
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.link_off,
                      size: 48,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.invalidRecipeUrl,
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
      bottomNavigationBar: _hasValidUrl && _controller != null
          ? SafeArea(
              child: Material(
                color: colorScheme.surfaceContainerLow,
                child: SizedBox(
                  height: 44,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        tooltip: l10n.back,
                        onPressed: _canGoBack
                            ? () async {
                                await _controller?.goBack();
                                await _updateNavigationState();
                              }
                            : null,
                        icon: const Icon(Icons.arrow_back),
                      ),
                      IconButton(
                        tooltip: l10n.forward,
                        onPressed: _canGoForward
                            ? () async {
                                await _controller?.goForward();
                                await _updateNavigationState();
                              }
                            : null,
                        icon: const Icon(Icons.arrow_forward),
                      ),
                      IconButton(
                        tooltip: l10n.reload,
                        onPressed: () {
                          setState(() => _lastError = null);
                          _controller?.reload();
                        },
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
