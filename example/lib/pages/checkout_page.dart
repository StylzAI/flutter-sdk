import 'package:flutter/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import '../catalogue.dart';
import '../store.dart';
import '../theme.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key});

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final _form = GlobalKey<FormState>();

  void _placeOrder() {
    if (!_form.currentState!.validate()) return;
    final orderNumber = StoreScope.read(context).placeOrder();
    StylzSenseScope.read(context)?.events.orderPlaced(orderNumber);
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (context) => OrderPlacedPage(orderNumber)),
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Checkout')),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const _Field('Name', 'Asha Menon'),
              const _Field('Address', '14 Church Street'),
              const _Field('City', 'Bengaluru'),
              const SizedBox(height: 8),
              const Text('Pay on delivery. This is a sample store: nothing is sold or sent.'),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _placeOrder,
                child: Text('Place order · ${rupees(StoreScope.of(context).bagTotal)}'),
              ),
            ],
          ),
        ),
      );
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.sample);

  final String label;
  final String sample;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          initialValue: sample,
          decoration: InputDecoration(labelText: label),
          textInputAction: TextInputAction.next,
          validator: (value) => value!.trim().isEmpty ? 'Enter your ${label.toLowerCase()}' : null,
        ),
      );
}

class OrderPlacedPage extends StatelessWidget {
  const OrderPlacedPage(this.orderNumber, {super.key});

  final String orderNumber;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 36,
                  backgroundColor: StoreColors.lime,
                  child: Icon(Icons.check, size: 36, color: StoreColors.ink),
                ),
                const SizedBox(height: 20),
                Text('Thank you', style: text.headlineMedium),
                const SizedBox(height: 8),
                Text(
                  'Order $orderNumber is on its way to being packed.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Keep shopping'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
