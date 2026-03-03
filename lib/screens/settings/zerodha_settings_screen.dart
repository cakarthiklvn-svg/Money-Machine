import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme.dart';
import '../../services/zerodha_kite_service.dart';

/// Zerodha Kite Connect Settings Screen
/// Configure API credentials, authenticate, and sync daily data
class ZerodhaSettingsScreen extends StatefulWidget {
  const ZerodhaSettingsScreen({super.key});

  @override
  State<ZerodhaSettingsScreen> createState() => _ZerodhaSettingsScreenState();
}

class _ZerodhaSettingsScreenState extends State<ZerodhaSettingsScreen> {
  final _apiKeyController = TextEditingController();
  final _apiSecretController = TextEditingController();
  final _requestTokenController = TextEditingController();

  bool _isConfigured = false;
  bool _isSyncing = false;
  String? _lastSyncTime;
  String _statusMessage = '';

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final apiKey = await ZerodhaKiteService.getApiKey();
    final apiSecret = await ZerodhaKiteService.getApiSecret();
    final isConfigured = await ZerodhaKiteService.isConfigured();
    final lastSync = await ZerodhaKiteService.getLastSyncTime();

    setState(() {
      _apiKeyController.text = apiKey ?? '';
      _apiSecretController.text = apiSecret ?? '';
      _isConfigured = isConfigured;
      _lastSyncTime = lastSync;
    });
  }

  Future<void> _saveCredentials() async {
    await ZerodhaKiteService.setApiKey(_apiKeyController.text);
    await ZerodhaKiteService.setApiSecret(_apiSecretController.text);
    setState(() => _statusMessage = 'Credentials saved!');
  }

  Future<void> _openLoginUrl() async {
    final url = await ZerodhaKiteService.generateLoginUrl();
    if (url != null) {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        setState(() => _statusMessage =
            'Login page opened. After login, copy the request_token from the redirect URL and paste it below.');
      } else {
        setState(() => _statusMessage = 'Could not open login URL: $url');
      }
    } else {
      setState(() => _statusMessage = 'Please save your API Key first!');
    }
  }

  Future<void> _generateToken() async {
    final requestToken = _requestTokenController.text.trim();
    if (requestToken.isEmpty) {
      setState(
          () => _statusMessage = 'Please enter the request token from the Kite login redirect URL');
      return;
    }

    setState(() => _statusMessage = 'Generating access token...');

    final result =
        await ZerodhaKiteService.generateAccessToken(requestToken);
    if (result['success'] == true) {
      setState(() {
        _isConfigured = true;
        _statusMessage = '✅ Access token generated successfully! You can now sync data.';
      });
    } else {
      setState(() => _statusMessage = '❌ Error: ${result['error']}');
    }
  }

  Future<void> _syncData() async {
    setState(() {
      _isSyncing = true;
      _statusMessage = 'Testing connection to Zerodha API...';
    });

    // Quick connection test: fetch live quotes for NIFTY
    try {
      final quotes = await ZerodhaKiteService.fetchQuotes(['NSE:NIFTY 50']);
      setState(() {
        _isSyncing = false;
        if (quotes.isNotEmpty) {
          _lastSyncTime = DateTime.now().toIso8601String();
          _statusMessage = '✅ Connection OK! NIFTY 50: ${quotes['NSE:NIFTY 50']?['last_price']}';
        } else {
          _statusMessage = '❌ Connected but received empty response. Check access token.';
        }
      });
    } catch (e) {
      setState(() {
        _isSyncing = false;
        _statusMessage = '❌ Connection failed: $e';
      });
    }
  }

  Future<void> _clearCredentials() async {
    await ZerodhaKiteService.clearCredentials();
    setState(() {
      _apiKeyController.clear();
      _apiSecretController.clear();
      _requestTokenController.clear();
      _isConfigured = false;
      _statusMessage = 'All credentials cleared.';
    });
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _apiSecretController.dispose();
    _requestTokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Zerodha Kite Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _isConfigured
                    ? AppColors.profit.withOpacity(0.1)
                    : (isDark ? AppColors.darkCard : AppColors.lightCard),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _isConfigured
                      ? AppColors.profit.withOpacity(0.3)
                      : (isDark ? AppColors.darkCardBorder : Colors.grey[300]!),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _isConfigured ? Icons.check_circle : Icons.info_outline,
                        color: _isConfigured ? AppColors.profit : AppColors.neutral,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _isConfigured ? 'Connected to Zerodha' : 'Not Connected',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: _isConfigured ? AppColors.profit : null,
                        ),
                      ),
                    ],
                  ),
                  if (_lastSyncTime != null) ...
                    [
                      const SizedBox(height: 8),
                      Text(
                        'Last tested: ${_lastSyncTime!.substring(0, 16).replaceAll('T', ' ')}',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
                        ),
                      ),
                    ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // API Credentials
            _sectionLabel('API Credentials', isDark),
            const SizedBox(height: 8),
            _buildTextField(
              controller: _apiKeyController,
              label: 'API Key',
              hint: 'Enter your Kite Connect API Key',
              isDark: isDark,
            ),
            const SizedBox(height: 10),
            _buildTextField(
              controller: _apiSecretController,
              label: 'API Secret',
              hint: 'Enter your Kite Connect API Secret',
              isDark: isDark,
              obscure: true,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _saveCredentials,
                icon: const Icon(Icons.save, size: 18),
                label: const Text('Save Credentials'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Authentication
            _sectionLabel('Authentication', isDark),
            const SizedBox(height: 8),
            Text(
              '1. Click "Login to Zerodha" to open the Kite login page\n'
              '2. After login, copy the request_token from the redirect URL\n'
              '3. Paste the token below and click "Generate Access Token"',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _openLoginUrl,
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Login to Zerodha'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _requestTokenController,
              label: 'Request Token',
              hint: 'Paste request_token from redirect URL',
              isDark: isDark,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _generateToken,
                icon: const Icon(Icons.vpn_key, size: 18),
                label: const Text('Generate Access Token'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Test Connection
            _sectionLabel('Test Connection', isDark),
            const SizedBox(height: 8),
            Text(
              'Verify that your API credentials work by fetching a live quote from Zerodha.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: (_isConfigured && !_isSyncing) ? _syncData : null,
                icon: _isSyncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.network_check, size: 18),
                label: Text(_isSyncing ? 'Testing...' : 'Test Connection'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Status Message
            if (_statusMessage.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkCard : Colors.grey[100],
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark ? AppColors.darkCardBorder : Colors.grey[300]!,
                  ),
                ),
                child: Text(
                  _statusMessage,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            const SizedBox(height: 20),

            // Clear Credentials
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _clearCredentials,
                icon: const Icon(Icons.delete_outline, color: AppColors.loss, size: 18),
                label: const Text(
                  'Clear All Credentials',
                  style: TextStyle(color: AppColors.loss),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.loss),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text, bool isDark) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
        letterSpacing: 0.3,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required bool isDark,
    bool obscure = false,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: isDark ? AppColors.darkCard : AppColors.lightCard,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark ? AppColors.darkCardBorder : Colors.grey[300]!,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark ? AppColors.darkCardBorder : Colors.grey[300]!,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }
}
