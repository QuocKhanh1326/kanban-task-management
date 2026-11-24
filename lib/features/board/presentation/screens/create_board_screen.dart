import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_typography.dart';
import '../bloc/board_bloc.dart';
import '../bloc/board_event.dart';
import '../../domain/entities/board.dart';

// Màn hình tạo và chỉnh sửa bảng Kanban
class CreateBoardScreen extends StatefulWidget {
  const CreateBoardScreen({super.key, this.board});

  final Board? board;

  @override
  State<CreateBoardScreen> createState() => _CreateBoardScreenState();
}

class _CreateBoardScreenState extends State<CreateBoardScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  String _selectedColor = '#6366F1';
  bool _isPrivate = false;

  final List<Map<String, dynamic>> _themePresets = [
    {
      'name': 'Electric',
      'hex': '#6366F1',
      'colors': [const Color(0xFF4F46E5), const Color(0xFF312E81)],
    },
    {
      'name': 'Cosmic',
      'hex': '#A855F7',
      'colors': [const Color(0xFF9333EA), const Color(0xFF581C87)],
    },
    {
      'name': 'Emerald',
      'hex': '#10B981',
      'colors': [const Color(0xFF059669), const Color(0xFF134E4A)],
    },
    {
      'name': 'Sunset',
      'hex': '#F59E0B',
      'colors': [const Color(0xFFD97706), const Color(0xFF881337)],
    },
    {
      'name': 'Cyber',
      'hex': '#3B82F6',
      'colors': [const Color(0xFF2563EB), const Color(0xFF164E63)],
    },
    {
      'name': 'Slate',
      'hex': '#64748B',
      'colors': [const Color(0xFF475569), const Color(0xFF0F172A)],
    },
  ];

  @override
  void initState() {
    super.initState();
    final board = widget.board;
    if (board == null) return;
    _titleController.text = board.title;
    _descriptionController.text = board.description ?? '';
    _selectedColor = board.backgroundColor;
    _isPrivate = board.isPrivate;
    if (_themePresets.any((preset) => preset['hex'] == _selectedColor)) return;
    final rgb = int.tryParse(_selectedColor.replaceFirst('#', ''), radix: 16);
    if (rgb != null && rgb >= 0 && rgb <= 0xFFFFFF) {
      final color = Color(0xFF000000 | rgb);
      _themePresets.insert(0, {
        'name': 'Màu hiện tại',
        'hex': _selectedColor,
        'colors': [color, color],
      });
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _onSubmit() {
    if (_formKey.currentState?.validate() != true) return;
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    final board = widget.board;
    context.read<BoardBloc>().add(
      board == null
          ? BoardCreateSubmitted(
              title: title,
              description: description.isEmpty ? null : description,
              backgroundColor: _selectedColor,
              isPrivate: _isPrivate,
            )
          : BoardUpdateSubmitted(
              board.copyWith(
                title: title,
                description: description,
                clearDescription: description.isEmpty,
                backgroundColor: _selectedColor,
                isPrivate: _isPrivate,
              ),
            ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.board != null;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new,
            size: 18,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          onPressed: () => Navigator.pop(context),
          tooltip: 'Quay lại',
        ),
        title: Text(
          editing ? 'Chỉnh sửa bảng' : 'Tạo bảng mới',
          style: AppTypography.h2.copyWith(fontSize: 16),
        ),
        actions: editing
            ? null
            : [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Center(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        foregroundColor: Theme.of(context)
                            .colorScheme
                            .onPrimary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        minimumSize: const Size(64, 34),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(17),
                        ),
                        elevation: 0,
                      ),
                      onPressed: _onSubmit,
                      child: const Text(
                        'Tạo',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
        shape: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 1,
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Ô nhập tiêu đề bảng
              Text(
                'TÊN BẢNG',
                style: AppTypography.label.copyWith(
                  fontSize: 11,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _titleController,
                autofocus: !editing,
                textInputAction: TextInputAction.next,
                style: AppTypography.bodyMedium,
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Vui lòng nhập tên bảng.';
                  }
                  return null;
                },
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  hintText: 'Ví dụ: Kế hoạch phát triển Q4',
                  hintStyle: AppTypography.bodyMedium.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  prefixIcon: Icon(
                    Icons.dashboard_outlined,
                    size: 20,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      width: 1,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      width: 1,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Ô nhập mô tả bảng
              Text(
                'MÔ TẢ (TÙY CHỌN)',
                style: AppTypography.label.copyWith(
                  fontSize: 11,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                style: AppTypography.bodyMedium,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  hintText: 'Nhập mô tả ngắn gọn về dự án này...',
                  hintStyle: AppTypography.bodyMedium.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      width: 1,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      width: 1,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 3. Theme Presets & Gradient Cover
              Text(
                'MÀU NỀN & BÌA CHỦ ĐẠO',
                style: AppTypography.label.copyWith(
                  fontSize: 11,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 58,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _themePresets.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final preset = _themePresets[index];
                    final name = preset['name'] as String;
                    final hex = preset['hex'] as String;
                    final colors = preset['colors'] as List<Color>;
                    final isSelected = _selectedColor == hex;

                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedColor = hex;
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 82,
                        height: 56,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: colors,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? Colors.white
                                : Colors.transparent,
                            width: 2,
                          ),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: colors[0].withValues(alpha: 0.5),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        padding: const EdgeInsets.all(8),
                        alignment: Alignment.bottomCenter,
                        child: Text(
                          name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            shadows: [
                              Shadow(color: Colors.black54, blurRadius: 4),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),

              // Quyền riêng tư và truy cập
              Text(
                'QUYỀN TRUY CẬP',
                style: AppTypography.label.copyWith(
                  fontSize: 11,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _isPrivate = true),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _isPrivate
                              ? Theme.of(context).colorScheme.primary
                                    .withValues(alpha: 0.2)
                              : Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isPrivate
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.outlineVariant,
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.lock_outline_rounded,
                                  size: 16,
                                  color: _isPrivate
                                      ? Theme.of(context).colorScheme.secondary
                                      : Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  editing ? 'Riêng tư' : 'Chỉ riêng tôi',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _isPrivate
                                        ? Theme.of(context)
                                              .colorScheme
                                              .secondary
                                        : Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              editing
                                  ? 'Chủ bảng và người được mời'
                                  : 'Chỉ bạn mới có quyền xem',
                              style: TextStyle(
                                fontSize: 10,
                                color: _isPrivate
                                    ? Theme.of(context).colorScheme.secondary
                                          .withValues(alpha: 0.8)
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _isPrivate = false),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: !_isPrivate
                              ? Theme.of(context).colorScheme.primary
                                    .withValues(alpha: 0.2)
                              : Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: !_isPrivate
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.outlineVariant,
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.people_outline_rounded,
                                  size: 16,
                                  color: !_isPrivate
                                      ? Theme.of(context).colorScheme.secondary
                                      : Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Không gian nhóm',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: !_isPrivate
                                        ? Theme.of(context)
                                              .colorScheme
                                              .secondary
                                        : Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              editing
                                  ? 'Thành viên của bảng'
                                  : 'Tất cả thành viên trong nhóm',
                              style: TextStyle(
                                fontSize: 10,
                                color: !_isPrivate
                                    ? Theme.of(context).colorScheme.secondary
                                          .withValues(alpha: 0.8)
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),

              // Nút lưu bảng ở cuối biểu mẫu
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  onPressed: _onSubmit,
                  child: Text(
                    editing ? 'Cập nhật bảng' : 'Tạo bảng',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}
