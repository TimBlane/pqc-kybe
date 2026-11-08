import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pqc_kybe/screens/entropy_forge_screen.dart';
import 'package:pqc_kybe/screens/stealth_vault_screen.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/state/locale_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';
import 'package:pqc_kybe/widgets/precision_card.dart';

class HomeScreen extends StatefulWidget {
  final IdentityState identityState;
  final LocaleState localeState;

  const HomeScreen({
    super.key,
    required this.identityState,
    required this.localeState,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentNavIndex = 0;

  void _showFingerprintDetails(BuildContext context) {
    if (!widget.identityState.hasIdentity) return;
    final l10n = widget.localeState;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: PrecisionGlassCard(
            variant: PrecisionCardVariant.active,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: CyberTheme.neonCyan.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: CyberTheme.neonCyan.withValues(alpha: 0.4)),
                      ),
                      child: const Icon(Icons.fingerprint, color: CyberTheme.neonCyan, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.activeEnclaveSpec,
                          style: const TextStyle(
                            color: CyberTheme.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.hardwareMemorySealed,
                          style: const TextStyle(color: CyberTheme.neonCyan, fontSize: 10),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  l10n.keystoreLocation,
                  style: const TextStyle(color: CyberTheme.textMuted, fontSize: 10, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  widget.identityState.keystorePath ?? l10n.ramSessionOnly,
                  style: const TextStyle(
                    color: CyberTheme.textPrimary,
                    fontSize: 11,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.fullFingerprintLabel,
                  style: const TextStyle(color: CyberTheme.textMuted, fontSize: 10, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: CyberTheme.bgObsidian,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: CyberTheme.borderSubtle),
                  ),
                  child: SelectableText(
                    widget.identityState.fullFingerprint,
                    style: const TextStyle(
                      color: CyberTheme.neonGreen,
                      fontSize: 10,
                      fontFamily: 'monospace',
                      letterSpacing: 0.6,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.hybridPkLabel,
                  style: const TextStyle(color: CyberTheme.textMuted, fontSize: 10, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: CyberTheme.bgObsidian,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: CyberTheme.borderSubtle),
                  ),
                  child: SelectableText(
                    '0x${IdentityState.bytesToHex(widget.identityState.publicKeyBytes!.sublist(0, 32))}... (${widget.identityState.publicKeyBytes!.length} bytes)',
                    style: const TextStyle(
                      color: CyberTheme.neonCyan,
                      fontSize: 10,
                      fontFamily: 'monospace',
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(
                          text: IdentityState.bytesToHex(widget.identityState.publicKeyBytes!),
                        ));
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.pkCopiedToast)),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: Text(l10n.copy1600bPk),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: CyberTheme.neonCyan,
                        side: BorderSide(color: CyberTheme.neonCyan.withValues(alpha: 0.3)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CyberTheme.surfaceCard,
                        foregroundColor: CyberTheme.textPrimary,
                      ),
                      child: Text(l10n.close),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.identityState, widget.localeState]),
      builder: (context, _) {
        return Scaffold(
          backgroundColor: CyberTheme.bgObsidian,
          body: Column(
            children: [
              // Sleek Raycast/Linear Obsidian Top Navigation Bar
              _buildTopBar(context),

              // Screen Content
              Expanded(
                child: IndexedStack(
                  index: _currentNavIndex,
                  children: [
                    EntropyForgeScreen(
                      identityState: widget.identityState,
                      localeState: widget.localeState,
                    ),
                    StealthVaultScreen(
                      identityState: widget.identityState,
                      localeState: widget.localeState,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final l10n = widget.localeState;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: CyberTheme.bgObsidian.withValues(alpha: 0.9),
        border: const Border(
          bottom: BorderSide(color: CyberTheme.borderSubtle, width: 1),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Brand Logo & Product Subtitle
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [CyberTheme.neonCyan, CyberTheme.quantumPurple],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: CyberTheme.neonCyan.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(
                    Icons.lock_clock_outlined,
                    size: 18,
                    color: Colors.black,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Text(
                        'PQC-KYBE',
                        style: TextStyle(
                          color: CyberTheme.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                          fontFamily: 'monospace',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: CyberTheme.quantumPurple.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(
                            color: CyberTheme.quantumPurple.withValues(alpha: 0.4),
                            width: 0.6,
                          ),
                        ),
                        child: const Text(
                          'v1.0 FIPS-203',
                          style: TextStyle(
                            color: CyberTheme.quantumPurple,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    l10n.appSubtitle,
                    style: TextStyle(
                      color: CyberTheme.textMuted.withValues(alpha: 0.9),
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ],
          ),

          // Center: Segmented Navigation Switcher
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFF0C1019),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: CyberTheme.borderSubtle, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildSegmentItem(
                  index: 0,
                  icon: Icons.grain_rounded,
                  title: l10n.tabEntropy,
                ),
                const SizedBox(width: 2),
                _buildSegmentItem(
                  index: 1,
                  icon: Icons.security_rounded,
                  title: l10n.tabVault,
                ),
              ],
            ),
          ),

          // Right: Language Switcher + Holographic Identity Capsule
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Language Switcher Toggle Pill
              _buildLanguageSwitcher(),
              const SizedBox(width: 10),

              // Holographic Identity Capsule
              _buildIdentityCapsule(context),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageSwitcher() {
    final isZh = widget.localeState.isZh;

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFF0C1019),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CyberTheme.borderSubtle, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildLangOption(
            label: '中文',
            selected: isZh,
            onTap: () => widget.localeState.setLanguage(AppLanguage.zh),
          ),
          _buildLangOption(
            label: 'EN',
            selected: !isZh,
            onTap: () => widget.localeState.setLanguage(AppLanguage.en),
          ),
        ],
      ),
    );
  }

  Widget _buildLangOption({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? CyberTheme.neonCyan.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? CyberTheme.neonCyan.withValues(alpha: 0.5) : Colors.transparent,
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? CyberTheme.neonCyan : CyberTheme.textMuted,
            fontSize: 10,
            fontWeight: selected ? FontWeight.bold : FontWeight.w600,
            fontFamily: 'monospace',
          ),
        ),
      ),
    );
  }

  Widget _buildIdentityCapsule(BuildContext context) {
    final hasId = widget.identityState.hasIdentity;
    final l10n = widget.localeState;

    return InkWell(
      onTap: hasId ? () => _showFingerprintDetails(context) : null,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: hasId
              ? CyberTheme.neonGreen.withValues(alpha: 0.08)
              : const Color(0xFF0F1522),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: hasId
                ? CyberTheme.neonGreen.withValues(alpha: 0.35)
                : CyberTheme.borderSubtle,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: hasId ? CyberTheme.neonGreen : CyberTheme.textMuted,
                shape: BoxShape.circle,
                boxShadow: hasId
                    ? [
                        BoxShadow(
                          color: CyberTheme.neonGreen.withValues(alpha: 0.6),
                          blurRadius: 4,
                        ),
                      ]
                    : null,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              hasId
                  ? widget.identityState.abbreviatedFingerprint
                  : l10n.noIdentityMounted,
              style: TextStyle(
                color: hasId ? CyberTheme.neonGreen : CyberTheme.textMuted,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
                fontFamilyFallback: CyberTheme.fontFallbacks,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (hasId) ...[
              const SizedBox(width: 6),
              InkWell(
                onTap: () {
                  widget.identityState.lockIdentity();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.identityLockedToast)),
                  );
                },
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.lock_rounded, size: 12, color: CyberTheme.cyberRed),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentItem({
    required int index,
    required IconData icon,
    required String title,
  }) {
    final isSelected = _currentNavIndex == index;

    return InkWell(
      onTap: () => setState(() => _currentNavIndex = index),
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? CyberTheme.neonCyan.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected
                ? CyberTheme.neonCyan.withValues(alpha: 0.5)
                : Colors.transparent,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? CyberTheme.neonCyan : CyberTheme.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                color: isSelected ? CyberTheme.neonCyan : CyberTheme.textSecondary,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                letterSpacing: 0.6,
                fontFamily: 'monospace',
                fontFamilyFallback: CyberTheme.fontFallbacks,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
