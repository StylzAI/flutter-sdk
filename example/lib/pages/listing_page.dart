import 'package:flutter/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import '../catalogue.dart';
import '../styling.dart';
import '../widgets/product_tile.dart';

class ListingPage extends StatefulWidget {
  const ListingPage({super.key, this.category});

  /// The category to start on, or null for everything.
  final String? category;

  @override
  State<ListingPage> createState() => _ListingPageState();
}

class _ListingPageState extends State<ListingPage> {
  late String? _category = widget.category;

  @override
  Widget build(BuildContext context) {
    final products = [
      for (final product in catalogue)
        if (_category == null || product.category == _category) product,
    ];
    return PageViewRecorder(
      StylzPage.collection,
      child: CustomScrollView(
        slivers: [
          SliverAppBar(title: Text(_category ?? 'Everything'), floating: true),
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  for (final category in [null, ...categories])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(category ?? 'All'),
                        selected: category == _category,
                        onSelected: (_) => setState(() => _category = category),
                      ),
                    ),
                ],
              ),
            ),
          ),
          ProductGrid(products),
        ],
      ),
    );
  }
}
