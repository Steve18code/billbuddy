import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BillBuddyApp());
}

class BillBuddyApp extends StatefulWidget {
  const BillBuddyApp({super.key});

  @override
  State<BillBuddyApp> createState() => _BillBuddyAppState();
}

class _BillBuddyAppState extends State<BillBuddyApp> {
  ThemeMode _mode = ThemeMode.system;
  String _currency = '₦';

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _mode = ThemeMode.values[prefs.getInt('themeMode') ?? 0];
      _currency = prefs.getString('currency') ?? '₦';
    });
  }

  Future<void> _saveTheme(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('themeMode', ThemeMode.values.indexOf(mode));
    setState(() => _mode = mode);
  }

  Future<void> _saveCurrency(String currency) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('currency', currency);
    setState(() => _currency = currency);
  }

  @override
  Widget build(BuildContext context) {
    const seed = Colors.lightBlue;
    return MaterialApp(
      title: 'Bill Buddy',
      debugShowCheckedModeBanner: false,
      themeMode: _mode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
        ),
      ),
      home: HomeScreen(
        initialCurrency: _currency,
        onCurrencyChanged: _saveCurrency,
        themeMode: _mode,
        onThemeModeChanged: _saveTheme,
      ),
    );
  }
}

class Participant {
  Participant({required this.name, this.amount = 0});
  String name;
  double amount; // Final owed amount after split

  Map<String, dynamic> toJson() => {'name': name, 'amount': amount};
  factory Participant.fromJson(Map<String, dynamic> j) =>
      Participant(name: j['name'], amount: (j['amount'] as num).toDouble());
}

class SplitEntry {
  SplitEntry({
    required this.id,
    required this.timestamp,
    required this.currency,
    required this.total,
    required this.tipPercent,
    required this.discountPercent,
    required this.participants,
    this.note = '',
  });

  final String id;
  final DateTime timestamp;
  final String currency;
  final double total;
  final double tipPercent;
  final double discountPercent;
  final List<Participant> participants;
  final String note;

  Map<String, dynamic> toJson() => {
    'id': id,
    'timestamp': timestamp.toIso8601String(),
    'currency': currency,
    'total': total,
    'tipPercent': tipPercent,
    'discountPercent': discountPercent,
    'participants': participants.map((p) => p.toJson()).toList(),
    'note': note,
  };

  factory SplitEntry.fromJson(Map<String, dynamic> j) => SplitEntry(
    id: j['id'],
    timestamp: DateTime.parse(j['timestamp']),
    currency: j['currency'],
    total: (j['total'] as num).toDouble(),
    tipPercent: (j['tipPercent'] as num).toDouble(),
    discountPercent: (j['discountPercent'] as num).toDouble(),
    participants: (j['participants'] as List)
        .map((e) => Participant.fromJson(e as Map<String, dynamic>))
        .toList(),
    note: j['note'] ?? '',
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.initialCurrency,
    required this.onCurrencyChanged,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  final String initialCurrency;
  final ValueChanged<String> onCurrencyChanged;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  late final TabController _tabController;

  final _totalCtrl = TextEditingController();
  final _tipCtrl = TextEditingController(text: '0');
  final _discountCtrl = TextEditingController(text: '0');
  final _nameCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  final List<Participant> _people = [];
  String _currency = '₦';
  List<SplitEntry> _history = [];
  bool _customSplit = false;

  @override
  void initState() {
    super.initState();
    _currency = widget.initialCurrency;
    _tabController = TabController(length: 2, vsync: this);
    _loadHistory();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _totalCtrl.dispose();
    _tipCtrl.dispose();
    _discountCtrl.dispose();
    _nameCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('history') ?? [];
    setState(() {
      _history =
          list
              .map(
                (s) =>
                    SplitEntry.fromJson(jsonDecode(s) as Map<String, dynamic>),
              )
              .toList()
            ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    });
  }

  Future<void> _saveToHistory(SplitEntry entry) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('history') ?? [];
    list.insert(0, jsonEncode(entry.toJson()));
    // keep last 50
    while (list.length > 50) list.removeLast();
    await prefs.setStringList('history', list);
    await _loadHistory();
  }

  String _formatCurrency(double value) {
    final fmt = NumberFormat.currency(symbol: _currency, decimalDigits: 2);
    return fmt.format(value);
  }

