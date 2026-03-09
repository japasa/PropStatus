import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await WakelockPlus.enable(); // keep screen on while monitoring
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const PropStatusApp());
}

// ─────────────────────────────────────────────
// Data model
// ─────────────────────────────────────────────
class PropStatus {
  final String timestamp;
  final String symbol;
  final double balance;
  final double equity;
  final double openPnl;
  final double closedPnl;
  final double dayPnl;
  final double dayR;
  final double riskMoney;
  final double dayCap;
  final int tradesUsed;
  final int tradesMax;
  final int tradesLeft;
  final int lossDeals;
  final int lossDealsMax;
  final String mode;
  final String goStatus;
  final bool stop;
  final bool softStopHit;
  final DateTime fetchedAt;

  PropStatus({
    required this.timestamp,
    required this.symbol,
    required this.balance,
    required this.equity,
    required this.openPnl,
    required this.closedPnl,
    required this.dayPnl,
    required this.dayR,
    required this.riskMoney,
    required this.dayCap,
    required this.tradesUsed,
    required this.tradesMax,
    required this.tradesLeft,
    required this.lossDeals,
    required this.lossDealsMax,
    required this.mode,
    required this.goStatus,
    required this.stop,
    required this.softStopHit,
    required this.fetchedAt,
  });

  factory PropStatus.fromJson(Map<String, dynamic> j) => PropStatus(
        timestamp:   j['timestamp']      ?? '',
        symbol:      j['symbol']         ?? '',
        balance:     (j['balance']       ?? 0).toDouble(),
        equity:      (j['equity']        ?? 0).toDouble(),
        openPnl:     (j['open_pnl']      ?? 0).toDouble(),
        closedPnl:   (j['closed_pnl']    ?? 0).toDouble(),
        dayPnl:      (j['day_pnl']       ?? 0).toDouble(),
        dayR:        (j['day_r']         ?? 0).toDouble(),
        riskMoney:   (j['risk_money']    ?? 0).toDouble(),
        dayCap:      (j['day_cap']       ?? 0).toDouble(),
        tradesUsed:  (j['trades_used']   ?? 0),
        tradesMax:   (j['trades_max']    ?? 0),
        tradesLeft:  (j['trades_left']   ?? 0),
        lossDeals:   (j['loss_deals']    ?? 0),
        lossDealsMax:(j['loss_deals_max']?? 0),
        mode:        j['mode']           ?? '',
        goStatus:    j['go_status']      ?? '',
        stop:        j['stop']           ?? false,
        softStopHit: j['soft_stop_hit']  ?? false,
        fetchedAt:   DateTime.now(),
      );

  Color get statusColor {
    if (stop) return const Color(0xFFFF3B30);
    if (dayR < 0) return const Color(0xFFFF9500);
    if (goStatus == 'TRADE OK') return const Color(0xFF34C759);
    return const Color(0xFF8E8E93);
  }

  String get rLabel {
    final sign = dayR >= 0 ? '+' : '';
    final soft = softStopHit ? '~' : '';
    return '$soft$sign${dayR.toStringAsFixed(2)}R';
  }
}

// ─────────────────────────────────────────────
// App
// ─────────────────────────────────────────────
class PropStatusApp extends StatelessWidget {
  const PropStatusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PropStatus',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0A0A0F),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF34C759),
          surface: Color(0xFF1C1C1E),
        ),
        textTheme: GoogleFonts.spaceMonoTextTheme(
          ThemeData.dark().textTheme,
        ),
      ),
      home: const MonitorScreen(),
    );
  }
}

// ─────────────────────────────────────────────
// Monitor Screen
// ─────────────────────────────────────────────
class MonitorScreen extends StatefulWidget {
  const MonitorScreen({super.key});

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen>
    with TickerProviderStateMixin {
  PropStatus? _status;
  String _error = '';
  bool _loading = true;
  int _staleCount = 0;
  String _serverUrl = 'http://192.168.1.100:8765';
  Timer? _timer;
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _loadUrl();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _loadUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('server_url');
    if (saved != null) setState(() => _serverUrl = saved);
    _startPolling();
  }

