import 'package:flutter/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'pages/account_page.dart';
import 'pages/bag_page.dart';
import 'pages/home_page.dart';
import 'pages/listing_page.dart';
import 'store.dart';
import 'styling.dart';
import 'theme.dart';

class ExampleApp extends StatefulWidget {
  const ExampleApp({super.key, this.demoServer});

  final StylzDemoServer? demoServer;

  @override
  State<ExampleApp> createState() => _ExampleAppState();
}

class _ExampleAppState extends State<ExampleApp> {
  final _store = Store();
  late final _sense = createSense(_store, demoServer: widget.demoServer);
  late final _switchedOff = createSwitchedOffSense(_store);

  @override
  void dispose() {
    _sense.dispose();
    _switchedOff.dispose();
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StoreScope(
        store: _store,
        child: ListenableBuilder(
          listenable: _store,
          builder: (context, child) => StylzSenseScope(
            sense: _store.stylingOn ? _sense : _switchedOff,
            child: child!,
          ),
          child: MaterialApp(
            title: 'Jamun Lane',
            theme: storeTheme,
            debugShowCheckedModeBanner: false,
            home: const StoreTabs(),
          ),
        ),
      );
}

enum StoreTab { home, shop, bag, account }

class StoreTabs extends StatefulWidget {
  const StoreTabs({super.key});

  @override
  State<StoreTabs> createState() => _StoreTabsState();
}

class _StoreTabsState extends State<StoreTabs> {
  StoreTab _tab = StoreTab.home;
  String? _category;

  void _open(StoreTab tab, {String? category}) => setState(() {
        _tab = tab;
        _category = category;
      });

  @override
  Widget build(BuildContext context) {
    final bagCount = StoreScope.of(context).bagCount;
    return Scaffold(
      body: switch (_tab) {
        StoreTab.home => HomePage(
            onShop: (category) => _open(StoreTab.shop, category: category),
          ),
        StoreTab.shop => ListingPage(category: _category),
        StoreTab.bag => const BagPage(),
        StoreTab.account => const AccountPage(),
      },
      floatingActionButton: switch (_tab) {
        StoreTab.home || StoreTab.shop => const StylzSearchButton(),
        StoreTab.bag || StoreTab.account => null,
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.index,
        onDestinationSelected: (index) => _open(StoreTab.values[index]),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          const NavigationDestination(icon: Icon(Icons.checkroom), label: 'Shop'),
          NavigationDestination(
            icon: Badge.count(
              count: bagCount,
              isLabelVisible: bagCount > 0,
              backgroundColor: StoreColors.pink,
              child: const Icon(Icons.shopping_bag_outlined),
            ),
            label: 'Bag',
          ),
          const NavigationDestination(icon: Icon(Icons.person_outline), label: 'Account'),
        ],
      ),
    );
  }
}
