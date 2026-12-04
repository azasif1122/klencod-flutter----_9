import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SocialFoldersApp());
}

class SocialFoldersApp extends StatelessWidget {
  const SocialFoldersApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'مجلدات النشر والجدولة',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E3A8A)),
        useMaterial3: true,
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        );
      },
      home: const FoldersHomeScreen(),
    );
  }
}

class PhotoItem {
  final String id;
  final String title;
  final String imagePath;
  String caption;
  bool isArchived;
  List<String> platforms;
  String publishType;
  DateTime? scheduledAt;

  PhotoItem({
    required this.id,
    required this.title,
    required this.imagePath,
    this.caption = '',
    this.isArchived = false,
    this.platforms = const [],
    this.publishType = 'منشور',
    this.scheduledAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'imagePath': imagePath,
        'caption': caption,
        'isArchived': isArchived,
        'platforms': platforms,
        'publishType': publishType,
        'scheduledAt': scheduledAt?.toIso8601String(),
      };

  factory PhotoItem.fromJson(Map<String, dynamic> json) => PhotoItem(
        id: json['id'] as String,
        title: json['title'] as String,
        imagePath: json['imagePath'] as String,
        caption: json['caption'] as String? ?? '',
        isArchived: json['isArchived'] as bool? ?? false,
        platforms: List<String>.from(json['platforms'] ?? []),
        publishType: json['publishType'] as String? ?? 'منشور',
        scheduledAt: json['scheduledAt'] != null
            ? DateTime.tryParse(json['scheduledAt'] as String)
            : null,
      );
}

class MediaFolder {
  final String id;
  final String name;
  final List<PhotoItem> items;

  MediaFolder({
    required this.id,
    required this.name,
    List<PhotoItem>? items,
  }) : items = items ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory MediaFolder.fromJson(Map<String, dynamic> json) => MediaFolder(
        id: json['id'] as String,
        name: json['name'] as String,
        items: (json['items'] as List<dynamic>? ?? [])
            .map((e) => PhotoItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

class FoldersHomeScreen extends StatefulWidget {
  const FoldersHomeScreen({super.key});

  @override
  State<FoldersHomeScreen> createState() => _FoldersHomeScreenState();
}

class _FoldersHomeScreenState extends State<FoldersHomeScreen> {
  static const String _storageKey = 'social_folders_storage_v2';
  final ImagePicker _picker = ImagePicker();

  List<MediaFolder> _folders = [];
  MediaFolder? _selectedFolder;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);

    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw) as List<dynamic>;
      _folders = decoded
          .map((e) => MediaFolder.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    if (_folders.isEmpty) {
      _folders = [
        MediaFolder(id: 'f_default_1', name: 'أعمالي ومنتجاتي'),
        MediaFolder(id: 'f_default_2', name: 'عروض ومناسبات'),
      ];
      await _saveData();
    }

    setState(() {
      _selectedFolder = _folders.first;
      _isLoading = false;
    });
  }

  Future<void> _saveData() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_folders.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }

  Future<String> _persistImageFile(XFile pickedFile) async {
    final appDir = await getApplicationDocumentsDirectory();
    final savedImagesDir = Directory('${appDir.path}/saved_media');
    if (!await savedImagesDir.exists()) {
      await savedImagesDir.create(recursive: true);
    }

    final ext = pickedFile.name.contains('.')
        ? pickedFile.name.split('.').last
        : 'jpg';
    final fileName = 'img_${DateTime.now().microsecondsSinceEpoch}.$ext';
    final permanentPath = '${savedImagesDir.path}/$fileName';

    await File(pickedFile.path).copy(permanentPath);
    return permanentPath;
  }

  Future<void> _pickMultipleFromGallery() async {
    if (_selectedFolder == null) return;

    final pickedList = await _picker.pickMultiImage(imageQuality: 85);
    if (pickedList.isEmpty) return;

    for (final file in pickedList) {
      final savedPath = await _persistImageFile(file);
      _selectedFolder!.items.add(
        PhotoItem(
          id: 'p_${DateTime.now().microsecondsSinceEpoch}',
          title: file.name,
          imagePath: savedPath,
        ),
      );
    }

    await _saveData();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم حفظ ${pickedList.length} صورة في المجلد')),
    );
  }

  Future<void> _pickSingleFromGallery() async {
    if (_selectedFolder == null) return;

    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (file == null) return;

    final savedPath = await _persistImageFile(file);
    _selectedFolder!.items.add(
      PhotoItem(
        id: 'p_${DateTime.now().microsecondsSinceEpoch}',
        title: file.name,
        imagePath: savedPath,
      ),
    );

    await _saveData();
    if (!mounted) return;
    setState(() {});
  }

