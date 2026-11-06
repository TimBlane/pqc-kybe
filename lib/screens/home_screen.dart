import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pqc_kybe/screens/entropy_forge_screen.dart';
import 'package:pqc_kybe/screens/stealth_vault_screen.dart';
import 'package:pqc_kybe/state/identity_state.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';

class HomeScreen extends StatefulWidget {
  final IdentityState identityState;

  const HomeScreen({super.key, required this.identityState});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentNavIndex = 0;

  void _showFingerprintDetails(BuildContext context) {
    if (!widget.identityState.hasIdentity) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CyberTheme.cardDark,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: CyberTheme.neonCyan, width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        title: const Row(
          children: [
            Icon(Icons.fingerprint, color: CyberTheme.neonCyan),
            SizedBox(width: 8),
            Text(
              'ACTIVE IDENTITY SPECIFICATION',
              style: TextStyle(
                color: CyberTheme.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Keystore File:',
              style: TextStyle(color: CyberTheme.textMuted, fontSize: 11),
            ),
            SelectableText(
              widget.identityState.keystorePath ?? 'Unknown',
              style: const TextStyle(
                color: CyberTheme.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Full SHA3-256 Fingerprint (64 Characters):',
              style: TextStyle(color: CyberTheme.textMuted, fontSize: 11),
            ),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF090E17),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: CyberTheme.borderDark),
              ),
              child: SelectableText(
                widget.identityState.fullFingerprint,
                style: const TextStyle(
                  color: CyberTheme.neonGreen,
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Hybrid Public Key (1600 Bytes):',
              style: TextStyle(color: CyberTheme.textMuted, fontSize: 11),
            ),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF090E17),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: CyberTheme.borderDark),
              ),
              child: SelectableText(
                '0x${IdentityState.bytesToHex(widget.identityState.publicKeyBytes!.sublist(0, 32))}... (${widget.identityState.publicKeyBytes!.length} bytes: 32B X25519 + 1568B ML-KEM-1024)',
                style: const TextStyle(
                  color: CyberTheme.neonCyan,
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(
                text: IdentityState.bytesToHex(widget.identityState.publicKeyBytes!),
              ));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Public key hex copied to clipboard')),
              );
            },
            child: const Text('COPY PUBLIC KEY'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CLOSE'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.identityState,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: CyberTheme.bgDark,
          body: Column(
            children: [
              // Top Cyber Header
              _buildTopHeader(context),

              // Navigation Bar
              _buildNavigationBar(),

              // Screen Content
              Expanded(
                child: IndexedStack(
                  index: _currentNavIndex,
                  children: [
                    EntropyForgeScreen(identityState: widget.identityState),
                    StealthVaultScreen(identityState: widget.identityState),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopHeader(BuildContext context) {
    final hasId = widget.identityState.hasIdentity;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: const BoxDecoration(
        color: CyberTheme.surfaceDark,
        border: Border(bottom: BorderSide(color: CyberTheme.borderDark, width: 1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Logo & Title
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [CyberTheme.neonCyan, CyberTheme.quantumPurple],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.lock_clock_outlined,
                  size: 20,
                  color: Colors.black,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'PQC-KYBE',
                    style: TextStyle(
                      color: CyberTheme.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                      fontFamily: 'monospace',
                    ),
                  ),
                  Text(
                    'NIST FIPS 203 ML-KEM-1024 + X25519 POST-QUANTUM SHIELD',
                    style: TextStyle(
                      color: CyberTheme.neonCyan.withValues(alpha: 0.8),
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ],
          ),

          // Identity Badge
          InkWell(
            onTap: hasId ? () => _showFingerprintDetails(context) : null,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: hasId
                    ? CyberTheme.neonGreen.withValues(alpha: 0.08)
                    : const Color(0xFF131B26),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: hasId
                      ? CyberTheme.neonGreen.withValues(alpha: 0.4)
                      : CyberTheme.borderDark,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: hasId ? CyberTheme.neonGreen : CyberTheme.textMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    hasId
                        ? 'ID: ${widget.identityState.abbreviatedFingerprint}'
                        : 'NO IDENTITY LOADED',
                    style: TextStyle(
                      color: hasId ? CyberTheme.neonGreen : CyberTheme.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                    ),
                  ),
                  if (hasId) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.lock_outline, size: 14, color: CyberTheme.cyberRed),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'Lock Identity',
                      onPressed: () {
                        widget.identityState.lockIdentity();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Identity locked')),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF0D1420),
        border: Border(bottom: BorderSide(color: CyberTheme.borderDark, width: 1)),
      ),
      child: Row(
        children: [
          _buildNavTab(
            index: 0,
            icon: Icons.grain_rounded,
            title: 'ENTROPY & IDENTITY FORGE',
          ),
          const SizedBox(width: 12),
          _buildNavTab(
            index: 1,
            icon: Icons.security_rounded,
            title: 'STEALTH VAULT (ENCRYPT / DECRYPT)',
          ),
        ],
      ),
    );
  }

  Widget _buildNavTab({
    required int index,
    required IconData icon,
    required String title,
  }) {
    final isSelected = _currentNavIndex == index;

    return InkWell(
      onTap: () => setState(() => _currentNavIndex = index),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? CyberTheme.neonCyan.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? CyberTheme.neonCyan : Colors.transparent,
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? CyberTheme.neonCyan : CyberTheme.textMuted,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                color: isSelected ? CyberTheme.neonCyan : CyberTheme.textSecondary,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                letterSpacing: 0.8,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
