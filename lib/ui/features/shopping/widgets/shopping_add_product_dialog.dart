import 'package:flutter/material.dart';
import '../../../../generated/app_localizations.dart';
import '../../../../services/shopping_products_service.dart';

class ShoppingAddProductDialog extends StatefulWidget {
  final ShoppingProductsService productsService;

  const ShoppingAddProductDialog({super.key, required this.productsService});

  @override
  State<ShoppingAddProductDialog> createState() =>
      _ShoppingAddProductDialogState();
}

class _ShoppingAddProductDialogState extends State<ShoppingAddProductDialog> {
  String? _selectedSection;
  final _productENController = TextEditingController();
  final _productNLController = TextEditingController();
  late List<String> _sections;
  bool _isSaving = false;
  String? _errorMessage;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _sections = widget.productsService.getSections();
    if (_sections.isNotEmpty) {
      _selectedSection = _sections.first;
    }
  }

  @override
  void dispose() {
    _productENController.dispose();
    _productNLController.dispose();
    super.dispose();
  }

  Future<void> _addProduct() async {
    if (_isSaving) return;
    final l10n = AppLocalizations.of(context);
    final enName = _productENController.text.trim();
    if (_selectedSection == null || enName.isEmpty) {
      setState(() {
        _errorMessage = l10n.pleaseFillRequiredFields;
        _successMessage = null;
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
      _successMessage = null;
    });

    final products = widget.productsService.getProductsForSection(
      _selectedSection!,
    );

    // Find the matching NL name if available, or use EN as fallback
    String? nlName;
    if (_productNLController.text.trim().isNotEmpty) {
      nlName = _productNLController.text.trim();
    } else {
      for (final p in products) {
        if (p.productEN.toLowerCase() == enName.toLowerCase()) {
          nlName = p.productNL;
          break;
        }
      }
      nlName ??= enName;
    }

    final sectionNL = products.isNotEmpty
        ? products.first.sectionNL
        : _selectedSection!;

    final product = ShoppingProduct(
      sectionNL: sectionNL,
      sectionEN: _selectedSection!,
      productNL: nlName,
      productEN: enName,
    );

    try {
      await widget.productsService.addProduct(product);
      if (!mounted) return;
      _productENController.clear();
      _productNLController.clear();
      setState(() {
        _isSaving = false;
        _successMessage = l10n.productAdded;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'Could not add product. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasSections = _sections.isNotEmpty;

    return AlertDialog(
      title: Text(l10n.addProductToDatabase),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.chooseSectionAndEnterProduct,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            if (hasSections)
              DropdownButton<String>(
                isExpanded: true,
                value: _selectedSection,
                items: _sections
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: _isSaving
                    ? null
                    : (newVal) => setState(() {
                        _selectedSection = newVal;
                        _errorMessage = null;
                        _successMessage = null;
                      }),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'No sections available.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _productENController,
              enabled: !_isSaving && hasSections,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: l10n.productNameEn,
                hintText: l10n.productNameEnHint,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_errorMessage != null || _successMessage != null) {
                  setState(() {
                    _errorMessage = null;
                    _successMessage = null;
                  });
                }
              },
              onSubmitted: (_) => _isSaving ? null : _addProduct(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _productNLController,
              enabled: !_isSaving && hasSections,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: l10n.productNameNlOptional,
                hintText: l10n.productNameNlHint,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_errorMessage != null || _successMessage != null) {
                  setState(() {
                    _errorMessage = null;
                    _successMessage = null;
                  });
                }
              },
              onSubmitted: (_) => _isSaving ? null : _addProduct(),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ] else if (_successMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _successMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        ElevatedButton(
          onPressed: (_isSaving || !hasSections) ? null : _addProduct,
          child: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.add),
        ),
      ],
    );
  }
}
