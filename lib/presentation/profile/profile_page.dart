import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/error/app_exception.dart';
import '../../domain/entities/director_organization.dart';
import '../../domain/entities/director_user.dart';
import '../auth/cubit/session_cubit.dart';
import '../dashboard/cubit/dashboard_cubit.dart';
import '../dashboard/cubit/dashboard_state.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.user,
    required this.dashboardCubit,
  });

  final DirectorUser user;
  final DashboardCubit dashboardCubit;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _isDeletingAccount = false;

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final dashboardCubit = widget.dashboardCubit;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: 52,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Color(0xFF202124),
            size: 20,
          ),
        ),
        title: Text(
          'Профиль',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: const Color(0xFF202124),
            fontWeight: FontWeight.w600,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFE5E5E5)),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          children: [
            _ProfileHeader(user: user),
            const SizedBox(height: 22),
            BlocBuilder<DashboardCubit, DashboardState>(
              bloc: dashboardCubit,
              builder: (context, state) {
                final selected = state.selectedOrganization;
                final organizations =
                    state.organizations.isEmpty
                        ? user.organizations
                        : state.organizations;
                return _OrganizationPickerRow(
                  organizationName: selected?.name ?? 'Выберите организацию',
                  organizations: organizations,
                  onSelected: dashboardCubit.selectOrganization,
                );
              },
            ),
            // const SizedBox(height: 22),
            _ProfileInfoTable(
              rows: [
                _ProfileInfoRow(label: 'Имя', value: _fallback(user.name)),
                _ProfileInfoRow(label: 'Email', value: _fallback(user.email)),
                _ProfileInfoRow(
                  label: 'Роль',
                  value:
                      user.roles.isEmpty ? 'Не указано' : user.roles.join(', '),
                ),
              ],
            ),
            const SizedBox(height: 28),
            SizedBox(
              height: 50,
              width: double.infinity,
              child: FilledButton.icon(
                onPressed:
                    _isDeletingAccount
                        ? null
                        : () async {
                          final navigator = Navigator.of(context);
                          await context.read<SessionCubit>().logout();
                          navigator.popUntil((route) => route.isFirst);
                        },
                icon: const Icon(Icons.logout_rounded, size: 22),
                label: const Text(
                  'Выйти',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE53935),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 50,
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isDeletingAccount ? null : _startAccountDeletion,
                icon:
                    _isDeletingAccount
                        ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.delete_forever_rounded, size: 22),
                label: Text(
                  _isDeletingAccount ? 'Удаляем аккаунт...' : 'Удалить аккаунт',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFE53935),
                  side: const BorderSide(color: Color(0xFFE53935)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startAccountDeletion() async {
    final firstConfirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Удалить аккаунт?'),
            content: const Text(
              'Аккаунт и связанные с ним данные будут удалены без возможности восстановления.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE53935),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Продолжить'),
              ),
            ],
          ),
    );

    if (firstConfirmed != true || !mounted) {
      return;
    }

    final finalConfirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Подтвердите удаление'),
            content: const Text(
              'Это действие удалит ваш аккаунт Leemon Boss. Для подтверждения нажмите «Удалить навсегда».',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE53935),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Удалить навсегда'),
              ),
            ],
          ),
    );

    if (finalConfirmed != true || !mounted) {
      return;
    }

    setState(() => _isDeletingAccount = true);
    try {
      await context.read<SessionCubit>().deleteAccount();
      if (!mounted) {
        return;
      }
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AppException catch (exception) {
      _showDeletionError(exception.message);
    } catch (_) {
      _showDeletionError('Не удалось удалить аккаунт. Попробуйте ещё раз.');
    } finally {
      if (mounted) {
        setState(() => _isDeletingAccount = false);
      }
    }
  }

  void _showDeletionError(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFE53935),
      ),
    );
  }
}

class _OrganizationPickerRow extends StatelessWidget {
  const _OrganizationPickerRow({
    required this.organizationName,
    required this.organizations,
    required this.onSelected,
  });

  final String organizationName;
  final List<DirectorOrganization> organizations;
  final ValueChanged<DirectorOrganization> onSelected;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap:
          organizations.isEmpty
              ? null
              : () => _showOrganizations(context, organizations),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: Color(0xFFE5E5E5)),
            bottom: BorderSide(color: Color(0xFFE5E5E5)),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 38,
              child: Text(
                'Организация',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: const Color(0xFF202124),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Expanded(
              flex: 62,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(
                    child: Text(
                      organizationName,
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: const Color(0xFF202124),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 22,
                    color: Color(0xFF202124),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showOrganizations(
    BuildContext context,
    List<DirectorOrganization> organizations,
  ) async {
    final selected = await showModalBottomSheet<DirectorOrganization>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Выберите организацию',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: organizations.length,
                    separatorBuilder:
                        (_, __) =>
                            const Divider(height: 1, color: Color(0xFFE5E5E5)),
                    itemBuilder: (context, index) {
                      final organization = organizations[index];
                      return ListTile(
                        title: Text(organization.name),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).pop(organization),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selected != null) {
      onSelected(selected);
    }
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.user});

  final DirectorUser user;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 62,
          height: 62,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF1E88E5), width: 2),
          ),
          child: Text(
            user.initials.isEmpty ? 'D' : user.initials,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: const Color(0xFF1E88E5),
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _fallback(user.name),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: const Color(0xFF202124),
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                _fallback(user.email),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF66766D),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileInfoTable extends StatelessWidget {
  const _ProfileInfoTable({required this.rows});

  final List<_ProfileInfoRow> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Divider(height: 1, color: Color(0xFFE5E5E5)),
        for (final row in rows) _ProfileTableRow(row: row),
      ],
    );
  }
}

class _ProfileTableRow extends StatelessWidget {
  const _ProfileTableRow({required this.row});

  final _ProfileInfoRow row;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      height: 1.1,
    );

    return Container(
      constraints: const BoxConstraints(minHeight: 54),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE5E5E5))),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 38,
            child: Text(
              row.label,
              style: style?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(
            flex: 62,
            child: Text(
              row.value,
              textAlign: TextAlign.right,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: style?.copyWith(fontWeight: FontWeight.w400),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileInfoRow {
  const _ProfileInfoRow({required this.label, required this.value});

  final String label;
  final String value;
}

String _fallback(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? 'Не указано' : trimmed;
}
