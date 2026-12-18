import 'package:saydian_app/l10n/global_locale_controller.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:html/parser.dart' as html;

import '../domain/global_account.dart';
import '../l10n/generated/app_localizations.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import 'brand_assets.dart';
import 'widgets/adaptive_action_pair.dart';
import 'widgets/auth_consent_feedback.dart';
import 'global_legal_page.dart';
import 'health_ai_notice.dart';

enum _AuthMode { signIn, signUp, reset }

class GlobalAuthPage extends StatefulWidget {
  const GlobalAuthPage({
    super.key,
    required this.controller,
    this.resetPassword = false,
    this.createAccount = false,
    this.initialChannel = AccountChannel.sms,
  });
  final AppController controller;
  final bool resetPassword;
  final bool createAccount;
  final AccountChannel initialChannel;

  @override
  State<GlobalAuthPage> createState() => _GlobalAuthPageState();
}

class _GlobalAuthPageState extends State<GlobalAuthPage> {
  final _form = GlobalKey<FormState>();
  final _contact = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  final _code = TextEditingController();
  _AuthMode _mode = _AuthMode.signIn;
  AccountChannel _channel = AccountChannel.sms;
  GlobalAuthCapabilities? _capabilities;
  VerificationChallenge? _challenge;
  Timer? _timer;
  DateTime? _resendAt;
  int _remaining = 0;
  int _requestGeneration = 0;
  int _capabilityGeneration = 0;
  String _locale = '';
  String? _error;
  bool _loading = false;
  bool _busy = false;
  final _consentAnchor = GlobalKey();
  bool _accepted = false;
  bool _ageConfirmed = false;
  bool _obscured = true;
  final _registrationAnalysis = <String>{};
  Map<String, RegistrationAnalysisNotice> get _optionalAnalyses => {
    for (final entry
        in (_capabilities?.registrationAnalysis ??
                const <String, RegistrationAnalysisNotice>{})
            .entries)
      if (entry.key == 'sleep' || entry.key == 'cycle') entry.key: entry.value,
  };

  AppLocalizations get l => AppLocalizations.of(context)!;
  bool get _chinese => Localizations.localeOf(context).languageCode == 'zh';
  bool get _accountSetupMode => _mode != _AuthMode.signIn;
  bool get _consentReady =>
      !_loading && (_capabilities?.consentVersion?.trim().isNotEmpty ?? false);
  // Say Ring registration always verifies ownership, even against an old
  // server advertising the temporary unverified-registration compatibility flag.
  bool get _codeRequired => _accountSetupMode;

  @override
  void initState() {
    super.initState();
    _channel = widget.initialChannel;
    if (widget.resetPassword) {
      _mode = _AuthMode.reset;
    } else if (widget.createAccount) {
      _mode = _AuthMode.signUp;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context).toLanguageTag();
    if (locale != _locale) {
      _locale = locale;
      unawaited(_loadCapabilities());
    }
  }

