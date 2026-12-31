import 'package:flutter/material.dart';

import '../catalogue.dart';

/// Asks for a size, and returns null when the shopper closes the sheet. A product with one size needs no asking.
Future<String?> chooseSize(BuildContext context, Product product) async {
  if (product.sizes.length == 1) return product.sizes.single;
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final text = Theme.of(context).textTheme;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Choose your size', style: text.titleLarge),
              const SizedBox(height: 4),
              Text(product.title, style: text.bodySmall),
              const SizedBox(height: 12),
              for (final size in product.sizes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(size),
                  trailing: const Icon(Icons.add),
                  onTap: () => Navigator.of(context).pop(size),
                ),
            ],
          ),
        ),
      );
    },
  );
}
