import 'package:flutter/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import '../catalogue.dart';
import '../store.dart';
import '../styling.dart';
import '../theme.dart';
import 'checkout_page.dart';

class BagPage extends StatelessWidget {
  const BagPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return PageViewRecorder(
      StylzPage.bag,
      child: Scaffold(
        appBar: AppBar(title: const Text('Your bag')),
        body: store.bag.isEmpty
            ? const Center(child: Text('Your bag is empty.'))
            : ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [for (final item in store.bag) _BagRow(item)],
              ),
        bottomNavigationBar: store.bag.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (context) => const CheckoutPage()),
                    ),
                    child: Text('Check out · ${rupees(store.bagTotal)}'),
                  ),
                ),
              ),
      ),
    );
  }
}

class _BagRow extends StatelessWidget {
  const _BagRow(this.item);

  final BagItem item;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.read(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(width: 76, height: 100, child: StylzImage(item.product.imageUrl)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.product.title),
                Text(item.size, style: text.bodySmall),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(rupees(item.total), style: text.titleMedium),
                    IconButton(
                      tooltip: item.quantity == 1 ? 'Remove' : 'One fewer',
                      icon: Icon(item.quantity == 1 ? Icons.delete_outline : Icons.remove),
                      onPressed: () => store.changeQuantity(item, item.quantity - 1),
                    ),
                    Text('${item.quantity}', style: text.titleMedium),
                    IconButton(
                      tooltip: 'One more',
                      icon: const Icon(Icons.add),
                      onPressed: () => store.changeQuantity(item, item.quantity + 1),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the bag from any page's app bar.
class BagButton extends StatelessWidget {
  const BagButton({super.key});

  @override
  Widget build(BuildContext context) {
    final count = StoreScope.of(context).bagCount;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: IconButton(
        tooltip: 'Bag',
        icon: Badge.count(
          count: count,
          isLabelVisible: count > 0,
          backgroundColor: StoreColors.pink,
          child: const Icon(Icons.shopping_bag_outlined),
        ),
        onPressed: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (context) => const BagPage())),
      ),
    );
  }
}