  void _addFolderDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إنشاء مجلد جديد'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'اكتب اسم المجلد',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              final name = controller.text.trim();
              if (name.isNotEmpty) {
                final newFolder = MediaFolder(
                  id: 'f_${DateTime.now().millisecondsSinceEpoch}',
                  name: name,
                );
                _folders.add(newFolder);
                _selectedFolder = newFolder;
                await _saveData();
                if (mounted) setState(() {});
              }
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Future<void> _deletePhotoItem(PhotoItem item) async {
    if (_selectedFolder == null) return;
    final file = File(item.imagePath);
    if (await file.exists()) {
      await file.delete();
    }
    _selectedFolder!.items.removeWhere((e) => e.id == item.id);
    await _saveData();
    if (mounted) setState(() {});
  }

  Future<void> _shareAndArchive({
    required PhotoItem item,
    required List<String> platforms,
    required String publishType,
    required DateTime scheduledDateTime,
    required String caption,
    required bool shareNow,
  }) async {
    final file = File(item.imagePath);
    if (!file.existsSync()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر العثور على ملف الصورة في الجهاز')),
      );
      return;
    }

    if (shareNow) {
      final textParts = <String>[
        if (caption.trim().isNotEmpty) caption.trim(),
        'نوع النشر: $publishType',
        'المنصات: ${platforms.join('، ')}',
      ];
      await Share.shareXFiles(
        [XFile(item.imagePath)],
        text: textParts.join('\n'),
      );
    }

    item.caption = caption.trim();
    item.platforms = platforms;
    item.publishType = publishType;
    item.scheduledAt = scheduledDateTime;
    item.isArchived = true;