  void _addPerson() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _people.add(Participant(name: name));
      _nameCtrl.clear();
    });
  }

  void _removePerson(int index) {
    setState(() => _people.removeAt(index));
  }

  double get _total =>
      double.tryParse(_totalCtrl.text.replaceAll(',', '')) ?? 0;
  double get _tipPercent => double.tryParse(_tipCtrl.text) ?? 0;
  double get _discountPercent => double.tryParse(_discountCtrl.text) ?? 0;

  double get _totalWithAdjustments {
    final tip = _total * (_tipPercent / 100);
    final discount = _total * (_discountPercent / 100);
    return (_total + tip - discount).clamp(0, double.infinity);
  }

  void _splitEvenly() {
    if (_people.isEmpty) return;
    final each = _totalWithAdjustments / _people.length;
    setState(() {
      for (final p in _people) {
        p.amount = double.parse(each.toStringAsFixed(2));
      }
    });
  }

  void _saveCurrentSplit() {
    if (_totalWithAdjustments <= 0 || _people.isEmpty) return;
    final entry = SplitEntry(
      id: UniqueKey().toString(),
      timestamp: DateTime.now(),
      currency: _currency,
      total: _totalWithAdjustments,
      tipPercent: _tipPercent,
      discountPercent: _discountPercent,
      participants: _people
          .map((p) => Participant(name: p.name, amount: p.amount))
          .toList(),
      note: _noteCtrl.text, // <-- Add note
    );
    _saveToHistory(entry);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Saved to history')));
  }

  void _clearAll() {
    setState(() {
      _totalCtrl.clear();
      _tipCtrl.text = '0';
      _discountCtrl.text = '0';
      _people.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isWide = size.width > 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bill Buddy'),
        actions: [
          _CurrencyPicker(
            value: _currency,
            onChanged: (c) {
              setState(() => _currency = c);
              widget.onCurrencyChanged(c);
            },
          ),
          const SizedBox(width: 8),
          _ThemeToggle(
            mode: widget.themeMode,
            onChanged: widget.onThemeModeChanged,
          ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Split'),
            Tab(text: 'History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildInputsCard()),
                      const SizedBox(width: 16),
                      Expanded(child: _buildPeopleCard()),
                    ],
                  )
                : ListView(
                    children: [
                      _buildInputsCard(),
                      const SizedBox(height: 12),
                      _buildPeopleCard(),
                    ],
                  ),
          ),
          _HistoryTab(
            entries: _history,
            formatCurrency: _formatCurrency,
            onClearAll: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.remove('history');
              await _loadHistory();
            },
          ),
        ],
      ),
      floatingActionButton: _tabController.index == 0
          ? FloatingActionButton.extended(
              onPressed: _saveCurrentSplit,
              label: const Text('Save Split'),
              icon: const Icon(Icons.save_rounded),
            )
          : null,
    );
  }

  Widget _buildInputsCard() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _totalCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Total Amount (${_currency})',
                      prefixIcon: const Icon(Icons.attach_money_rounded),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Adjusted Total',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    Text(
                      _formatCurrency(_totalWithAdjustments),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tipCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Tip %',
                      prefixIcon: Icon(Icons.percent_rounded),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _discountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Discount %',
                      prefixIcon: Icon(Icons.local_offer_rounded),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Add name',
                      prefixIcon: Icon(Icons.person_add_alt_1_rounded),
                    ),
                    onSubmitted: (_) => _addPerson(),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: _addPerson,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Switch(
                  value: _customSplit,
                  onChanged: (v) => setState(() => _customSplit = v),
                ),
                Text(_customSplit ? 'Custom Split' : 'Even Split'),
              ],
            ),
            Container(height: 12),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Add a note (optional)',
                prefixIcon: Icon(Icons.note_add_rounded),
              ),
            ),
            Container(height: 12),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!_customSplit)
                  FilledButton.tonal(
                    onPressed: _splitEvenly,
                    child: const Text('Split Evenly'),
                  ),
                OutlinedButton(
                  onPressed: _clearAll,
                  child: const Text('Clear'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPeopleCard() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.group_rounded),
                const SizedBox(width: 8),
                Text(
                  'People (${_people.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_people.isEmpty)
              Text(
                'Add names to begin splitting',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ...List.generate(_people.length, (i) => _personTile(i)),
            const SizedBox(height: 12),
            if (_people.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Total: ${_formatCurrency(_people.fold<double>(0, (s, p) => s + p.amount))}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _personTile(int index) {
    final p = _people[index];
    final controller = TextEditingController(text: p.amount.toStringAsFixed(2));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: TextFormField(
              initialValue: p.name,
              decoration: const InputDecoration(labelText: 'Name'),
              onChanged: (v) => p.name = v,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: 'Owes (${_currency})'),
              enabled: _customSplit, // <-- Only editable in custom split mode
              onChanged: (v) {
                final val = double.tryParse(v) ?? 0;
                p.amount = val;
                setState(() {});
              },
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Remove',
            onPressed: () => _removePerson(index),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _HistoryTab extends StatelessWidget {
  const _HistoryTab({
    required this.entries,
    required this.formatCurrency,
    required this.onClearAll,
  });

  final List<SplitEntry> entries;
  final String Function(double) formatCurrency;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const Center(child: Text('No past splits yet'));
    }

    Future<void> _exportCSV(BuildContext ctx) async {
      final rows = <List<String>>[
        [
          'Date',
          'Note',
          'Currency',
          'Total',
          'Tip %',
          'Discount %',
          'Participants',
        ],
        ...entries.map(
          (e) => [
            DateFormat('yyyy-MM-dd HH:mm').format(e.timestamp),
            e.note,
            e.currency,
            e.total.toStringAsFixed(2),
            e.tipPercent.toStringAsFixed(2),
            e.discountPercent.toStringAsFixed(2),
            e.participants
                .map((p) => '${p.name} (${p.amount.toStringAsFixed(2)})')
                .join('; '),
          ],
        ),
      ];
      final csv = rows.map((r) => r.map((v) => '"$v"').join(',')).join('\n');
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/billbuddy_history.csv');
      await file.writeAsString(csv);
      ScaffoldMessenger.of(
        ctx,
      ).showSnackBar(SnackBar(content: Text('Exported to ${file.path}')));
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              const Icon(Icons.history_rounded),
              const SizedBox(width: 8),
              Text(
                'Saved Splits',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: onClearAll,
                icon: const Icon(Icons.delete_sweep_rounded),
                label: const Text('Clear All'),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () => _exportCSV(context),
                icon: const Icon(Icons.download_rounded),
                label: const Text('Export CSV'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: entries.length,
            itemBuilder: (context, i) {
              final e = entries[i];
              final df = DateFormat('yyyy-MM-dd • HH:mm');
              final total = e.participants.fold<double>(
                0,
                (s, p) => s + p.amount,
              );
              return Card(
                elevation: 0,
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                  title: Text('${e.currency}${total.toStringAsFixed(2)}'),
                  subtitle: Text(df.format(e.timestamp)),
                  children: [
                    if (e.note.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Row(
                          children: [
                            const Icon(Icons.note_rounded, size: 18),
                            const SizedBox(width: 6),
                            Expanded(child: Text(e.note)),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.receipt_long_rounded, size: 18),
                              const SizedBox(width: 6),
                              Text(
                                'Tip: ${e.tipPercent.toStringAsFixed(2)}%  •  Discount: ${e.discountPercent.toStringAsFixed(2)}%',
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ...e.participants.map(
                            (p) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(p.name),
                              trailing: Text(formatCurrency(p.amount)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CurrencyPicker extends StatelessWidget {
  const _CurrencyPicker({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  static const _currencies = <String>[
    '₦',
    '\$',
    '€',
    '£',
    '¥',
    'C\$',
    'A\$',
    '₹',
  ];

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Currency',
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (context) => _currencies
          .map((c) => PopupMenuItem(value: c, child: Text(c)))
          .toList(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0),
        child: Row(
          children: [
            const Icon(Icons.currency_exchange_rounded),
            const SizedBox(width: 4),
            Text(value),
            const Icon(Icons.arrow_drop_down_rounded),
          ],
        ),
      ),
    );
  }
}

class _ThemeToggle extends StatelessWidget {
  const _ThemeToggle({required this.mode, required this.onChanged});
  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<ThemeMode>(
      tooltip: 'Theme',
      initialValue: mode,
      onSelected: onChanged,
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: ThemeMode.system,
          child: ListTile(
            leading: Icon(Icons.auto_awesome_rounded),
            title: Text('System'),
          ),
        ),
        PopupMenuItem(
          value: ThemeMode.light,
          child: ListTile(
            leading: Icon(Icons.wb_sunny_rounded),
            title: Text('Light'),
          ),
        ),
        PopupMenuItem(
          value: ThemeMode.dark,
          child: ListTile(
            leading: Icon(Icons.nightlight_round),
            title: Text('Dark'),
          ),
        ),
      ],
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 8.0),
        child: Icon(Icons.palette_rounded),
      ),
    );
  }
}
