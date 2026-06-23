import 'package:flutter/material.dart';
import '../services/storage_service.dart';
import 'todo_page.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final List<Task> tasks = [];
  bool _isLoading = true;
  late final StorageService _storageService;

  @override
  void initState() {
    super.initState();
    _loadTasks();
  }

  Future<void> _loadTasks() async {
    _storageService = await StorageService.getInstance();
    final loadedTasks = _storageService.loadTasks();
    setState(() {
      tasks.clear();
      tasks.addAll(loadedTasks);
      _isLoading = false;
    });
  }

  int get _totalTasks => tasks.length;
  int get _completedTasks => tasks.where((task) => task.done).length;
  int get _pendingTasks => tasks.where((task) => !task.done).length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '===================\n     DASHBOARD\n===================',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 24),
                  _buildStatRow('Total Tugas', _totalTasks),
                  const SizedBox(height: 12),
                  _buildStatRow('Selesai', _completedTasks),
                  const SizedBox(height: 12),
                  _buildStatRow('Belum Selesai', _pendingTasks),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const TodoPage(),
                        ),
                      );
                      await _loadTasks();
                    },
                    child: const Text('Lihat Tugas'),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildStatRow(String label, int value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 16)),
        Text(value.toString(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
