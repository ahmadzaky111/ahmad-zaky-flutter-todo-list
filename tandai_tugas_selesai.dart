import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class TodoPage extends StatefulWidget {
  const TodoPage({super.key});

  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> {
  final TextEditingController controller = TextEditingController();
  final List<String> categories = ['Kuliah', 'Pribadi', 'Organisasi'];
  String selectedCategory = 'Kuliah';
  DateTime? selectedDeadline;
  final List<Map<String, dynamic>> tasks = [];
  late final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin;

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    await _initializeNotifications();
    await _loadTasks();
  }

  Future<void> _initializeNotifications() async {
    flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
    tz.initializeTimeZones();

    const initializationSettingsAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initializationSettingsDarwin = DarwinInitializationSettings();
    const initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsDarwin,
      macOS: initializationSettingsDarwin,
    );

    await flutterLocalNotificationsPlugin.initialize(initializationSettings);
  }

  Future<void> _loadTasks() async {
    final prefs = await SharedPreferences.getInstance();
    final savedData = prefs.getString('tasks');
    if (savedData != null) {
      final loadedTasks = (jsonDecode(savedData) as List)
          .map((task) => Map<String, dynamic>.from(task as Map))
          .toList();
      setState(() {
        tasks.clear();
        tasks.addAll(loadedTasks);
      });
    }

    for (final task in tasks) {
      final done = task['done'] as bool? ?? false;
      final deadlineString = task['deadline'] as String?;
      final id = task['id'] as int?;
      if (!done && deadlineString != null && id != null) {
        final deadline = DateTime.tryParse(deadlineString);
        if (deadline != null && deadline.isAfter(DateTime.now())) {
          await _scheduleNotification(id, task['title'] as String, deadline);
        }
      }
    }
  }

  Future<void> _saveTasks() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tasks', jsonEncode(tasks));
  }

  Future<void> _scheduleNotification(int id, String title, DateTime dateTime) async {
    if (dateTime.isBefore(DateTime.now())) return;

    await flutterLocalNotificationsPlugin.zonedSchedule(
      id,
      'Pengingat Tugas',
      'Tugas "$title" harus diselesaikan sekarang.',
      tz.TZDateTime.from(dateTime, tz.local),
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
    await flutterLocalNotificationsPlugin.cancel(id);
  }

  void _selectCategory(String? value) {
    if (value != null) {
      setState(() {
        selectedCategory = value;
      });
    }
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
      selectedDeadline = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  void addTask() {
    if (controller.text.isNotEmpty) {
      final newTask = {
        'id': DateTime.now().millisecondsSinceEpoch.remainder(1000000000),
        'title': controller.text,
        'done': false,
        'category': selectedCategory,
        'deadline': selectedDeadline?.toIso8601String(),
      };

      setState(() {
        tasks.add(newTask);
      });
      controller.clear();
      selectedDeadline = null;
      _saveTasks();

      final deadline = newTask['deadline'] != null ? DateTime.parse(newTask['deadline'] as String) : null;
      if (deadline != null && deadline.isAfter(DateTime.now())) {
        _scheduleNotification(newTask['id'] as int, newTask['title'] as String, deadline);
      }
    }
  }

  void deleteTask(int index) {
    final task = tasks[index];
    final id = task['id'] as int?;
    if (id != null) {
      _cancelNotification(id);
    }
    setState(() {
      tasks.removeAt(index);
    });
    _saveTasks();
  }

  void toggleTask(int index) {
    final task = tasks[index];
    final done = task['done'] as bool;
    final deadlineString = task['deadline'] as String?;
    final id = task['id'] as int?;

    setState(() {
      tasks[index]['done'] = !done;
    });
    _saveTasks();

    if (id != null) {
      if (!done && deadlineString != null) {
        final deadline = DateTime.tryParse(deadlineString);
        if (deadline != null && deadline.isAfter(DateTime.now())) {
          _scheduleNotification(id, task['title'] as String, deadline);
        }
      } else {
        _cancelNotification(id);
      }
    }
  }

  String _formatDeadline(DateTime deadline) {
    final day = deadline.day.toString().padLeft(2, '0');
    final month = deadline.month.toString().padLeft(2, '0');
    final year = deadline.year.toString();
    final hour = deadline.hour.toString().padLeft(2, '0');
    final minute = deadline.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }

  Widget _buildTaskList() {
    if (tasks.isEmpty) {
      return const Center(
        child: Text(
          'Belum ada tugas. Tambahkan tugas baru.',
          textAlign: TextAlign.center,
        ),
      );
    }

    return ListView.builder(
      itemCount: tasks.length,
      itemBuilder: (context, index) {
        final task = tasks[index];
        final done = task['done'] as bool;
        final category = task['category'] as String? ?? 'Umum';
        final deadlineString = task['deadline'] as String?;
        final deadline = deadlineString != null ? DateTime.tryParse(deadlineString) : null;
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: ListTile(
            leading: Checkbox(
              value: done,
              onChanged: (_) => toggleTask(index),
            ),
            title: Text(
              task['title'] as String,
              style: TextStyle(
                decoration: done ? TextDecoration.lineThrough : TextDecoration.none,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Kategori: $category'),
                if (deadline != null) Text('Deadline: ${_formatDeadline(deadline)}'),
              ],
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete),
              onPressed: () => deleteTask(index),
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('To Do List'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            DropdownButtonFormField<String>(
              initialValue: selectedCategory,
              decoration: const InputDecoration(
                labelText: 'Kategori',
                border: OutlineInputBorder(),
              ),
              items: categories
                  .map((category) => DropdownMenuItem(
                        value: category,
                        child: Text(category),
                      ))
                  .toList(),
              onChanged: _selectCategory,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Masukkan Tugas',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => addTask(),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    selectedDeadline == null
                        ? 'Pilih deadline tugas'
                        : 'Deadline: ${_formatDeadline(selectedDeadline!)}',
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
                onPressed: addTask,
                child: const Text('Tambah'),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _buildTaskList(),
            ),
          ],
        ),
      ),
    );
  }
}
