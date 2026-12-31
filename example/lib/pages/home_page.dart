import 'package:flutter/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import '../catalogue.dart';
import '../styling.dart';
import '../theme.dart';
import '../widgets/product_tile.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onShop});

  /// Opens the shop on a category, or on everything.
  final void Function(String? category) onShop;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PageViewRecorder(
      StylzPage.home,
      child: CustomScrollView(
        slivers: [
          const SliverAppBar(title: Text('Jamun Lane'), floating: true),
          SliverToBoxAdapter(child: _Hero(onShop: () => onShop(null))),
          SliverToBoxAdapter(child: _Categories(onShop: onShop)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 28, 16, 12),
            sliver: SliverToBoxAdapter(child: Text('New this week', style: text.titleLarge)),
          ),
          ProductGrid(catalogue.take(6).toList()),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.onShop});

  final VoidCallback onShop;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: StoreColors.jamun,
          borderRadius: BorderRadius.circular(28),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Wedding season, sorted',
                        textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6),
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Kurtas, sarees and jackets from small studios.',
                        style: TextStyle(color: StoreColors.line),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: StoreColors.lime,
                          foregroundColor: StoreColors.ink,
                        ),
                        onPressed: onShop,
                        child: const Text('Shop all'),
                      ),
                    ],
                  ),
                ),
              ),
              if (MediaQuery.textScalerOf(context).scale(1) < 1.5)
                SizedBox(
                  width: 140,
                  height: 260,
                  child: StylzImage(catalogue[8 % catalogue.length].imageUrl),
                ),
            ],
          ),
        ),
      );
}

class _Categories extends StatelessWidget {
  const _Categories({required this.onShop});

  final void Function(String category) onShop;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final category in categories)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: MergeSemantics(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(40),
                    onTap: () => onShop(category),
                    child: Column(
                      children: [
                        ClipOval(
                          child: SizedBox(
                            width: 76,
                            height: 100,
                            child: StylzImage(
                              catalogue
                                  .firstWhere((product) => product.category == category)
                                  .imageUrl,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(category),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}
