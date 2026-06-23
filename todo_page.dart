import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../services/storage_service.dart';

class TodoPage extends StatefulWidget {
  const TodoPage({super.key});

  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> {
  final TextEditingController _controller = TextEditingController();
  final List<String> _categories = ['Kuliah', 'Pribadi', 'Organisasi'];
  String _selectedCategory = 'Kuliah';
  DateTime? _selectedDeadline;
  final List<Task> _tasks = [];
  bool _isLoading = true;
  late final FlutterLocalNotificationsPlugin _notificationsPlugin;
  late final StorageService _storageService;

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    await _initializeNotifications();
    _storageService = await StorageService.getInstance();
    await _loadTasks();
    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _initializeNotifications() async {
    _notificationsPlugin = FlutterLocalNotificationsPlugin();
    tz.initializeTimeZones();

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings();
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
      macOS: iosSettings,
    );

    await _notificationsPlugin.initialize(initSettings);
  }

  Future<void> _loadTasks() async {
    final loadedTasks = _storageService.loadTasks();
    setState(() {
      _tasks.clear();
      _tasks.addAll(loadedTasks);
    });

    for (final task in _tasks) {
      if (!task.done && task.deadline != null) {
        _scheduleNotification(task);
      }
    }
  }

  Future<void> _saveTasks() async {
    await _storageService.saveTasks(_tasks);
  }

  Future<void> _scheduleNotification(Task task) async {
    final deadline = task.deadline;
    if (deadline == null || deadline.isBefore(DateTime.now())) {
      return;
    }

    await _notificationsPlugin.zonedSchedule(
      task.id,
      'Pengingat Tugas',
      'Tugas "${task.title}" akan berakhir hari ini',
      tz.TZDateTime.from(deadline, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'todo_channel',
          'Pengingat To Do',
          channelDescription: 'Pengingat deadline tugas',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  Future<void> _cancelNotification(int id) async {
    await _notificationsPlugin.cancel(id);
  }

  Future<void> _selectDeadline() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
    );
    if (!mounted || date == null) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now.hour, minute: now.minute),
    );
    if (!mounted || time == null) return;

    setState(() {
      _selectedDeadline = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  void _addTask() {
    if (_controller.text.isEmpty) return;

    final task = Task(
      id: DateTime.now().millisecondsSinceEpoch.remainder(1000000000),
      title: _controller.text.trim(),
      done: false,
      category: _selectedCategory,
      deadline: _selectedDeadline,
    );

    setState(() {
      _tasks.add(task);
      _controller.clear();
      _selectedDeadline = null;
    });
    _saveTasks();
    _scheduleNotification(task);
  }

  void _deleteTask(int index) {
    final task = _tasks[index];
    _cancelNotification(task.id);
    setState(() {
      _tasks.removeAt(index);
    });
    _saveTasks();
  }

  void _toggleTask(int index) {
    final task = _tasks[index];
    final updatedTask = task.copyWith(done: !task.done);

    setState(() {
      _tasks[index] = updatedTask;
    });
    _saveTasks();

    if (updatedTask.done) {
      _cancelNotification(updatedTask.id);
    } else {
      _scheduleNotification(updatedTask);
    }
  }

  Future<void> _editTask(int index) async {
    final task = _tasks[index];
    final editController = TextEditingController(text: task.title);
    String editCategory = task.category;
    DateTime? editDeadline = task.deadline;

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Edit Tugas'),
          content: StatefulBuilder(
            builder: (context, setState) {
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: editController,
                      decoration: const InputDecoration(labelText: 'Judul tugas'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: editCategory,
                      items: _categories
                          .map((category) => DropdownMenuItem(
                                value: category,
                                child: Text(category),
                              ))
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            editCategory = value;
                          });
                        }
                      },
                      decoration: const InputDecoration(labelText: 'Kategori'),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            editDeadline == null
                                ? 'Belum ada deadline'
                                : 'Deadline: ${_formatDeadline(editDeadline!)}',
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            final now = DateTime.now();
                            final DateTime initialDate = editDeadline ?? now;
                            final date = await showDatePicker(
                              context: context,
                              initialDate: initialDate,
                              firstDate: now,
                              lastDate: DateTime(now.year + 5),
                            );
                            if (!mounted || date == null) return;

                            final BuildContext pickerContext = context;
                            final time = await showTimePicker(
                              // ignore: use_build_context_synchronously
                              context: pickerContext,
                              initialTime: TimeOfDay.fromDateTime(initialDate),
                            );
                            if (!mounted || time == null) return;

                            setState(() {
                              editDeadline = DateTime(date.year, date.month, date.day, time.hour, time.minute);
                            });
                          },
                          child: const Text('Pilih'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                if (editController.text.trim().isEmpty) return;
                final updatedTask = task.copyWith(
                  title: editController.text.trim(),
                  category: editCategory,
                  deadline: editDeadline,
                );

                setState(() {
                  _tasks[index] = updatedTask;
                });
                _saveTasks();
                if (!updatedTask.done) {
                  _scheduleNotification(updatedTask);
                }
                Navigator.of(context).pop();
              },
              child: const Text('Simpan'),
            ),
          ],
        );
      },
    );
  }

  String _formatDeadline(DateTime deadline) {
    final day = deadline.day.toString().padLeft(2, '0');
    final month = deadline.month.toString().padLeft(2, '0');
    final year = deadline.year.toString();
    final hour = deadline.hour.toString().padLeft(2, '0');
    final minute = deadline.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Daftar Tugas'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _selectedCategory,
                    decoration: const InputDecoration(
                      labelText: 'Kategori',
                      border: OutlineInputBorder(),
                    ),
                    items: _categories
                        .map((category) => DropdownMenuItem(
                              value: category,
                              child: Text(category),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          _selectedCategory = value;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      labelText: 'Masukkan Tugas',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _addTask(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _selectedDeadline == null
                              ? 'Pilih deadline tugas'
                              : 'Deadline: ${_formatDeadline(_selectedDeadline!)}',
                        ),
                      ),
                      TextButton(
                        onPressed: _selectDeadline,
                        child: const Text('Pilih Deadline'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _addTask,
                      child: const Text('Tambah'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: _tasks.isEmpty
                        ? const Center(
                            child: Text(
                              'Belum ada tugas. Tambahkan tugas baru.',
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.builder(
                            itemCount: _tasks.length,
                            itemBuilder: (context, index) {
                              final task = _tasks[index];
                              return Card(
                                margin: const EdgeInsets.symmetric(vertical: 6),
                                child: ListTile(
                                  leading: Checkbox(
                                    value: task.done,
                                    onChanged: (_) => _toggleTask(index),
                                  ),
                                  title: Text(
                                    task.title,
                                    style: TextStyle(
                                      decoration: task.done
                                          ? TextDecoration.lineThrough
                                          : TextDecoration.none,
                                    ),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Kategori: ${task.category}'),
                                      if (task.deadline != null)
                                        Text('Deadline: ${_formatDeadline(task.deadline!)}'),
                                    ],
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.edit),
                                        onPressed: () => _editTask(index),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete),
                                        onPressed: () => _deleteTask(index),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}
