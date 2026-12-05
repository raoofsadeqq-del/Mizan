import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MizanApp());
}

class MoneyEntry {
  final String id;
  final String title;
  final double amount;
  final bool isIncome;
  final DateTime date;

  MoneyEntry({
    required this.id,
    required this.title,
    required this.amount,
    required this.isIncome,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'amount': amount,
    'isIncome': isIncome, 'date': date.toIso8601String(),
  };

  factory MoneyEntry.fromJson(Map<String, dynamic> json) => MoneyEntry(
    id: json['id'],
    title: json['title'],
    amount: (json['amount'] as num).toDouble(),
    isIncome: json['isIncome'],
    date: DateTime.parse(json['date']),
  );
}

class MizanApp extends StatelessWidget {
  const MizanApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'ميزان - المصروفات والديون',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B5B)),
      fontFamily: null,
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const storageKey = 'mizan_entries_v1';
  List<MoneyEntry> entries = [];
  bool loading = true;
  int tab = 0;

  @override
  void initState() {
    super.initState();
    loadEntries();
  }

  Future<void> loadEntries() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as List;
        entries = decoded.map((e) => MoneyEntry.fromJson(
          Map<String, dynamic>.from(e))).toList();
      } catch (_) {
        entries = [];
      }
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> saveEntries() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey,
      jsonEncode(entries.map((e) => e.toJson()).toList()));
  }

  double get income => entries.where((e) => e.isIncome)
      .fold(0, (s, e) => s + e.amount);
  double get expenses => entries.where((e) => !e.isIncome)
      .fold(0, (s, e) => s + e.amount);
  double get balance => income - expenses;

  List<MoneyEntry> get thisMonth {
    final now = DateTime.now();
    return entries.where((e) =>
      e.date.year == now.year && e.date.month == now.month).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  double get monthIncome => thisMonth.where((e) => e.isIncome)
      .fold(0, (s, e) => s + e.amount);
  double get monthExpenses => thisMonth.where((e) => !e.isIncome)
      .fold(0, (s, e) => s + e.amount);

  String money(double value) => '${value.toStringAsFixed(2)} ر.ي';

  String dateText(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> addEntry(bool isIncome) async {
    final titleController = TextEditingController();
    final amountController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(isIncome ? 'إضافة دخل' : 'إضافة مصروف'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: titleController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'البيان (مثلاً: راتب، طعام، مواصلات)',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'أدخل البيان' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'المبلغ بالريال اليمني',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').replaceAll(',', '.'));
                    if (n == null || n <= 0) return 'أدخل مبلغاً صحيحاً';
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (result == true) {
      final amount = double.parse(amountController.text.replaceAll(',', '.'));
      setState(() {
        entries.add(MoneyEntry(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          title: titleController.text.trim(),
          amount: amount,
          isIncome: isIncome,
          date: DateTime.now(),
        ));
      });
      await saveEntries();
    }
    titleController.dispose();
    amountController.dispose();
  }

  Future<void> deleteEntry(MoneyEntry entry) async {
    setState(() => entries.removeWhere((e) => e.id == entry.id));
    await saveEntries();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('ميزان', style: TextStyle(fontWeight: FontWeight.bold)),
          centerTitle: true,
        ),
        body: tab == 0 ? dashboard() : reportPage(),
        floatingActionButton: tab == 0
          ? FloatingActionButton.extended(
              onPressed: () => showModalBottomSheet(
                context: context,
                builder: (ctx) => Directionality(
                  textDirection: TextDirection.rtl,
                  child: SafeArea(child: Wrap(children: [
                    ListTile(
                      leading: const Icon(Icons.add_circle, color: Colors.green),
                      title: const Text('تسجيل دخل'),
                      onTap: () { Navigator.pop(ctx); addEntry(true); },
                    ),
                    ListTile(
                      leading: const Icon(Icons.remove_circle, color: Colors.red),
                      title: const Text('تسجيل مصروف'),
                      onTap: () { Navigator.pop(ctx); addEntry(false); },
                    ),
                  ])),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('إضافة عملية'),
            )
          : null,
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet), label: 'الرئيسية'),
            NavigationDestination(icon: Icon(Icons.bar_chart), label: 'التقرير الشهري'),
          ],
        ),
      ),
    );
  }

  Widget dashboard() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: Theme.of(context).colorScheme.primaryContainer,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('الرصيد الإجمالي', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          Text(money(balance), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('الرصيد = إجمالي الدخل − إجمالي المصروفات'),
        ]),
      ),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: summaryCard('إجمالي الدخل', income, Icons.trending_up, Colors.green)),
        const SizedBox(width: 10),
        Expanded(child: summaryCard('إجمالي المصروفات', expenses, Icons.trending_down, Colors.red)),
      ]),
      const SizedBox(height: 22),
      const Text('آخر العمليات', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (entries.isEmpty)
        const Card(child: Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: Text('لا توجد عمليات بعد. اضغط «إضافة عملية» للبدء.')),
        ))
      else
        ...([...entries]..sort((a,b) => b.date.compareTo(a.date)))
          .take(30).map(entryTile),
      const SizedBox(height: 80),
    ],
  );

  Widget summaryCard(String title, double value, IconData icon, Color color) =>
    Card(child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color),
        const SizedBox(height: 8),
        Text(title, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 5),
        Text(money(value), style: TextStyle(fontWeight: FontWeight.bold, color: color)),
      ]),
    ));

  Widget entryTile(MoneyEntry e) => Card(
    child: ListTile(
      leading: CircleAvatar(
        backgroundColor: e.isIncome ? Colors.green.shade100 : Colors.red.shade100,
        child: Icon(e.isIncome ? Icons.add : Icons.remove,
          color: e.isIncome ? Colors.green : Colors.red),
      ),
      title: Text(e.title),
      subtitle: Text(dateText(e.date)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('${e.isIncome ? '+' : '-'}${money(e.amount)}',
          style: TextStyle(fontWeight: FontWeight.bold,
            color: e.isIncome ? Colors.green : Colors.red)),
        PopupMenuButton<String>(
          onSelected: (v) { if (v == 'delete') deleteEntry(e); },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'delete', child: Text('حذف العملية')),
          ],
        ),
      ]),
    ),
  );

  Widget reportPage() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('تقرير شهر ${DateTime.now().month} / ${DateTime.now().year}',
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 14),
      summaryCard('الدخل خلال هذا الشهر', monthIncome, Icons.trending_up, Colors.green),
      summaryCard('المصروفات خلال هذا الشهر', monthExpenses, Icons.trending_down, Colors.red),
      Card(child: ListTile(
        title: const Text('صافي الشهر', style: TextStyle(fontWeight: FontWeight.bold)),
        trailing: Text(money(monthIncome - monthExpenses),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      )),
      const SizedBox(height: 16),
      const Text('عمليات هذا الشهر', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
      if (thisMonth.isEmpty)
        const Padding(padding: EdgeInsets.all(20), child: Text('لا توجد عمليات في هذا الشهر.'))
      else
        ...thisMonth.map(entryTile),
    ],
  );
}
