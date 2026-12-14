import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sinavist/core/theme/app_spacing.dart';
import 'package:sinavist/core/utils/responsive_layout.dart';
import 'package:sinavist/features/auth/data/auth_notifier.dart';
import 'package:sinavist/features/score_calculator/presentation/kpss_score_calculator_screen.dart';
import 'package:sinavist/shared/widgets/adaptive_overlay.dart';
import 'package:sinavist/shared/widgets/legal_document_viewer_screen.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:sinavist/shared/widgets/tugrul_avatar.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Giriş Yap ve Kayıt Ol ekranı (AuthScreen).
///
/// Web/Angular karşılığı: AuthComponent / LoginGuard entry component.
class AuthScreen extends ConsumerStatefulWidget {
  /// Uygulama açılış kapısı olarak kullanıldığında true olur (geri tuşu/pop kapatılır).
  final bool isInitialGate;

  const AuthScreen({super.key, this.isInitialGate = false});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  bool _isLogin = true;
  bool _obscurePassword = true;
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final authNotifier = ref.read(authProvider.notifier);
    bool success;

    if (_isLogin) {
      success = await authNotifier.signIn(
        emailOrUsername: _emailController.text.trim(),
        password: _passwordController.text,
      );
    } else {
      success = await authNotifier.signUp(
        emailOrUsername: _emailController.text.trim(),
        password: _passwordController.text,
        displayName: _nameController.text.trim(),
      );
    }

