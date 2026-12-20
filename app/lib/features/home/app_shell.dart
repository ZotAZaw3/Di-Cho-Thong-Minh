import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_theme.dart';
import '../../shared/widgets/app_components.dart';
import '../admin/admin_screen.dart';
import '../auth/state/auth_provider.dart';
import '../fridge/fridge_screen.dart';
import '../grocery/state/grocery_provider.dart';
import '../group/group_screen.dart';
import '../group/invitations_screen.dart';
import '../group/state/group_provider.dart';
import '../meals/meals_screen.dart';
import '../more/account_screen.dart';
import '../more/foods_screen.dart';
import '../more/notifications_screen.dart';
import '../more/stats_screen.dart';
import '../recipes/recipes_screen.dart';
import '../shopping/shopping_screen.dart';
import 'today_screen.dart';

enum AppSection {
  today('Hôm nay', Icons.space_dashboard_outlined, Icons.space_dashboard_rounded),
  fridge('Tủ lạnh', Icons.kitchen_outlined, Icons.kitchen_rounded),
  shopping('Đi chợ', Icons.shopping_basket_outlined, Icons.shopping_basket_rounded),
  meals('Bữa ăn', Icons.calendar_month_outlined, Icons.calendar_month_rounded),
  recipes('Công thức', Icons.menu_book_outlined, Icons.menu_book_rounded),
  suggestions('Gợi ý món', Icons.auto_awesome_outlined, Icons.auto_awesome),
  foods('Thực phẩm', Icons.category_outlined, Icons.category_rounded),
  stats('Thống kê', Icons.bar_chart_outlined, Icons.bar_chart_rounded),
  group('Nhóm gia đình', Icons.groups_2_outlined, Icons.groups_2_rounded),
  invitations('Lời mời', Icons.mail_outline_rounded, Icons.mail_rounded),
  account('Tài khoản', Icons.account_circle_outlined, Icons.account_circle),
  admin('Quản trị', Icons.admin_panel_settings_outlined,
      Icons.admin_panel_settings);

