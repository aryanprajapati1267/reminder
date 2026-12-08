import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/history_item.dart';
import '../services/history_service.dart';
import '../theme/app_theme.dart';
import 'home.dart';

class HistoryScreen extends StatefulWidget {
  final VoidCallback? onAddAgain;
  const HistoryScreen({super.key, this.onAddAgain});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _selectedFilter = 'All'; // 'All', 'Completed', 'Missed'

  HistoryService _watchHistoryService() {
    try {
      return Provider.of<HistoryService>(context, listen: true);
    } catch (_) {
      return HistoryService.instance;
    }
  }

  HistoryService _getHistoryService() {
    try {
      return Provider.of<HistoryService>(context, listen: false);
    } catch (_) {
      return HistoryService.instance;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDarkMode;
    final historyService = _watchHistoryService();
    final allItems = historyService.items;

    // Filter items
    final filteredItems = allItems.where((item) {
      if (_selectedFilter == 'Completed') return item.isCompleted;
      if (_selectedFilter == 'Missed') return item.isMissed;
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context, colors, allItems.isNotEmpty),
            _buildFilterChips(colors),
            Expanded(
              child: RefreshIndicator(
                color: colors.primary,
                backgroundColor: colors.surface,
                onRefresh: () async {
                  await HomeScreen.refreshHistoryMissed();
                },
                child: filteredItems.isEmpty
                    ? _buildEmptyState(colors)
                    : _buildGroupedList(filteredItems, colors, isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, AppColors colors, bool hasItems) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          bottom: BorderSide(color: colors.border, width: 1),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colors.primarySoft,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                ),
                child: Icon(
                  Icons.history_rounded,
                  color: colors.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Activity",
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    "History",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (hasItems)
            TextButton(
              onPressed: () => _showClearConfirmDialog(),
              style: TextButton.styleFrom(
                foregroundColor: colors.danger,
                textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
              child: const Text("Clear"),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterChips(AppColors colors) {
    final filters = ['All', 'Completed', 'Missed'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: filters.map((f) {
          final isSelected = _selectedFilter == f;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(f),
              selected: isSelected,
              onSelected: (val) {
                if (val) setState(() => _selectedFilter = f);
              },
              backgroundColor: colors.surface,
              selectedColor: colors.primarySoft,
              labelStyle: TextStyle(
                color: isSelected ? colors.primary : colors.textSecondary,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                fontSize: 13,
              ),
              side: BorderSide(
                color: isSelected ? colors.primary : colors.border,
                width: isSelected ? 1.5 : 1,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              showCheckmark: false,
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildEmptyState(AppColors colors) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.18),
        Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: colors.surfaceAlt,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.history_toggle_off_rounded,
                  size: 42,
                  color: colors.textHint,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                "No history yet",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 36),
                child: Text(
                  "Completed and missed reminders will appear here.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: colors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGroupedList(List<HistoryItem> items, AppColors colors, bool isDark) {
    // Group by date
    final Map<String, List<HistoryItem>> grouped = {};
    for (final item in items) {
      final dt = _getItemDateTime(item);
      final key = _formatDateHeader(dt);
      grouped.putIfAbsent(key, () => []).add(item);
    }

    final sectionKeys = grouped.keys.toList();

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 80),
      itemCount: sectionKeys.length,
      itemBuilder: (context, sectionIndex) {
        final dateKey = sectionKeys[sectionIndex];
        final sectionItems = grouped[dateKey]!;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 8),
              child: Text(
                dateKey,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: colors.textSecondary,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            ...sectionItems.map((item) => _buildHistoryCard(item, colors, isDark)),
          ],
        );
      },
    );
  }

  Widget _buildHistoryCard(HistoryItem item, AppColors colors, bool isDark) {
    final isCompleted = item.isCompleted;

    // Accent strip color: Completed = success, Missed = danger
    final accent = isCompleted
        ? colors.success
        : colors.danger;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
        boxShadow: isDark
            ? []
            : [
                BoxShadow(
                  color: colors.shadow,
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            // Left Accent Strip
            Container(
              width: 5,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
              ),
            ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top row: Title and Status Badge
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: isCompleted ? colors.textSecondary : colors.textPrimary,
                              decoration: isCompleted ? TextDecoration.lineThrough : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _buildStatusBadge(item, colors),
                      ],
                    ),

                    if (item.description.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        item.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],

                    const SizedBox(height: 8),

                    // Chips row: Priority, Category, Repeat
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildChip(item.priority, colors),
                        _buildChip(item.category, colors),
                        if (item.repeat.isNotEmpty && item.repeat.toLowerCase() != 'none')
                          Text(
                            "Repeat: ${item.repeat}",
                            style: TextStyle(
                              color: colors.textHint,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 10),

                    // Time Row & Trailing Menu
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: _buildTimeLine(item, colors),
                        ),
                        PopupMenuButton<String>(
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: 18,
                            color: colors.textSecondary,
                          ),
                          color: colors.surface,
                          surfaceTintColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: colors.border),
                          ),
                          onSelected: (val) {
                            if (val == 'delete') {
                              _getHistoryService().deleteItem(item.reminderId);
                            } else if (val == 'add_again') {
                              _addAgain(item);
                            }
                          },
                          itemBuilder: (ctx) => [
                            PopupMenuItem(
                              value: 'add_again',
                              child: Row(
                                children: [
                                  Icon(Icons.replay_rounded, size: 18, color: colors.primary),
                                  const SizedBox(width: 10),
                                  Text('Add again', style: TextStyle(color: colors.textPrimary)),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(Icons.delete_outline_rounded, size: 18, color: colors.danger),
                                  const SizedBox(width: 10),
                                  Text('Delete from history', style: TextStyle(color: colors.danger)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(HistoryItem item, AppColors colors) {
    final isCompleted = item.isCompleted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isCompleted ? colors.successSoft : colors.dangerSoft,
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isCompleted ? Icons.check_circle_rounded : Icons.alarm_off_rounded,
            size: 12,
            color: isCompleted ? colors.success : colors.danger,
          ),
          const SizedBox(width: 4),
          Text(
            isCompleted ? "Completed" : "Missed",
            style: TextStyle(
              fontSize: 11,
              color: isCompleted ? colors.success : colors.danger,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChip(String text, AppColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.chipBg,
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          color: colors.chipText,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildTimeLine(HistoryItem item, AppColors colors) {
    final dueFormatted = _formatTimeDisplay(item.scheduledAt);
    final compFormatted = item.completedAt != null ? _formatTimeDisplay(item.completedAt!) : null;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.access_time_rounded,
          size: 13,
          color: colors.textHint,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            compFormatted != null
                ? "Due $dueFormatted • Completed $compFormatted"
                : "Due $dueFormatted",
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  void _addAgain(HistoryItem item) {
    HomeScreen.openAddReminderWithPrefilled(
      context,
      title: item.title,
      description: item.description,
      category: item.category,
      priority: item.priority,
      repeat: item.repeat,
    );
  }

  Future<void> _showClearConfirmDialog() async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          "Clear all history?",
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        content: Text(
          "This will remove all completed and missed reminders from history.",
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: 14,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text("Cancel", style: TextStyle(color: colors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.danger,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text("Clear"),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (confirmed == true) {
      await _getHistoryService().clearAll();
    }
  }

  DateTime _getItemDateTime(HistoryItem item) {
    final str = item.completedAt ?? item.scheduledAt;
    try {
      return DateTime.parse(str);
    } catch (_) {
      return DateTime.now();
    }
  }

  String _formatDateHeader(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final checkDate = DateTime(dt.year, dt.month, dt.day);

    if (checkDate == today) return "Today";
    if (checkDate == yesterday) return "Yesterday";
    return DateFormat('EEE, d MMM').format(dt);
  }

  String _formatTimeDisplay(String isoOrTime) {
    try {
      final dt = DateTime.parse(isoOrTime);
      final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'PM' : 'AM';
      return '$hour:$minute $period';
    } catch (_) {
      return isoOrTime;
    }
  }
}
