import 'package:flutter/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import '../catalogue.dart';
import '../pages/product_page.dart';

/// A product in the store's grid, with its outfit score over the picture.
class ProductTile extends StatelessWidget {
  const ProductTile(this.product, {super.key});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Stack(
      children: [
        Positioned.fill(
          child: MergeSemantics(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => ProductPage.open(context, product),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: StylzImage(product.imageUrl),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (product.brand case final brand?)
                    Text(brand,
                        style: text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(product.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (product.price case final price?) Text(rupees(price), style: text.titleMedium),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          child: StylzOutfitScoreBadge(product: product.forStylz),
        ),
      ],
    );
  }
}

/// A grid of products that fits as many columns as the screen has room for.
class ProductGrid extends StatelessWidget {
  const ProductGrid(this.products, {super.key});

  final List<Product> products;

  @override
  Widget build(BuildContext context) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 240,
            mainAxisExtent: 220 + MediaQuery.textScalerOf(context).scale(70),
            crossAxisSpacing: 14,
            mainAxisSpacing: 20,
          ),
          itemCount: products.length,
          itemBuilder: (context, index) => ProductTile(products[index]),
        ),
      );
}