    if (!mounted) return;
    if (success && !widget.isInitialGate && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _handleGoogleSignIn() async {
    final success = await ref.read(authProvider.notifier).signInWithGoogle();
    if (!mounted) return;
    if (success) {
      if (!widget.isInitialGate && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      return;
    }
    final err = ref.read(authProvider).errorMessage;
    if (err != null && err.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err)),
      );
    }
  }

  Future<void> _handleAppleSignIn() async {
    final success = await ref.read(authProvider.notifier).signInWithApple();
    if (!mounted) return;
    if (success) {
      if (!widget.isInitialGate && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      return;
    }
    final err = ref.read(authProvider).errorMessage;
    if (err != null && err.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err)),
      );
    }
  }

  void _openGuestCalculator(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/calculator');
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const KpssScoreCalculatorScreen()),
    );
  }

  void _showForgotPasswordModal(BuildContext context) {
    AdaptiveOverlay.showModal<void>(
      context: context,
      title: 'Şifre Sıfırlama',
      headerIcon: PhosphorIconsRegular.key,
      showMobileHeader: true,
      dialogMaxWidth: 460,
      builder: (modalCtx) => _ForgotPasswordModalContent(
        initialEmail: _emailController.text.contains('@')
            ? _emailController.text.trim()
            : '',
        onSubmitEmail: (email) =>
            ref.read(authProvider.notifier).sendPasswordResetEmail(email),
        onCompleted: (success) {
          if (modalCtx.mounted) {
            Navigator.of(modalCtx).pop();
          }
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  success
                      ? 'Şifre sıfırlama bağlantısı e-posta adresinize gönderildi.'
                      : 'Sıfırlama bağlantısı gönderilemedi.',
                ),
              ),
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final authState = ref.watch(authProvider);

    final authHeader = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        TugrulAvatar(
          mood: TugrulMood.coach,
          size: 64,
          ringColor: colorScheme.primary,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isLogin
                    ? 'Hesabınıza Giriş Yapın'
                    : 'Çalışma Geçmişini Eşitle',
                style: textTheme.headlineSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Çözdüğünüz testler, analizleriniz ve çalışma planınız hesabınızda güvenle saklanır.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final authCard = TactileCard(
      padding: AppSpacing.cardPadding,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isLogin ? 'E-posta ile Giriş' : 'Yeni Hesap Oluştur',
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            if (!_isLogin) ...[
              TextFormField(
                controller: _nameController,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                  labelText: 'Ad Soyad / Rumuz',
                  prefixIcon: PhosphorIcon(PhosphorIconsRegular.user, size: 18),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Lütfen bir ad veya rumuz girin.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
            ],
            TextFormField(
              controller: _emailController,
              keyboardType: _isLogin
                  ? TextInputType.emailAddress
                  : TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: _isLogin
                  ? const [AutofillHints.username, AutofillHints.email]
                  : const [AutofillHints.email],
              decoration: InputDecoration(
                labelText: 'E-posta veya Kullanıcı Adı',
                prefixIcon: PhosphorIcon(
                  _isLogin
                      ? PhosphorIconsRegular.user
                      : PhosphorIconsRegular.envelope,
                  size: 18,
                ),
              ),
              validator: (value) {
                if (value == null || value.trim().length < 3) {
                  return 'Lütfen en az 3 karakterli bir e-posta veya kullanıcı adı girin.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              autofillHints: _isLogin
                  ? const [AutofillHints.password]
                  : const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: 'Şifre (En az 6 karakter)',
                prefixIcon: const PhosphorIcon(
                  PhosphorIconsRegular.lock,
                  size: 18,
                ),
                suffixIcon: IconButton(
                  key: const ValueKey('auth_password_visibility_toggle'),
                  tooltip: _obscurePassword
                      ? 'Şifreyi göster'
                      : 'Şifreyi gizle',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: PhosphorIcon(
                    _obscurePassword
                        ? PhosphorIconsRegular.eye
                        : PhosphorIconsRegular.eyeSlash,
                    size: 18,
                  ),
                ),
              ),
              validator: (value) {
                if (value == null || value.length < 6) {
                  return 'Şifre en az 6 karakter olmalıdır.';
                }
                return null;
              },
              onFieldSubmitted: (_) => _submit(),
            ),
            if (_isLogin) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: authState.isLoading
                      ? null
                      : () => _showForgotPasswordModal(context),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 40),
                  ),
                  child: Text(
                    'Şifremi Unuttum?',
                    style: textTheme.labelMedium?.copyWith(
                      color: colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ],
            if (authState.errorMessage != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    authState.errorMessage!,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: authState.isLoading ? null : _submit,
              child: authState.isLoading
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.onPrimary,
                      ),
                    )
                  : Text(_isLogin ? 'Giriş Yap' : 'Kayıt Ol'),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'veya',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Expanded(child: Divider()),
              ],
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: authState.isLoading ? null : _handleGoogleSignIn,
              icon: Text(
                'G',
                style: textTheme.titleMedium?.copyWith(
                  color: colorScheme.primary,
                ),
              ),
              label: const Text('Google ile Devam Et'),
            ),
            const SizedBox(height: 10),
            // Apple tasarım kuralı: siyah (koyu temada açık) dolu düğme, Google
            // düğmesiyle eşit boyut ve önem. Renkler temadan gelir: onSurface/surface.
            FilledButton.icon(
              key: const ValueKey('auth_apple_sign_in_button'),
              onPressed: authState.isLoading ? null : _handleAppleSignIn,
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.onSurface,
                foregroundColor: colorScheme.surface,
              ),
              icon: const PhosphorIcon(PhosphorIconsFill.appleLogo, size: 18),
              label: const Text('Apple ile Devam Et'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () {
                setState(() {
                  _isLogin = !_isLogin;
                });
                ref.read(authProvider.notifier).clearError();
              },
              child: Text(
                _isLogin
                    ? 'Hesabınız yok mu? Kayıt Olun'
                    : 'Zaten hesabınız var mı? Giriş Yapın',
              ),
            ),
          ],
        ),
      ),
    );

    final calculatorShortcutButton = Center(
      child: OutlinedButton.icon(
        key: const ValueKey('auth_guest_calculator_button'),
        onPressed: () => _openGuestCalculator(context),
        icon: const PhosphorIcon(PhosphorIconsRegular.calculator, size: 16),
        label: const Text('Hemen Puan Hesapla'),
      ),
    );

    final continueWithoutLogin = Center(
      child: TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(
          'Şimdilik Giriş Yapmadan Devam Et',
          style: textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );

    final legalFooter = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Devam ederek ',
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          InkWell(
            onTap: () => LegalDocumentViewerScreen.showTermsOfService(context),
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              child: Text(
                'Kullanım Koşulları',
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
          // KVKK: Aydınlatma Metni "kabul edilen" bir metin değildir; yalnızca
          // Kullanım Koşulları kabul edilir, aydınlatma ayrıca bilgi olarak sunulur.
          Text(
            '\'nı kabul etmiş olursunuz. Kişisel verilerinizin nasıl işlendiği ',
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          InkWell(
            onTap: () => LegalDocumentViewerScreen.showPrivacyPolicy(context),
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              child: Text(
                'Aydınlatma Metni',
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
          Text(
            '\'nde açıklanmıştır.',
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.isInitialGate,
        title: const Text('Giriş Yap / Kayıt Ol'),
      ),
      body: SafeArea(
        child: ResponsiveContentWrapper(
          maxWidth: ResponsiveBreakpoints.isTablet(context) ? 560 : 720,
          padding: EdgeInsets.zero,
          child: Form(
            key: _formKey,
            child: ListView(
              padding: AppSpacing.pagePadding(context),
              children: [
                authHeader,
                AppSpacing.gapLg,
                authCard,
                const SizedBox(height: 14),
                calculatorShortcutButton,
                const SizedBox(height: 10),
                continueWithoutLogin,
                const SizedBox(height: 16),
                legalFooter,
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ForgotPasswordModalContent extends StatefulWidget {
  final String initialEmail;
  final Future<bool> Function(String email) onSubmitEmail;
  final ValueChanged<bool> onCompleted;

  const _ForgotPasswordModalContent({
    required this.initialEmail,
    required this.onSubmitEmail,
    required this.onCompleted,
  });

  @override
  State<_ForgotPasswordModalContent> createState() =>
      _ForgotPasswordModalContentState();
}

class _ForgotPasswordModalContentState
    extends State<_ForgotPasswordModalContent> {
  final _resetFormKey = GlobalKey<FormState>();
  late final TextEditingController _resetEmailController;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _resetEmailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _resetEmailController.dispose();
    super.dispose();
  }

  Future<void> _submitReset() async {
    if (!_resetFormKey.currentState!.validate()) return;
    setState(() => _isSending = true);
    final success = await widget.onSubmitEmail(
      _resetEmailController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _isSending = false);
    widget.onCompleted(success);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: AutofillGroup(
        child: Form(
          key: _resetFormKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Kayıtlı e-posta adresinizi girin, şifre sıfırlama bağlantısını gönderelim.',
                style: textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _resetEmailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'E-posta Adresi',
                  prefixIcon: PhosphorIcon(
                    PhosphorIconsRegular.envelope,
                    size: 18,
                  ),
                ),
                validator: (value) {
                  if (value == null || !value.contains('@')) {
                    return 'Lütfen geçerli bir e-posta adresi girin.';
                  }
                  return null;
                },
                onFieldSubmitted: (_) => _isSending ? null : _submitReset(),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _isSending ? null : _submitReset,
                child: _isSending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Sıfırlama Bağlantısı Gönder'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