  Future<void> _saveUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server_url', url);
  }

  void _startPolling() {
    _fetch();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _fetch());
  }

  Future<void> _fetch() async {
    try {
      final uri = Uri.parse('$_serverUrl/prop_status.json');
      final resp = await http.get(uri).timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body);
        setState(() {
          _status     = PropStatus.fromJson(json);
          _staleCount = 0;
          _error      = '';
          _loading    = false;
        });
      } else {
        _handleError('HTTP ${resp.statusCode}');
      }
    } catch (e) {
      _handleError(e.toString());
    }
  }

  void _handleError(String msg) {
    setState(() {
      _staleCount++;
      _loading = false;
      if (_staleCount >= 5) _error = msg;
    });
  }

  // ── Settings dialog ──────────────────────────
  void _showSettings() {
    final ctrl = TextEditingController(text: _serverUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        title: Text('Server-Adresse',
            style: GoogleFonts.spaceMono(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Mac IP-Adresse + Port\nBeispiel: http://192.168.1.50:8765',
                style: GoogleFonts.spaceMono(
                    fontSize: 11, color: const Color(0xFF8E8E93))),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              style: GoogleFonts.spaceMono(color: Colors.white),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF2C2C2E),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Abbrechen',
                style: GoogleFonts.spaceMono(color: const Color(0xFF8E8E93))),
          ),
          TextButton(
            onPressed: () {
              final url = ctrl.text.trim().replaceAll(RegExp(r'/$'), '');
              setState(() => _serverUrl = url);
              _saveUrl(url);
              _startPolling();
              Navigator.pop(ctx);
            },
            child: Text('Speichern',
                style: GoogleFonts.spaceMono(
                    color: const Color(0xFF34C759))),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            Expanded(
              child: _loading
                  ? _buildLoading()
                  : _status == null
                      ? _buildNoData()
                      : _buildDashboard(_status!),
            ),
          ],
        ),
      ),
    );
  }

  // ── Top bar ───────────────────────────────────
  Widget _buildTopBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('PROP STATUS',
              style: GoogleFonts.spaceMono(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 3,
                  color: const Color(0xFF8E8E93))),
          Row(
            children: [
              // Connection dot
              AnimatedBuilder(
                animation: _pulseController,
                builder: (_, __) => Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _staleCount >= 5
                        ? const Color(0xFFFF3B30)
                        : Color.lerp(
                            const Color(0xFF34C759),
                            const Color(0xFF30D158),
                            _pulseController.value,
                          )!,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              GestureDetector(
                onTap: _showSettings,
                child: const Icon(Icons.tune,
                    color: Color(0xFF8E8E93), size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Loading ───────────────────────────────────
  Widget _buildLoading() => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(
                color: Color(0xFF34C759), strokeWidth: 2),
            const SizedBox(height: 20),
            Text('Verbinde mit Mac...',
                style: GoogleFonts.spaceMono(
                    color: const Color(0xFF8E8E93), fontSize: 13)),
          ],
        ),
      );

  // ── No data ───────────────────────────────────
  Widget _buildNoData() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off, color: Color(0xFF3A3A3C), size: 56),
              const SizedBox(height: 20),
              Text('Keine Verbindung',
                  style: GoogleFonts.spaceMono(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Text(_serverUrl,
                  style: GoogleFonts.spaceMono(
                      color: const Color(0xFF8E8E93), fontSize: 11)),
              const SizedBox(height: 8),
              if (_error.isNotEmpty)
                Text(_error,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.spaceMono(
                        color: const Color(0xFFFF3B30), fontSize: 11)),
              const SizedBox(height: 28),
              ElevatedButton.icon(
                onPressed: _showSettings,
                icon: const Icon(Icons.edit, size: 16),
                label: Text('IP ändern',
                    style: GoogleFonts.spaceMono(fontSize: 13)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1C1C1E),
                  foregroundColor: const Color(0xFF34C759),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
      );

  // ── Main dashboard ────────────────────────────
  Widget _buildDashboard(PropStatus s) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          const SizedBox(height: 8),
          _buildHeroCard(s),
          const SizedBox(height: 12),
          _buildGoCard(s),
          const SizedBox(height: 12),
          _buildPnLRow(s),
          const SizedBox(height: 12),
          _buildTradesRow(s),
          const SizedBox(height: 12),
          _buildAccountRow(s),
          const SizedBox(height: 12),
          _buildTimestamp(s),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ── Hero R card ───────────────────────────────
  Widget _buildHeroCard(PropStatus s) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: s.statusColor.withOpacity(0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: s.statusColor.withOpacity(0.1),
            blurRadius: 24,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        children: [
          Text(s.symbol,
              style: GoogleFonts.spaceMono(
                  fontSize: 12,
                  letterSpacing: 4,
                  color: const Color(0xFF8E8E93))),
          const SizedBox(height: 8),
          Text(s.rLabel,
              style: GoogleFonts.spaceMono(
                fontSize: 52,
                fontWeight: FontWeight.bold,
                color: s.statusColor,
                height: 1,
              )).animate().fadeIn(duration: 300.ms).scale(begin: const Offset(0.95, 0.95)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: s.statusColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(s.mode,
                style: GoogleFonts.spaceMono(
                    fontSize: 12,
                    letterSpacing: 2,
                    color: s.statusColor,
                    fontWeight: FontWeight.bold)),
          ),
          if (s.softStopHit) ...[
            const SizedBox(height: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFFF9500).withOpacity(0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text('SOFT-STOP AKTIV',
                  style: GoogleFonts.spaceMono(
                      fontSize: 10,
                      letterSpacing: 1.5,
                      color: const Color(0xFFFF9500))),
            ),
          ],
        ],
      ),
    );
  }

  // ── GO card ───────────────────────────────────
  Widget _buildGoCard(PropStatus s) {
    final Color goColor = s.stop
        ? const Color(0xFFFF3B30)
        : s.goStatus == 'TRADE OK'
            ? const Color(0xFF34C759)
            : const Color(0xFFFF9500);
    final String goEmoji =
        s.stop ? '🔴' : s.goStatus == 'TRADE OK' ? '🟢' : '🟡';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 24),
      decoration: BoxDecoration(
        color: goColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: goColor.withOpacity(0.4), width: 1.5),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(goEmoji, style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 12),
          Text(s.goStatus,
              style: GoogleFonts.spaceMono(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                  color: goColor)),
        ],
      ),
    );
  }

  // ── PnL row ───────────────────────────────────
  Widget _buildPnLRow(PropStatus s) {
    return Row(
      children: [
        Expanded(child: _buildStatCard('DAY PnL', _fmtPnl(s.dayPnl),
            _pnlColor(s.dayPnl))),
        const SizedBox(width: 10),
        Expanded(child: _buildStatCard('OPEN PnL', _fmtPnl(s.openPnl),
            _pnlColor(s.openPnl))),
      ],
    );
  }

  // ── Trades row ────────────────────────────────
  Widget _buildTradesRow(PropStatus s) {
    return Row(
      children: [
        Expanded(
          child: _buildProgressCard(
            'TRADES',
            '${s.tradesUsed} / ${s.tradesMax}',
            s.tradesUsed / (s.tradesMax > 0 ? s.tradesMax : 1),
            s.tradesLeft == 0 ? const Color(0xFFFF3B30) : const Color(0xFF34C759),
            '${s.tradesLeft} übrig',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildProgressCard(
            'VERLUSTE',
            '${s.lossDeals} / ${s.lossDealsMax}',
            s.lossDeals / (s.lossDealsMax > 0 ? s.lossDealsMax : 1),
            s.lossDeals >= s.lossDealsMax
                ? const Color(0xFFFF3B30)
                : const Color(0xFFFF9500),
            s.lossDeals >= s.lossDealsMax ? 'LIMIT!' : 'noch ${s.lossDealsMax - s.lossDeals}',
          ),
        ),
      ],
    );
  }

  // ── Account row ───────────────────────────────
  Widget _buildAccountRow(PropStatus s) {
    return Row(
      children: [
        Expanded(child: _buildStatCard(
            'BALANCE', s.balance.toStringAsFixed(2), Colors.white)),
        const SizedBox(width: 10),
        Expanded(child: _buildStatCard(
            'EQUITY', s.equity.toStringAsFixed(2), Colors.white)),
      ],
    );
  }

  // ── Timestamp ─────────────────────────────────
  Widget _buildTimestamp(PropStatus s) {
    final ts = s.timestamp
        .replaceAll('T', '  ')
        .replaceAll('Z', ' UTC');
    final staleSecs = DateTime.now().difference(s.fetchedAt).inSeconds;
    final staleStr = staleSecs < 60 ? '${staleSecs}s ago' : '${staleSecs ~/ 60}m ago';

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('🕐  $ts',
            style: GoogleFonts.spaceMono(
                fontSize: 10, color: const Color(0xFF3A3A3C))),
        Text(staleStr,
            style: GoogleFonts.spaceMono(
                fontSize: 10, color: const Color(0xFF3A3A3C))),
      ],
    );
  }

  // ── Stat card ─────────────────────────────────
  Widget _buildStatCard(String label, String value, Color valueColor) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: GoogleFonts.spaceMono(
                  fontSize: 9,
                  letterSpacing: 2,
                  color: const Color(0xFF8E8E93))),
          const SizedBox(height: 6),
          Text(value,
              style: GoogleFonts.spaceMono(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: valueColor)),
        ],
      ),
    );
  }

  // ── Progress card ─────────────────────────────
  Widget _buildProgressCard(String label, String value, double progress,
      Color color, String sub) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: GoogleFonts.spaceMono(
                  fontSize: 9,
                  letterSpacing: 2,
                  color: const Color(0xFF8E8E93))),
          const SizedBox(height: 6),
          Text(value,
              style: GoogleFonts.spaceMono(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: color)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              backgroundColor: const Color(0xFF2C2C2E),
              valueColor: AlwaysStoppedAnimation<Color>(color),
              minHeight: 4,
            ),
          ),
          const SizedBox(height: 4),
          Text(sub,
              style: GoogleFonts.spaceMono(
                  fontSize: 10, color: color.withOpacity(0.7))),
        ],
      ),
    );
  }

  // ── Helpers ───────────────────────────────────
  String _fmtPnl(double v) =>
      '${v >= 0 ? '+' : ''}${v.toStringAsFixed(2)}';

  Color _pnlColor(double v) => v > 0
      ? const Color(0xFF34C759)
      : v < 0
          ? const Color(0xFFFF3B30)
          : const Color(0xFF8E8E93);
}