  const AppSection(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// Mục nằm trên thanh dưới của điện thoại (còn lại vào "Thêm").
  bool get onPhoneBar => index <= AppSection.meals.index;

  Widget build() => switch (this) {
        AppSection.today => const TodayScreen(),
        AppSection.fridge => const FridgeScreen(),
        AppSection.shopping => const ShoppingScreen(),
        AppSection.meals => const MealsScreen(),
        AppSection.recipes => const RecipesScreen(),
        AppSection.suggestions => const SuggestionsScreen(),
        AppSection.foods => const FoodsScreen(),
        AppSection.stats => const StatsScreen(),
        AppSection.group => const GroupScreen(),
        AppSection.invitations => const InvitationsScreen(),
        AppSection.account => const AccountScreen(),
        AppSection.admin => const AdminScreen(),
      };
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  /// Chuyển sang một mục: đổi tab nếu có trên thanh, không thì mở trang mới (điện thoại).
  static void go(BuildContext context, AppSection section) =>
      context.findAncestorStateOfType<_AppShellState>()?._go(section);

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppSection _section = AppSection.today;
  bool _showMore = false;

  /// Vào một nhóm thì tải dữ liệu. Đổi nhóm luôn đi qua màn chọn nhóm nên shell được tạo lại.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<GroceryProvider>().loadAll();
      context.read<GroupProvider>()
        ..load()
        ..loadInvitations();
    });
  }

  void _go(AppSection section) {
    if (isWide(context) || section.onPhoneBar) {
      setState(() {
        _section = section;
        _showMore = false;
      });
    } else {
      _push(section);
    }
  }

  void _push(AppSection section) {
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        // Tiêu đề đã nằm trong nội dung trang, thanh trên chỉ giữ nút quay lại.
        appBar: AppBar(backgroundColor: AppColors.canvas),
        body: section.build(),
      ),
    ));
  }

  List<AppSection> _sections(AuthProvider auth) => AppSection.values
      .where((s) => s != AppSection.admin || auth.isSystemAdmin)
      .toList();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return isWide(context) ? _desktop(auth) : _phone(auth);
  }

  /// Số lời mời đang chờ trả lời, hiện cạnh mục Lời mời.
  int _badge(AppSection section) => section == AppSection.invitations
      ? context.watch<GroupProvider>().invitations.length
      : 0;

  Widget _bell() {
    final unread = context.watch<GroceryProvider>().unreadNotifications;
    return IconButton(
      tooltip: 'Thông báo',
      onPressed: () async {
        await Navigator.of(context).push<void>(MaterialPageRoute<void>(
            builder: (_) => const NotificationsScreen()));
        if (mounted) context.read<GroceryProvider>().loadNotifications();
      },
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text('$unread'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }

  // ---------------- Máy tính: thanh bên trái ----------------

  Widget _desktop(AuthProvider auth) {
    final sections = _sections(auth);
    final extended = MediaQuery.sizeOf(context).width >= 1200;
    return Scaffold(
      body: Row(children: [
        Container(
          width: extended ? 248 : 84,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(right: BorderSide(color: AppColors.border)),
          ),
          child: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                child: Row(
                  mainAxisAlignment: extended
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    const BrandMark(compact: true),
                    if (extended) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Đi chợ thông minh',
                                style: TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 15)),
                            Text((auth.group['name'] ?? '').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: AppColors.muted, fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                child: extended
                    ? OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(44)),
                        onPressed: auth.exitGroup,
                        icon: const Icon(Icons.swap_horiz_rounded),
                        label: const Text('Đổi nhóm gia đình'),
                      )
                    : IconButton(
                        tooltip: 'Đổi nhóm gia đình',
                        onPressed: auth.exitGroup,
                        icon: const Icon(Icons.swap_horiz_rounded),
                      ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  children: [
                    for (final s in sections) ...[
                      if (s == AppSection.recipes || s == AppSection.group)
                        const Divider(height: 20),
                      _RailItem(
                        section: s,
                        selected: s == _section,
                        extended: extended,
                        badge: _badge(s),
                        onTap: () => setState(() => _section = s),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  mainAxisAlignment: extended
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    if (extended) ...[
                      PersonAvatar(name: auth.displayName, size: 36),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(auth.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ],
                    _bell(),
                    if (extended)
                      IconButton(
                        tooltip: 'Đăng xuất',
                        onPressed: auth.logout,
                        icon: const Icon(Icons.logout_rounded),
                      ),
                  ],
                ),
              ),
            ]),
          ),
        ),
        Expanded(
          child: KeyedSubtree(
            key: ValueKey(_section),
            child: _section.build(),
          ),
        ),
      ]),
    );
  }

  // ---------------- Điện thoại: thanh dưới ----------------

  Widget _phone(AuthProvider auth) {
    final bar = AppSection.values.where((s) => s.onPhoneBar).toList();
    final current = _section.onPhoneBar ? _section : AppSection.today;
    final index = _showMore ? bar.length : bar.indexOf(current);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        titleSpacing: 16,
        title: Row(children: [
          const BrandMark(compact: true),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Đi chợ thông minh',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text((auth.group['name'] ?? '').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ],
            ),
          ),
        ]),
        actions: [
          IconButton(
            tooltip: 'Đổi nhóm gia đình',
            onPressed: auth.exitGroup,
            icon: const Icon(Icons.swap_horiz_rounded),
          ),
          _bell(),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _push(AppSection.account),
              child: PersonAvatar(name: auth.displayName, size: 34),
            ),
          ),
        ],
      ),
      body: _showMore
          ? _MoreMenu(
              sections: _sections(auth),
              onOpen: _push,
              invitations: _badge(AppSection.invitations))
          : KeyedSubtree(key: ValueKey(current), child: current.build()),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() {
          _showMore = i == bar.length;
          if (!_showMore) _section = bar[i];
        }),
        destinations: [
          for (final s in bar)
            NavigationDestination(
                icon: Icon(s.icon),
                selectedIcon: Icon(s.selectedIcon),
                label: s.label),
          NavigationDestination(
              icon: CountBadge(_badge(AppSection.invitations),
                  child: const Icon(Icons.grid_view_outlined)),
              selectedIcon: const Icon(Icons.grid_view_rounded),
              label: 'Thêm'),
        ],
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.section,
    required this.selected,
    required this.extended,
    required this.onTap,
    this.badge = 0,
  });

  final AppSection section;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.green : AppColors.ink;
    final item = Material(
      color: selected ? AppColors.greenLight : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal: extended ? 12 : 0, vertical: 11),
          child: Row(
            mainAxisAlignment:
                extended ? MainAxisAlignment.start : MainAxisAlignment.center,
            children: [
              CountBadge(badge,
                  child: Icon(selected ? section.selectedIcon : section.icon,
                      color: color)),
              if (extended) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(section.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: color,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: extended ? item : Tooltip(message: section.label, child: item),
    );
  }
}

class _MoreMenu extends StatelessWidget {
  const _MoreMenu(
      {required this.sections, required this.onOpen, required this.invitations});

  final List<AppSection> sections;
  final ValueChanged<AppSection> onOpen;
  final int invitations;

  static const _hints = {
    AppSection.recipes: 'Sổ công thức của nhà, món yêu thích',
    AppSection.suggestions: 'Món nấu được từ đồ đang có',
    AppSection.foods: 'Danh mục thực phẩm theo loại',
    AppSection.stats: 'Đã mua, dùng, bỏ đi những gì',
    AppSection.group: 'Thành viên, mời người nhà',
    AppSection.invitations: 'Lời mời vào nhóm gia đình khác',
    AppSection.account: 'Hồ sơ, mật khẩu, đăng xuất',
    AppSection.admin: 'Người dùng, danh mục, đơn vị, nhật ký',
  };

  @override
  Widget build(BuildContext context) => PageBody(children: [
        ResponsiveGrid(minItemWidth: 160, spacing: 10, children: [
          for (final s in sections.where((s) => !s.onPhoneBar))
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => onOpen(s),
                child: Container(
                  height: 124,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CountBadge(s == AppSection.invitations ? invitations : 0,
                          child:
                              Icon(s.icon, color: AppColors.green, size: 28)),
                      const Spacer(),
                      Text(s.label,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(_hints[s] ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.muted, fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ),
        ]),
      ]);
}
