import 'package:flutter/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import '../catalogue.dart';
import '../store.dart';
import '../styling.dart';
import '../widgets/size_picker.dart';
import 'bag_page.dart';

class ProductPage extends StatefulWidget {
  const ProductPage(this.product, {super.key});

  final Product product;

  static Future<void> open(BuildContext context, Product product) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (context) => ProductPage(product)));

  @override
  State<ProductPage> createState() => _ProductPageState();
}

class _ProductPageState extends State<ProductPage> {
  late String? _size = widget.product.sizes.length == 1 ? widget.product.sizes.single : null;

  Future<void> _addToBag() async {
    final product = widget.product;
    final size = _size ?? await chooseSize(context, product);
    if (size == null || !mounted) return;
    setState(() => _size = size);
    StoreScope.read(context).addToBag(product, size);
    StylzSenseScope.read(context)?.events.addedToBag(product.forStylz);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('Added to your bag'),
        duration: Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final forStylz = product.forStylz;
    final picture = AspectRatio(
      aspectRatio: 4 / 5,
      child: StylzImage(product.imageUrl, label: product.title),
    );
    return PageViewRecorder(
      StylzPage.product,
      product: product,
      child: Scaffold(
        appBar: AppBar(actions: const [BagButton()]),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (MediaQuery.sizeOf(context).width < 700) ...[
                  picture,
                  _details(context),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Expanded(child: picture), Expanded(child: _details(context))],
                    ),
                  ),
                StylzCompleteTheLook(product: forStylz),
                StylzSimilarItems(product: forStylz),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _details(BuildContext context) {
    final product = widget.product;
    final forStylz = product.forStylz;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (product.brand case final brand?) Text(brand, style: text.bodySmall),
          Text(product.title, style: text.headlineMedium),
          const SizedBox(height: 6),
          if (product.price case final price?) Text(rupees(price), style: text.titleMedium),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: StylzOutfitScoreButton(product: forStylz),
          ),
          const SizedBox(height: 16),
          Text('Size', style: text.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final size in product.sizes)
                ChoiceChip(
                  label: Text(size),
                  selected: size == _size,
                  onSelected: (_) => setState(() => _size = size),
                ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: _addToBag, child: const Text('Add to bag')),
          const SizedBox(height: 10),
          StylzTryOnButton(product: forStylz),
          const SizedBox(height: 16),
          const Text(
            'Made in small batches, so colours can vary a little. Free delivery, and free returns '
            'within 14 days.',
          ),
        ],
      ),
    );
  }
}