    await _saveData();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          shareNow
              ? 'تمت المشاركة وحفظ الصورة في أرشيف المجلد'
              : 'تمت الجدولة وحفظ الصورة في أرشيف المجلد',
        ),
      ),
    );
  }

  Future<void> _openScheduleAndPublishSheet(PhotoItem item) async {
    final allPlatforms = ['فيسبوك', 'إنستغرام', 'واتساب'];
    final selectedPlatforms = Set<String>.from(
      item.platforms.isEmpty ? ['فيسبوك', 'إنستغرام', 'واتساب'] : item.platforms,
    );
    String publishType = item.publishType;
    DateTime scheduledDateTime =
        item.scheduledAt ?? DateTime.now().add(const Duration(hours: 2));
    final captionController = TextEditingController(text: item.caption);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> pickDateTime() async {
              final pickedDate = await showDatePicker(
                context: context,
                initialDate: scheduledDateTime,
                firstDate: DateTime.now(),
                lastDate: DateTime(2032),
              );
              if (pickedDate == null || !context.mounted) return;

              final pickedTime = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.fromDateTime(scheduledDateTime),
              );
              if (pickedTime == null) return;

              setModalState(() {
                scheduledDateTime = DateTime(
                  pickedDate.year,
                  pickedDate.month,
                  pickedDate.day,
                  pickedTime.hour,
                  pickedTime.minute,
                );
              });
            }

            final d = scheduledDateTime;
            final formatted =
                '${d.year}/${d.month}/${d.day} - ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

            return SingleChildScrollView(
              padding: EdgeInsets.only(
                top: 20,
                left: 16,
                right: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'إعداد نشر: ${item.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: captionController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'نص أو تعليق النشر (اختياري)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('اختر المنصات:'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: allPlatforms.map((platform) {
                      final isSelected = selectedPlatforms.contains(platform);
                      return FilterChip(
                        label: Text(platform),
                        selected: isSelected,
                        onSelected: (val) {
                          setModalState(() {
                            if (val) {
                              selectedPlatforms.add(platform);
                            } else if (selectedPlatforms.length > 1) {
                              selectedPlatforms.remove(platform);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text('طريقة النشر:'),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'منشور', label: Text('منشور')),
                      ButtonSegment(value: 'قصة', label: Text('قصة')),
                    ],
                    selected: {publishType},
                    onSelectionChanged: (newSelection) {
                      setModalState(() {
                        publishType = newSelection.first;
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule),
                    title: const Text('موعد وتاريخ النشر'),
                    subtitle: Text(formatted),
                    trailing: OutlinedButton(
                      onPressed: pickDateTime,
                      child: const Text('تغيير الموعد'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final platforms = selectedPlatforms.toList();
                            final caption = captionController.text;
                            Navigator.pop(context);
                            await _shareAndArchive(
                              item: item,
                              platforms: platforms,
                              publishType: publishType,
                              scheduledDateTime: scheduledDateTime,
                              caption: caption,
                              shareNow: false,
                            );
                          },
                          icon: const Icon(Icons.bookmark_add),
                          label: const Text('جدولة وأرشفة'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            final platforms = selectedPlatforms.toList();
                            final caption = captionController.text;
                            Navigator.pop(context);
                            await _shareAndArchive(
                              item: item,
                              platforms: platforms,
                              publishType: publishType,
                              scheduledDateTime: scheduledDateTime,
                              caption: caption,
                              shareNow: true,
                            );
                          },
                          icon: const Icon(Icons.share),
                          label: const Text('مشاركة الآن'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _selectedFolder == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final pendingItems =
        _selectedFolder!.items.where((e) => !e.isArchived).toList();
    final archivedItems =
        _selectedFolder!.items.where((e) => e.isArchived).toList();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: const [
              Text('مجلدات النشر والجدولة'),
              Text(
                'مصمم التطبيق /أشرف أحمد مرشد',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: [
            IconButton(
              onPressed: _addFolderDialog,
              icon: const Icon(Icons.create_new_folder),
              tooltip: 'مجلد جديد',
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.photo_library), text: 'صور المجلد'),
              Tab(icon: Icon(Icons.archive), text: 'أرشيف المجلد'),
            ],
          ),
        ),
        body: Column(
          children: [
            SizedBox(
              height: 54,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                scrollDirection: Axis.horizontal,
                itemCount: _folders.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final folder = _folders[index];
                  final selected = folder.id == _selectedFolder!.id;
                  return ChoiceChip(
                    label: Text('${folder.name} (${folder.items.length})'),
                    selected: selected,
                    onSelected: (_) {
                      setState(() {
                        _selectedFolder = folder;
                      });
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _pickMultipleFromGallery,
                      icon: const Icon(Icons.collections),
                      label: const Text('اختيار عدة صور'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickSingleFromGallery,
                      icon: const Icon(Icons.add_photo_alternate),
                      label: const Text('صورة واحدة'),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 12),
            Expanded(
              child: TabBarView(
                children: [
                  _buildItemsList(
                    items: pendingItems,
                    emptyText: 'اضغط على "اختيار عدة صور" لإضافة صور من المعرض.',
                    isArchiveTab: false,
                  ),
                  _buildItemsList(
                    items: archivedItems,
                    emptyText: 'لا توجد صور محفوظة في أرشيف هذا المجلد بعد.',
                    isArchiveTab: true,
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'مصمم التطبيق /أشرف أحمد مرشد',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemsList({
    required List<PhotoItem> items,
    required String emptyText,
    required bool isArchiveTab,
  }) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(emptyText, textAlign: TextAlign.center),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final file = File(item.imagePath);
        final dt = item.scheduledAt;
        final scheduleLabel = dt == null
            ? ''
            : '${dt.year}/${dt.month}/${dt.day} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: file.existsSync()
                  ? Image.file(
                      file,
                      width: 54,
                      height: 54,
                      fit: BoxFit.cover,
                    )
                  : const SizedBox(
                      width: 54,
                      height: 54,
                      child: Icon(Icons.broken_image),
                    ),
            ),
            title: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: isArchiveTab
                ? Text(
                    '${item.publishType} • ${item.platforms.join('، ')}\nالموعد: $scheduleLabel',
                  )
                : const Text('محفوظة محلياً وجاهزة للمشاركة أو الجدولة'),
            isThreeLine: isArchiveTab,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isArchiveTab) ...[
                  IconButton(
                    icon: const Icon(Icons.share),
                    tooltip: 'إعادة مشاركة',
                    onPressed: () => _shareAndArchive(
                      item: item,
                      platforms: item.platforms.isEmpty
                          ? ['فيسبوك', 'إنستغرام', 'واتساب']
                          : item.platforms,
                      publishType: item.publishType,
                      scheduledDateTime: item.scheduledAt ?? DateTime.now(),
                      caption: item.caption,
                      shareNow: true,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.restore),
                    tooltip: 'إعادة إلى صور المجلد',
                    onPressed: () async {
                      item.isArchived = false;
                      await _saveData();
                      if (mounted) setState(() {});
                    },
                  ),
                ] else
                  FilledButton(
                    onPressed: () => _openScheduleAndPublishSheet(item),
                    child: const Text('مشاركة / جدولة'),
                  ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  tooltip: 'حذف',
                  onPressed: () => _deletePhotoItem(item),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}