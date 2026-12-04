import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pqc_kybe/screens/entropy_forge_screen.dart';
import 'package:pqc_kybe/screens/stealth_vault_screen.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/m3_theme.dart';
import 'package:pqc_kybe/theme/theme_controller.dart';
import 'package:pqc_kybe/widgets/pqc_kybe_logo.dart';
import 'package:pqc_kybe/widgets/unlock_keystore_dialog.dart';

class HomeScreen extends StatefulWidget {
  final IdentityState identityState;
  final LocaleState localeState;
  final ThemeController? themeController;

  const HomeScreen({
    super.key,
    required this.identityState,
    required this.localeState,
    this.themeController,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentNavIndex = 0;
  final GlobalKey _stackKey = GlobalKey();

  Widget _buildScreens() {
    return KeyedSubtree(
      key: _stackKey,
      child: IndexedStack(
        index: _currentNavIndex,
        children: [
          EntropyForgeScreen(
            key: const PageStorageKey('screen_entropy_forge'),
            identityState: widget.identityState,
            localeState: widget.localeState,
          ),
          StealthVaultScreen(
            key: const PageStorageKey('screen_stealth_vault'),
            identityState: widget.identityState,
            localeState: widget.localeState,
          ),
        ],
      ),
    );
  }

  void _showFingerprintDetails(BuildContext context) {
    if (!widget.identityState.hasIdentity) return;
    final l10n = widget.localeState;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colorScheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        actionsPadding: const EdgeInsets.all(20),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(Icons.fingerprint_rounded, color: colorScheme.onPrimaryContainer, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.activeEnclaveSpec,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n.hardwareMemorySealed,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.keystoreLocation,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
                ),
                child: SelectableText(
                  widget.identityState.keystorePath ?? l10n.ramSessionOnly,
                  style: M3Theme.mono(
                    context,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.fullFingerprintLabel,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
                ),
                child: SelectableText(
                  widget.identityState.fullFingerprint,
                  style: M3Theme.mono(
                    context,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.hybridPkLabel,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
                ),
                child: SelectableText(
                  '0x${IdentityState.bytesToHex(widget.identityState.publicKeyBytes!.sublist(0, 32))}... (${widget.identityState.publicKeyBytes!.length} B)',
                  style: M3Theme.mono(
                    context,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: colorScheme.secondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () {
              widget.identityState.lockIdentity();
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.identityLockedToast)),
              );
            },
            icon: const Icon(Icons.lock_rounded, size: 16),
            label: Text(l10n.locked),
            style: OutlinedButton.styleFrom(
              foregroundColor: colorScheme.error,
              side: BorderSide(color: colorScheme.error.withValues(alpha: 0.5)),
            ),
          ),
          FilledButton.tonalIcon(
            onPressed: () {
              Clipboard.setData(ClipboardData(
                text: IdentityState.bytesToHex(widget.identityState.publicKeyBytes!),
              ));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.pkCopiedToast)),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: Text(l10n.copy1600bPk),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final listenables = <Listenable>[widget.identityState, widget.localeState];
    if (widget.themeController != null) {
      listenables.add(widget.themeController!);
    }

    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final l10n = widget.localeState;
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 840;

            if (isDesktop) {
              return Scaffold(
                backgroundColor: colorScheme.surface,
                body: Row(
                  children: [
                    // M3 NavigationRail
                    _buildNavigationRail(context, l10n, colorScheme),
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                    // Main Content Area with Adaptive Top App Bar
                    Expanded(
                      child: Column(
                        children: [
                          _buildDesktopAppBar(context, l10n, colorScheme),
                          Expanded(
                            child: _buildScreens(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }

            // Compact / Mobile Layout (< 840px)
            return Scaffold(
              backgroundColor: colorScheme.surface,
              appBar: _buildMobileAppBar(context, l10n, colorScheme),
              body: _buildScreens(),
              bottomNavigationBar: NavigationBar(
                selectedIndex: _currentNavIndex,
                onDestinationSelected: (idx) => setState(() => _currentNavIndex = idx),
                destinations: [
                  NavigationDestination(
                    icon: const Icon(Icons.grain_outlined),
                    selectedIcon: const Icon(Icons.grain_rounded),
                    label: l10n.tabEntropy,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.security_outlined),
                    selectedIcon: const Icon(Icons.security_rounded),
                    label: l10n.tabVault,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  static const double _desktopRailWidth = 136.0;

  Widget _buildNavigationRail(
    BuildContext context,
    LocaleState l10n,
    ColorScheme colorScheme,
  ) {
    return SizedBox(
      width: _desktopRailWidth,
      child: NavigationRail(
        minWidth: _desktopRailWidth,
        backgroundColor: colorScheme.surfaceContainerLow,
        selectedIndex: _currentNavIndex,
        onDestinationSelected: (idx) => setState(() => _currentNavIndex = idx),
        labelType: NavigationRailLabelType.all,
        groupAlignment: -0.85,
        leading: Column(
          children: [
            const SizedBox(height: 12),
            const PqcKybeLogo(size: 46),
            const SizedBox(height: 8),
            Text(
              'PQC',
              style: TextStyle(
                color: colorScheme.primary,
                fontWeight: FontWeight.w900,
                fontSize: 12,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
        destinations: [
          NavigationRailDestination(
            icon: const Icon(Icons.grain_outlined),
            selectedIcon: const Icon(Icons.grain_rounded),
            label: SizedBox(
              width: _desktopRailWidth - 16,
              child: Text(
                l10n.tabEntropy,
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
            ),
          ),
          NavigationRailDestination(
            icon: const Icon(Icons.security_outlined),
            selectedIcon: const Icon(Icons.security_rounded),
            label: SizedBox(
              width: _desktopRailWidth - 16,
              child: Text(
                l10n.tabVault,
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
            ),
          ),
        ],
        trailing: Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // Theme Mode Toggle
              if (widget.themeController != null)
                IconButton(
                  tooltip: '${l10n.themeModeSection}: ${_themeModeLabel(l10n, widget.themeController!.themeMode)}',
                  icon: Icon(_getThemeIcon(widget.themeController!.themeMode)),
                  onPressed: () => widget.themeController!.cycleThemeMode(),
                ),
              // Seed Color Picker Popup
              if (widget.themeController != null)
                _buildSeedColorButton(context, l10n, colorScheme),
              const SizedBox(height: 4),
              // Language Toggle Pill
              _buildRailLanguageToggle(l10n, colorScheme),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getThemeIcon(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return Icons.brightness_auto_rounded;
      case ThemeMode.light:
        return Icons.light_mode_rounded;
      case ThemeMode.dark:
        return Icons.dark_mode_rounded;
    }
  }

  String _themeModeLabel(LocaleState l10n, ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return l10n.themeModeSystem;
      case ThemeMode.light:
        return l10n.themeModeLight;
      case ThemeMode.dark:
        return l10n.themeModeDark;
    }
  }

  PopupMenuItem<Object> _buildThemeModeMenuItem(
    ThemeMode mode,
    ThemeController controller,
    LocaleState l10n,
    ColorScheme colorScheme,
  ) {
    final isSelected = controller.themeMode == mode;
    return PopupMenuItem<Object>(
      value: mode,
      child: Row(
        children: [
          Icon(
            _getThemeIcon(mode),
            size: 18,
            color: isSelected ? colorScheme.primary : colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Text(
            _themeModeLabel(l10n, mode),
            style: TextStyle(
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? colorScheme.primary : null,
            ),
          ),
          if (isSelected) ...[
            const Spacer(),
            Icon(Icons.check_rounded, size: 16, color: colorScheme.primary),
          ],
        ],
      ),
    );
  }

  PopupMenuItem<T> _buildSeedColorMenuItem<T extends Object>(
    SeedColorPreset preset,
    ThemeController controller,
    LocaleState l10n,
    ColorScheme colorScheme,
  ) {
    final isSelected = controller.currentSeed == preset;
    return PopupMenuItem<T>(
      value: preset as T,
      child: Row(
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: preset.color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            preset.label(l10n.isZh),
            style: TextStyle(
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? colorScheme.primary : null,
            ),
          ),
          if (isSelected) ...[
            const Spacer(),
            Icon(Icons.check_rounded, size: 16, color: colorScheme.primary),
          ],
        ],
      ),
    );
  }

  Widget _buildSeedColorButton(
    BuildContext context,
    LocaleState l10n,
    ColorScheme colorScheme,
  ) {
    final controller = widget.themeController!;
    return PopupMenuButton<SeedColorPreset>(
      tooltip: l10n.themeColorSection,
      icon: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: controller.seedColor,
          shape: BoxShape.circle,
          border: Border.all(color: colorScheme.onSurface.withValues(alpha: 0.3), width: 1.5),
        ),
      ),
      onSelected: (preset) => controller.setSeedPreset(preset),
      itemBuilder: (ctx) => SeedColorPreset.values
          .map((preset) => _buildSeedColorMenuItem<SeedColorPreset>(
                preset,
                controller,
                l10n,
                colorScheme,
              ))
          .toList(),
    );
  }

  Widget _buildMobileAppearanceButton(
    BuildContext context,
    LocaleState l10n,
    ColorScheme colorScheme,
  ) {
    final controller = widget.themeController!;
    return PopupMenuButton<Object>(
      tooltip: l10n.appearanceSettings,
      padding: EdgeInsets.zero,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(_getThemeIcon(controller.themeMode)),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: controller.seedColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: colorScheme.surface,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
      onSelected: (value) {
        if (value is ThemeMode) {
          controller.setThemeMode(value);
        } else if (value is SeedColorPreset) {
          controller.setSeedPreset(value);
        }
      },
      itemBuilder: (ctx) => <PopupMenuEntry<Object>>[
        for (final mode in ThemeMode.values)
          _buildThemeModeMenuItem(mode, controller, l10n, colorScheme),
        const PopupMenuDivider(),
        for (final preset in SeedColorPreset.values)
          _buildSeedColorMenuItem<Object>(preset, controller, l10n, colorScheme),
      ],
    );
  }

  Widget _buildRailLanguageToggle(LocaleState l10n, ColorScheme colorScheme) {
    final isZh = l10n.isZh;
    return InkWell(
      onTap: () => l10n.toggleLanguage(),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
        ),
        child: Text(
          isZh ? '中文' : 'EN',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopAppBar(
    BuildContext context,
    LocaleState l10n,
    ColorScheme colorScheme,
  ) {
    final hasId = widget.identityState.hasIdentity;
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                'PQC-KYBE',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'FIPS-203 ML-KEM-1024',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSecondaryContainer,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              // Identity Status Chip
              ActionChip(
                avatar: Icon(
                  hasId ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
                  size: 16,
                  color: hasId ? colorScheme.primary : colorScheme.onSurfaceVariant,
                ),
                label: Text(
                  hasId ? widget.identityState.abbreviatedFingerprint : l10n.noIdentityMounted,
                  style: M3Theme.mono(
                    context,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: hasId ? colorScheme.primary : colorScheme.onSurfaceVariant,
                  ),
                ),
                backgroundColor: hasId
                    ? colorScheme.primaryContainer.withValues(alpha: 0.6)
                    : colorScheme.surfaceContainerHighest,
                side: BorderSide(
                  color: hasId
                      ? colorScheme.primary.withValues(alpha: 0.3)
                      : colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
                onPressed: hasId
                    ? () => _showFingerprintDetails(context)
                    : () => showUnlockKeystoreDialog(
                          context,
                          identityState: widget.identityState,
                          localeState: widget.localeState,
                        ),
              ),
              if (hasId) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: l10n.locked,
                  icon: Icon(Icons.lock_rounded, size: 18, color: colorScheme.error),
                  onPressed: () {
                    widget.identityState.lockIdentity();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.identityLockedToast)),
                    );
                  },
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildMobileAppBar(
    BuildContext context,
    LocaleState l10n,
    ColorScheme colorScheme,
  ) {
    final hasId = widget.identityState.hasIdentity;
    final theme = Theme.of(context);

    return AppBar(
      backgroundColor: colorScheme.surface,
      surfaceTintColor: colorScheme.surfaceTint,
      automaticallyImplyLeading: false,
      titleSpacing: 12,
      title: Row(
        children: [
          const PqcKybeLogo(size: 28),
          const SizedBox(width: 8),
          Text(
            'PQC-KYBE',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: ActionChip(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                labelPadding: const EdgeInsets.only(right: 6),
                avatar: Icon(
                  hasId ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
                  size: 14,
                  color: hasId ? colorScheme.primary : colorScheme.onSurfaceVariant,
                ),
                label: Text(
                  hasId ? widget.identityState.abbreviatedFingerprint : l10n.noIdentityMounted,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: M3Theme.mono(
                    context,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: hasId ? colorScheme.primary : colorScheme.onSurfaceVariant,
                  ),
                ),
                onPressed: hasId
                    ? () => _showFingerprintDetails(context)
                    : () => showUnlockKeystoreDialog(
                          context,
                          identityState: widget.identityState,
                          localeState: widget.localeState,
                        ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(38, 36),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => l10n.toggleLanguage(),
            child: Text(l10n.isZh ? 'EN' : '中文', style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          if (widget.themeController != null)
            _buildMobileAppearanceButton(context, l10n, colorScheme),
        ],
      ),
    );
  }
}