  Future<void> _loadCapabilities() async {
    final generation = ++_capabilityGeneration;
    setState(() {
      _loading = true;
      _error = null;
      _capabilities = null;
      _accepted = false;
      _ageConfirmed = false;
      _registrationAnalysis.clear();
    });
    try {
      final value = await widget.controller.globalAuthCapabilities();
      if (!mounted || generation != _capabilityGeneration) return;
      setState(() => _capabilities = value);
    } catch (error) {
      if (mounted && generation == _capabilityGeneration) {
        setState(() => _error = _errorFrom(error));
      }
    } finally {
      if (mounted && generation == _capabilityGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  GlobalAccountIdentity _identity() => _channel == AccountChannel.email
      ? GlobalAccountIdentity.email(_contact.text)
      : GlobalAccountIdentity.phone(_contact.text, country: 'CN');

  void _resetChallenge() {
    _requestGeneration++;
    _challenge = null;
    _code.clear();
    _error = null;
    _registrationAnalysis.clear();
    // A contact edit never bypasses the previous resend cooldown.
  }

  void _setMode(_AuthMode mode) {
    if (_busy) return;
    setState(() {
      _mode = mode;
      _accepted = false;
      _ageConfirmed = false;
      _resetChallenge();
      _password.clear();
      _confirmation.clear();
    });
  }

  String _message() => switch (_error) {
    'network' => l.networkUnavailable,
    'consent' => l.consentRequired,
    'invalidEmail' => l.invalidEmail,
    'invalidPhone' => l.invalidPhone,
    'code' => l.invalidCode,
    'expired' => l.codeExpired,
    'rate' => l.tooManyAttempts,
    'login' => l.loginFailed,
    'account' => l.accountAlreadyExists,
    'analysisNoticeUpdated' =>
      _chinese
          ? '健康 AI 说明已更新，请查看后重新选择。'
          : 'The health AI notices have changed. Review them and make your selections again.',
    'passwordLength' => l.passwordRequirement,
    'accountCreated' =>
      Localizations.localeOf(context).languageCode == 'zh'
          ? '账号已创建，请使用密码登录'
          : 'Your account was created. Sign in with your password.',
    'registrationUnconfirmed' =>
      Localizations.localeOf(context).languageCode == 'zh'
          ? '注册结果暂未确认，请使用密码登录，无需重复注册'
          : 'Registration could not be confirmed. Sign in with your password instead of registering again.',
    'age' =>
      Localizations.localeOf(context).languageCode == 'zh'
          ? '请确认已满14周岁后继续'
          : 'Confirm that you are at least 14 years old to continue.',
    _ => l.serviceUnavailable,
  };

  String _errorFrom(Object error) {
    if (error is FormatException) return error.message;
    if (error is ApiException) {
      if (error.code == 'analysis_consent_outdated') {
        return 'analysisNoticeUpdated';
      }
      if (error.code == 'ACCOUNT_CREATED_SIGN_IN_REQUIRED') {
        return 'accountCreated';
      }
      if (error.code == 'REGISTRATION_CONFIRMATION_REQUIRED') {
        return 'registrationUnconfirmed';
      }
      if (error.code == 'invalid_password') return 'passwordLength';
      if (error.code == 'minimum_age_confirmation_required') return 'age';
      if (error.statusCode == 429) return 'rate';
      if (error.code == 'verification_expired') return 'expired';
      if (error.code == 'verification_invalid' ||
          error.code == 'verification_used') {
        return 'code';
      }
      if (error.code == 'invalid_credentials') return 'login';
      if (error.code == 'account_exists') return 'account';
      if (error.statusCode == 401) return _codeRequired ? 'code' : 'login';
      if (error.statusCode == 410) return 'expired';
      if (error.code == 'NETWORK_TIMEOUT' ||
          error.code == 'NETWORK_UNAVAILABLE') {
        return 'network';
      }
    }
    return 'service';
  }

  Future<void> _sendCode() async {
    if (_busy || _remaining > 0) return;
    if (_mode == _AuthMode.signUp && (!_ageConfirmed || !_accepted)) {
      setState(() => _error = !_ageConfirmed ? 'age' : 'consent');
      showAuthConsentFeedback(context, _consentAnchor, _message());
      return;
    }
    GlobalAccountIdentity identity;
    try {
      identity = _identity();
    } catch (error) {
      setState(() => _error = _errorFrom(error));
      return;
    }
    if (_capabilities?.permits(identity, recovery: _mode == _AuthMode.reset) !=
        true) {
      setState(() => _error = 'service');
      return;
    }
    final generation = ++_requestGeneration;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challenge = await widget.controller.requestGlobalVerification(
        identity: identity,
        purpose: _mode == _AuthMode.reset ? 'reset_password' : 'register',
        locale: _locale,
      );
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _challenge = challenge;
        _resendAt = DateTime.now().add(Duration(seconds: challenge.retryAfter));
        _remaining = challenge.retryAfter;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(
          () => _remaining =
              (_resendAt!.difference(DateTime.now()).inMilliseconds / 1000)
                  .ceil()
                  .clamp(0, 86400),
        );
        if (_remaining == 0) timer.cancel();
      });
    } catch (error) {
      if (mounted && generation == _requestGeneration) {
        setState(() => _error = _errorFrom(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    if (!_consentReady) {
      setState(() => _error = 'service');
      return;
    }
    if (!_accepted) {
      setState(() => _error = 'consent');
      showAuthConsentFeedback(context, _consentAnchor, _message());
      return;
    }
    if (_mode == _AuthMode.signUp && !_ageConfirmed) {
      setState(() => _error = 'age');
      showAuthConsentFeedback(context, _consentAnchor, _message());
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final identity = _identity();
      final success = _mode == _AuthMode.signIn
          ? await widget.controller.login(
              identity.identifier,
              _password.text,
              privacyConsentGranted: _accepted,
            )
          : await widget.controller.completeGlobalVerification(
              challenge: _challenge!,
              code: _code.text,
              password: _password.text,
              resetPassword: _mode == _AuthMode.reset,
              locale: _locale,
              privacyConsentGranted: _accepted,
              consentVersion: _capabilities?.consentVersion,
              ageConfirmed: _ageConfirmed,
              registrationIdentity: _mode == _AuthMode.signUp ? identity : null,
              analysisConsentVersions: {
                if (_mode == _AuthMode.signUp)
                  for (final scope in _registrationAnalysis)
                    if (_optionalAnalyses[scope] case final notice?)
                      scope: notice.version,
              },
            );
      if (mounted && !success) {
        final failure = widget.controller.lastApiError;
        if (failure?.code == 'analysis_consent_outdated') {
          await _loadCapabilities();
          if (mounted && _capabilities != null) {
            setState(() => _error = 'analysisNoticeUpdated');
          }
          return;
        }
        if (_mode == _AuthMode.signUp &&
            (failure?.code == 'ACCOUNT_CREATED_SIGN_IN_REQUIRED' ||
                failure?.code == 'REGISTRATION_CONFIRMATION_REQUIRED')) {
          // The original challenge may already be consumed. The next explicit
          // action must authenticate, not submit that registration again.
          setState(() {
            _mode = _AuthMode.signIn;
            _resetChallenge();
            _confirmation.clear();
          });
        }
        setState(
          () => _error = _errorFrom(
            widget.controller.lastApiError ?? const ApiException('Unavailable'),
          ),
        );
      } else if (mounted && success && widget.resetPassword) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.passwordReset)));
        await Navigator.of(context).maybePop();
      } else if (mounted && success && widget.createAccount) {
        await Navigator.of(context).maybePop();
      }
    } catch (error) {
      if (mounted) setState(() => _error = _errorFrom(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openLegal(GlobalLegalDocumentType document) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => GlobalLegalPage(
          controller: widget.controller,
          document: document,
          showHealthAiUse:
              _mode == _AuthMode.signUp &&
              document == GlobalLegalDocumentType.privacyPolicy,
        ),
      ),
    );
    // The published version may change while reading; refresh it and require
    // an explicit agreement again rather than retaining a stale consent tick.
    if (mounted) await _loadCapabilities();
  }

  String _analysisLabel(String scope) => switch (scope) {
    'sleep' => _chinese ? '睡眠 AI' : 'Sleep AI',
    _ => _chinese ? '周期 AI' : 'Cycle AI',
  };

  Future<void> _openAnalysisNotice(
    String scope,
    RegistrationAnalysisNotice notice,
  ) async {
    try {
      final result = await widget.controller.globalLegalDocument(notice.path);
      if (!mounted || _capabilities?.registrationAnalysis[scope] != notice) {
        return;
      }
      if (result['version'] != notice.version ||
          result['locale'] != notice.locale) {
        await _loadCapabilities();
        if (mounted && _capabilities != null) {
          setState(() => _error = 'analysisNoticeUpdated');
        }
        return;
      }
      final body = html.parse(
        '${result['contentHtml'] ?? ''}'.replaceAll(
          RegExp(r'</p>|<br\s*/?>', caseSensitive: false),
          '\n\n',
        ),
      );
      for (final element in body.querySelectorAll(
        'script,style,noscript,template',
      )) {
        element.remove();
      }
      final text = body.body?.text.trim() ?? '';
      if (text.isEmpty) throw const ApiException('AI notice unavailable');
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: Text(_analysisLabel(scope)),
          content: SelectableText(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(l.close),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = _errorFrom(error));
    }
  }

  @override
  void dispose() {
    _requestGeneration++;
    _timer?.cancel();
    _contact.dispose();
    _password.dispose();
    _confirmation.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inlineCodeAction =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final canRegister = _channel == AccountChannel.email
        ? (_mode == _AuthMode.reset
                  ? _capabilities?.recoveryEmail
                  : _capabilities?.email) ==
              true
        : (_mode == _AuthMode.reset
                  ? _capabilities?.recoverySms
                  : _capabilities?.sms) ==
              true;
    final title = switch (_mode) {
      _AuthMode.signIn => l.signIn,
      _AuthMode.signUp => l.createAccount,
      _AuthMode.reset => l.resetPassword,
    };
    final sendCodeButton = TextButton(
      key: const Key('auth-send-code'),
      style: inlineCodeAction
          ? TextButton.styleFrom(
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            )
          : null,
      onPressed: _busy || !canRegister || _remaining > 0 ? null : _sendCode,
      child: Text(_remaining > 0 ? l.resendCode(_remaining) : l.sendCode),
    );
    return Scaffold(
      key: const Key('global-auth-page'),
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
              children: [
                const Center(child: SaydianBrandLockup()),
                const SizedBox(height: 20),
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 20),
                if (_loading) const LinearProgressIndicator(),
                if (_capabilities == null && !_loading)
                  TextButton.icon(
                    onPressed: _loadCapabilities,
                    icon: const Icon(Icons.refresh),
                    label: Text(l.retry),
                  ),
                if (_accountSetupMode && !_loading && !canRegister)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(l.registrationUnavailable),
                  ),
                Form(
                  key: _form,
                  autovalidateMode: AutovalidateMode.onUnfocus,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text(l.email),
                            selected: _channel == AccountChannel.email,
                            onSelected: _busy
                                ? null
                                : (_) => setState(() {
                                    _channel = AccountChannel.email;
                                    _resetChallenge();
                                  }),
                          ),
                          ChoiceChip(
                            label: Text(l.phoneNumber),
                            selected: _channel == AccountChannel.sms,
                            onSelected: _busy
                                ? null
                                : (_) => setState(() {
                                    _channel = AccountChannel.sms;
                                    _resetChallenge();
                                  }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('auth-contact'),
                        textInputAction: TextInputAction.next,
                        enableSuggestions: false,

                        controller: _contact,
                        enabled: !_busy,
                        keyboardType: _channel == AccountChannel.email
                            ? TextInputType.emailAddress
                            : TextInputType.phone,
                        autocorrect: false,
                        textCapitalization: TextCapitalization.none,
                        autofillHints: [
                          _channel == AccountChannel.email
                              ? AutofillHints.email
                              : AutofillHints.telephoneNumber,
                        ],
                        inputFormatters: _channel == AccountChannel.sms
                            ? [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(11),
                              ]
                            : null,
                        decoration: InputDecoration(
                          labelText: _channel == AccountChannel.email
                              ? l.email
                              : l.phoneNumber,
                          hintText: _channel == AccountChannel.sms
                              ? uiCopy(context, "请输入11位手机号")
                              : null,
                        ),
                        onChanged: (_) => setState(_resetChallenge),
                        validator: (_) {
                          try {
                            _identity();
                            return null;
                          } catch (_) {
                            return _channel == AccountChannel.email
                                ? l.invalidEmail
                                : l.invalidPhone;
                          }
                        },
                      ),
                      if (_codeRequired) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const Key('auth-code'),
                          textInputAction: TextInputAction.next,

                          controller: _code,
                          enabled: !_busy,
                          keyboardType: TextInputType.number,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(
                              6,
                              maxLengthEnforcement:
                                  MaxLengthEnforcement.enforced,
                            ),
                          ],
                          decoration: InputDecoration(
                            labelText: l.verificationCode,
                            suffixIcon: inlineCodeAction
                                ? Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: sendCodeButton,
                                  )
                                : null,
                          ),
                          validator: (value) =>
                              _challenge == null ||
                                  !RegExp(
                                    r'^\d{6}$',
                                  ).hasMatch(value?.trim() ?? '')
                              ? l.codeRequired
                              : null,
                        ),
                        if (!inlineCodeAction) sendCodeButton,
                        if (_challenge != null)
                          Text(
                            l.verificationSentTo(_challenge!.maskedIdentifier),
                          ),
                      ],
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('auth-password'),
                        textInputAction: _accountSetupMode
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onFieldSubmitted: _accountSetupMode || _busy
                            ? null
                            : (_) => _submit(),

                        controller: _password,
                        enabled: !_busy,
                        obscureText: _obscured,
                        autofillHints: [
                          _accountSetupMode
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        decoration: InputDecoration(
                          labelText: l.password,
                          suffixIcon: IconButton(
                            tooltip: _obscured
                                ? l.showPassword
                                : l.hidePassword,
                            onPressed: () =>
                                setState(() => _obscured = !_obscured),
                            icon: Icon(
                              _obscured
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) => (value?.isEmpty ?? true)
                            ? l.enterPassword
                            : (value!.length < 8 ||
                                  utf8.encode(value).length > 72)
                            ? l.passwordRequirement
                            : null,
                      ),
                      if (_accountSetupMode) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const Key('auth-confirm-password'),
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: _busy || !canRegister
                              ? null
                              : (_) => _submit(),

                          controller: _confirmation,
                          enabled: !_busy,
                          obscureText: _obscured,
                          decoration: InputDecoration(
                            labelText: l.confirmPassword,
                          ),
                          validator: (value) => value != _password.text
                              ? l.passwordMismatch
                              : null,
                        ),
                      ],
                      const SizedBox(height: 16),
                      AuthConsentFeedback(
                        key: _consentAnchor,
                        messageKey: const Key('auth-error'),
                        message: _error == 'consent' || _error == 'age'
                            ? _message()
                            : null,
                        child: AdaptiveChoiceRow(
                          key: const Key('auth-consents-row'),
                          children: [
                            if (_mode == _AuthMode.signUp)
                              CheckboxListTile(
                                key: const Key('auth-minimum-age'),
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                visualDensity: VisualDensity.compact,
                                value: _ageConfirmed,
                                onChanged: _busy
                                    ? null
                                    : (value) => setState(() {
                                        _ageConfirmed = value == true;
                                        if (_ageConfirmed && _error == 'age') {
                                          _error = null;
                                        }
                                      }),
                                title: Text(
                                  Localizations.localeOf(
                                            context,
                                          ).languageCode ==
                                          'zh'
                                      ? '我确认已满14周岁'
                                      : 'I confirm that I am at least 14 years old.',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            CheckboxListTile(
                              key: const Key('auth-consent'),
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              visualDensity: VisualDensity.compact,
                              value: _accepted,
                              onChanged: _busy || !_consentReady
                                  ? null
                                  : (value) => setState(() {
                                      _accepted = value == true;
                                      if (_accepted && _error == 'consent') {
                                        _error = null;
                                      }
                                    }),
                              title: Text(
                                l.agreeToTerms,
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: () => _openLegal(
                              GlobalLegalDocumentType.userAgreement,
                            ),
                            child: Text(l.termsOfService),
                          ),
                          TextButton(
                            onPressed: () => _openLegal(
                              GlobalLegalDocumentType.privacyPolicy,
                            ),
                            child: Text(l.privacyPolicy),
                          ),
                        ],
                      ),
                      if (_mode == _AuthMode.signUp)
                        Text(
                          healthAiRegistrationText(context),
                          key: const Key('registration-health-ai-use'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      if (_mode == _AuthMode.signUp &&
                          _optionalAnalyses.isNotEmpty) ...[
                        Text(
                          _chinese
                              ? '睡眠和周期分析权限（可选）'
                              : 'Sleep and cycle analysis permissions (optional)',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          _chinese
                              ? '所选项目会在你主动生成报告时将相关健康摘要交给说明中列明的 AI 服务。'
                              : 'When you request a report, the selected features send relevant health summaries to the AI service named in the notice.',
                        ),
                        for (final entry in _optionalAnalyses.entries)
                          Row(
                            children: [
                              Expanded(
                                child: CheckboxListTile(
                                  key: ValueKey(
                                    'registration-analysis-${entry.key}',
                                  ),
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  value: _registrationAnalysis.contains(
                                    entry.key,
                                  ),
                                  onChanged: _busy
                                      ? null
                                      : (value) => setState(() {
                                          if (value == true) {
                                            _registrationAnalysis.add(
                                              entry.key,
                                            );
                                          } else {
                                            _registrationAnalysis.remove(
                                              entry.key,
                                            );
                                          }
                                        }),
                                  title: Text(_analysisLabel(entry.key)),
                                ),
                              ),
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _openAnalysisNotice(
                                        entry.key,
                                        entry.value,
                                      ),
                                child: Text(_chinese ? '说明' : 'Notice'),
                              ),
                            ],
                          ),
                      ],
                      if (_error != null &&
                          _error != 'consent' &&
                          _error != 'age')
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            _message(),
                            key: const Key('auth-error'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      FilledButton(
                        key: const Key('auth-submit'),
                        onPressed: _busy || (_accountSetupMode && !canRegister)
                            ? null
                            : _submit,
                        child: Text(_busy ? l.pleaseWait : title),
                      ),
                    ],
                  ),
                ),
                if (_mode == _AuthMode.signIn)
                  TextButton(
                    onPressed: _busy ? null : () => _setMode(_AuthMode.reset),
                    child: Text(l.forgotPassword),
                  ),
                if (!widget.resetPassword)
                  TextButton(
                    key: const Key('auth-toggle-mode'),
                    onPressed: _busy
                        ? null
                        : widget.createAccount
                        ? () => Navigator.of(context).maybePop()
                        : () => _setMode(
                            _mode == _AuthMode.signIn
                                ? _AuthMode.signUp
                                : _AuthMode.signIn,
                          ),
                    child: Text(
                      _mode == _AuthMode.signIn ? l.noAccount : l.haveAccount,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
