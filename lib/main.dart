import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_v2ray/flutter_v2ray.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zxing2/qrcode.dart' as zxing;

void main() {
  runApp(MaterialApp(
    title: 'DP NET',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.teal,
        brightness: Brightness.dark,
      ),
      useMaterial3: true,
    ),
    home: const VpnHomePage(),
  ));
}

// Profile Name နောက်တွင် တွဲပါတတ်သော Data လက်ကျန်နှင့် ရက်စွဲစာသားများကို ဖယ်ထုတ်ခြင်း
String cleanProfileTitle(String raw) {
  String s = raw.trim();
  if (s.isEmpty) return s;

  s = s.split(RegExp(r'[\r\n|｜•·]')).first.trim();

  final emojiMatch = RegExp(r'[📊⏳📅📦🔋⬆️⬇️🔁♾🕒⏰📆💾📈📉]').firstMatch(s);
  if (emojiMatch != null && emojiMatch.start > 0) {
    s = s.substring(0, emojiMatch.start).trim();
  }

  s = s.replaceAll(
    RegExp(
      r'[\(\[\{][^)\]\}]*(?:gb|mb|kb|tb|day|days|left|exp|expire|unlimited|ရက်|%|/\s*\d)[^)\]\}]*[\)\]\}]',
      caseSensitive: false,
    ),
    '',
  );

  s = s.replaceAll(
    RegExp(
      r'([\s\-–—_,:/]+(\d+(\.\d+)?\s*(tb|gb|mb|kb|b|d|day|days|hr|hrs|h|ရက်)\b|unlimited|expired|remaining|left|used|total|\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d+(\.\d+)?\s*/\s*\d+(\.\d+)?\s*(tb|gb|mb|kb)?))+$',
      caseSensitive: false,
    ),
    '',
  );

  s = s.replaceAll(RegExp(r'^[\s\-–—_:,/|]+|[\s\-–—_:,/|]+$'), '').trim();

  return s.isNotEmpty ? s : raw.trim();
}

String formatCountryCode(String code) {
  final c = code.trim().toUpperCase();
  switch (c) {
    case 'SG':
      return 'SG';
    case 'TH':
      return 'Thai';
    case 'GB':
      return 'UK';
    case 'JP':
      return 'JP';
    case 'US':
      return 'US';
    case 'HK':
      return 'HK';
    case 'KR':
      return 'KR';
    case 'DE':
      return 'DE';
    case 'NL':
      return 'NL';
    case 'VN':
      return 'VN';
    case 'MY':
      return 'MY';
    case 'ID':
      return 'ID';
    case 'IN':
      return 'IN';
    case 'TW':
      return 'TW';
    case 'FR':
      return 'FR';
    case 'CA':
      return 'CA';
    case 'AU':
      return 'AU';
    case 'MM':
      return 'MM';
    default:
      return c;
  }
}

String detectCountryFromText(String text) {
  if (text.trim().isEmpty) return "";
  final t = text;
  final lower = text.toLowerCase();

  if (t.contains('🇸🇬') ||
      lower.contains('singapore') ||
      RegExp(r'(^|[^a-z])sg([^a-z]|$)').hasMatch(lower)) {
    return 'SG';
  }
  if (t.contains('🇹🇭') ||
      lower.contains('thailand') ||
      lower.contains('thai') ||
      lower.contains('bangkok') ||
      RegExp(r'(^|[^a-z])(th|bkk)([^a-z]|$)').hasMatch(lower)) {
    return 'Thai';
  }
  if (t.contains('🇯🇵') ||
      lower.contains('japan') ||
      lower.contains('tokyo') ||
      lower.contains('osaka') ||
      RegExp(r'(^|[^a-z])jp([^a-z]|$)').hasMatch(lower)) {
    return 'JP';
  }
  if (t.contains('🇺🇸') ||
      lower.contains('united states') ||
      lower.contains('america') ||
      RegExp(r'(^|[^a-z])(us|usa)([^a-z]|$)').hasMatch(lower)) {
    return 'US';
  }
  if (t.contains('🇭🇰') ||
      lower.contains('hong kong') ||
      lower.contains('hongkong') ||
      RegExp(r'(^|[^a-z])hk([^a-z]|$)').hasMatch(lower)) {
    return 'HK';
  }
  if (t.contains('🇬🇧') ||
      lower.contains('united kingdom') ||
      lower.contains('london') ||
      RegExp(r'(^|[^a-z])uk([^a-z]|$)').hasMatch(lower)) {
    return 'UK';
  }
  if (t.contains('🇩🇪') ||
      lower.contains('germany') ||
      lower.contains('frankfurt') ||
      RegExp(r'(^|[^a-z])de([^a-z]|$)').hasMatch(lower)) {
    return 'DE';
  }
  if (t.contains('🇰🇷') ||
      lower.contains('korea') ||
      lower.contains('seoul') ||
      RegExp(r'(^|[^a-z])kr([^a-z]|$)').hasMatch(lower)) {
    return 'KR';
  }
  if (t.contains('🇳🇱') ||
      lower.contains('netherlands') ||
      lower.contains('amsterdam') ||
      RegExp(r'(^|[^a-z])nl([^a-z]|$)').hasMatch(lower)) {
    return 'NL';
  }
  if (t.contains('🇻🇳') ||
      lower.contains('vietnam') ||
      RegExp(r'(^|[^a-z])vn([^a-z]|$)').hasMatch(lower)) {
    return 'VN';
  }
  if (t.contains('🇲🇾') || lower.contains('malaysia')) {
    return 'MY';
  }
  if (t.contains('🇮🇳') || lower.contains('india') || lower.contains('mumbai')) {
    return 'IN';
  }
  if (t.contains('🇮🇩') ||
      lower.contains('indonesia') ||
      lower.contains('jakarta')) {
    return 'ID';
  }
  if (t.contains('🇹🇼') || lower.contains('taiwan') || lower.contains('taipei')) {
    return 'TW';
  }
  if (t.contains('🇦🇺') ||
      lower.contains('australia') ||
      lower.contains('sydney')) {
    return 'AU';
  }
  if (t.contains('🇫🇷') || lower.contains('france') || lower.contains('paris')) {
    return 'FR';
  }
  if (t.contains('🇨🇦') || lower.contains('canada') || lower.contains('toronto')) {
    return 'CA';
  }
  return "";
}

class SubscriptionProfile {
  final String id;
  String customName;
  String url;
  String rawBody;
  String? userInfoHeader;
  String? titleHeader;
  String firstRemark;

  SubscriptionProfile({
    required this.id,
    this.customName = "",
    required this.url,
    this.rawBody = "",
    this.userInfoHeader,
    this.titleHeader,
    this.firstRemark = "",
  });

  bool get isDirectKey {
    final trimmed = url.trim().toLowerCase();
    return !(trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('ssconf://'));
  }

  String get autoName {
    if (titleHeader != null && titleHeader!.trim().isNotEmpty) {
      final trimmed = titleHeader!.trim();
      if (trimmed.startsWith('base64:')) {
        try {
          final b64 = trimmed.substring(7).trim();
          final decoded = utf8.decode(base64.decode(base64.normalize(b64)));
          final cleaned = cleanProfileTitle(decoded);
          if (cleaned.isNotEmpty) return cleaned;
        } catch (_) {}
      }
      try {
        final decoded = Uri.decodeComponent(trimmed);
        final cleaned = cleanProfileTitle(decoded);
        if (cleaned.isNotEmpty) return cleaned;
      } catch (_) {
        final cleaned = cleanProfileTitle(trimmed);
        if (cleaned.isNotEmpty) return cleaned;
      }
    }

    if (firstRemark.trim().isNotEmpty) {
      final cleaned = cleanProfileTitle(firstRemark);
      if (cleaned.isNotEmpty) return cleaned;
    }

    final uri = Uri.tryParse(url.trim());
    if (uri != null) {
      if (uri.fragment.trim().isNotEmpty) {
        try {
          return cleanProfileTitle(Uri.decodeComponent(uri.fragment.trim()));
        } catch (_) {
          return cleanProfileTitle(uri.fragment.trim());
        }
      }
      if (uri.pathSegments.isNotEmpty && uri.pathSegments.last.isNotEmpty) {
        return cleanProfileTitle(uri.pathSegments.last);
      }
    }

    return "Profile #${id.substring(id.length - 4)}";
  }

  String get displayName {
    if (customName.trim().isNotEmpty) return customName.trim();
    return autoName;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customName': customName,
        'url': url,
        'rawBody': rawBody,
        'userInfoHeader': userInfoHeader,
        'titleHeader': titleHeader,
        'firstRemark': firstRemark,
      };

  factory SubscriptionProfile.fromJson(Map<String, dynamic> json) {
    return SubscriptionProfile(
      id: json['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      customName: json['customName'] ?? "",
      url: json['url'] ?? "",
      rawBody: json['rawBody'] ?? "",
      userInfoHeader: json['userInfoHeader'],
      titleHeader: json['titleHeader'],
      firstRemark: json['firstRemark'] ?? "",
    );
  }
}

class SubscriptionStats {
  final int upload;
  final int download;
  final int total;
  final int expire;

  SubscriptionStats({
    required this.upload,
    required this.download,
    required this.total,
    required this.expire,
  });

  int get used => upload + download;
  int get remaining => total > 0 ? (total - used).clamp(0, total) : 0;
}

class ServerNode {
  final String rawLink;
  final String remark;
  final String protocol;
  final String host;
  final String configJson;
  String countryLabel;
  int? pingMs;
  bool isPinging;

  ServerNode({
    required this.rawLink,
    required this.remark,
    required this.protocol,
    required this.host,
    required this.configJson,
    this.countryLabel = "",
    this.pingMs,
    this.isPinging = false,
  });
}

// 100% Offline Pure-Dart QR Image Decoder
Future<String?> decodeQrFromImageFile(XFile imageFile) async {
  final bytes = await imageFile.readAsBytes();
  final img.Image? decoded = img.decodeImage(bytes);
  if (decoded == null) return null;

  final int w = decoded.width;
  final int h = decoded.height;
  final normalPixels = Int32List(w * h);
  final invertedPixels = Int32List(w * h);

  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final p = decoded.getPixel(x, y);
      final r = p.r.toInt().clamp(0, 255);
      final g = p.g.toInt().clamp(0, 255);
      final b = p.b.toInt().clamp(0, 255);
      final idx = y * w + x;
      normalPixels[idx] = (0xFF << 24) | (r << 16) | (g << 8) | b;
      invertedPixels[idx] =
          (0xFF << 24) | ((255 - r) << 16) | ((255 - g) << 8) | (255 - b);
    }
  }

  for (final px in [normalPixels, invertedPixels]) {
    try {
      final source = zxing.RGBLuminanceSource(w, h, px);
      final bitmap = zxing.BinaryBitmap(zxing.HybridBinarizer(source));
      final result = zxing.QRCodeReader().decode(bitmap);
      if (result.text.trim().isNotEmpty) {
        return result.text.trim();
      }
    } catch (_) {}

    try {
      final source = zxing.RGBLuminanceSource(w, h, px);
      final bitmap = zxing.BinaryBitmap(zxing.GlobalHistogramBinarizer(source));
      final result = zxing.QRCodeReader().decode(bitmap);
      if (result.text.trim().isNotEmpty) {
        return result.text.trim();
      }
    } catch (_) {}
  }
  return null;
}

class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
  );
  bool _isCompleted = false;
  bool _isScanningGallery = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleRawCode(String? rawValue) {
    if (_isCompleted) return;
    final cleaned = rawValue?.trim() ?? "";
    if (cleaned.isEmpty) return;
    _isCompleted = true;
    Navigator.of(context).pop(cleaned);
  }

  Future<void> _scanFromGallery() async {
    if (_isScanningGallery || _isCompleted) return;
    setState(() => _isScanningGallery = true);
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(source: ImageSource.gallery);
      if (image == null) return;

      final qrText = await decodeQrFromImageFile(image);
      if (qrText != null && qrText.isNotEmpty) {
        _handleRawCode(qrText);
        return;
      }

      if (mounted && !_isCompleted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("ရွေးချယ်ထားသော ပုံထဲတွင် QR Code ရှာမတွေ့ပါ"),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      if (mounted && !_isCompleted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("ပုံဖတ်၍မရပါ: $e"),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isScanningGallery = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text("Scan QR Code"),
        backgroundColor: Colors.black87,
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_on),
            tooltip: "Flashlight",
            onPressed: () => _controller.toggleTorch(),
          ),
          IconButton(
            icon: const Icon(Icons.cameraswitch),
            tooltip: "Switch Camera",
            onPressed: () => _controller.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            errorBuilder: (context, error, child) {
              final detail =
                  error.errorDetails?.message ?? error.errorCode.name;
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.videocam_off,
                          size: 48, color: Colors.amber),
                      const SizedBox(height: 12),
                      const Text(
                        "Camera QR Scanner စတင်၍မရပါ",
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        detail,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade400),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        "အောက်ပါခလုတ်မှတစ်ဆင့် Gallery ထဲက QR ပုံကို တိုက်ရိုက်ရွေးထည့်နိုင်ပါသည်",
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ),
              );
            },
            onDetect: (capture) {
              for (final barcode in capture.barcodes) {
                if (barcode.rawValue != null &&
                    barcode.rawValue!.trim().isNotEmpty) {
                  _handleRawCode(barcode.rawValue);
                  break;
                }
              }
            },
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.tealAccent, width: 3),
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 36,
            child: Column(
              children: [
                const Text(
                  "3X-UI / VLESS / VMess / Outline QR Code ကို ချိန်ပါ",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    shadows: [Shadow(blurRadius: 6, color: Colors.black)],
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _isScanningGallery ? null : _scanFromGallery,
                  icon: _isScanningGallery
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.photo_library),
                  label: const Text("Gallery မှ QR ပုံရွေးမည်"),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class VpnHomePage extends StatefulWidget {
  const VpnHomePage({super.key});

  @override
  State<VpnHomePage> createState() => _VpnHomePageState();
}

class _VpnHomePageState extends State<VpnHomePage> {
  late final FlutterV2ray flutterV2ray;
  V2RayStatus currentStatus = V2RayStatus();

  List<SubscriptionProfile> subscriptions = [];
  int activeSubIndex = 0;

  SubscriptionStats? activeStats;
  List<ServerNode> serverList = [];
  int selectedServerIndex = 0;

  Map<String, String> hostCountryCache = {};
  final Set<String> _warnedProfileIds = {};
  bool isLoading = false;
  String errorMsg = "";

  @override
  void initState() {
    super.initState();
    flutterV2ray = FlutterV2ray(
      onStatusChanged: (status) {
        if (mounted) {
          setState(() => currentStatus = status);
        }
      },
    );
    _initApp();
  }

  Future<void> _initApp() async {
    await flutterV2ray.initializeV2Ray(
      notificationIconResourceType: "mipmap",
      notificationIconResourceName: "ic_launcher",
    );

    final prefs = await SharedPreferences.getInstance();
    final savedListJson = prefs.getString('subscriptions_list');
    final savedIndex = prefs.getInt('active_sub_index') ?? 0;
    final savedCountriesJson = prefs.getString('host_country_cache');

    if (savedCountriesJson != null && savedCountriesJson.isNotEmpty) {
      try {
        final Map<String, dynamic> decodedMap = jsonDecode(savedCountriesJson);
        hostCountryCache =
            decodedMap.map((k, v) => MapEntry(k, v.toString()));
      } catch (_) {}
    }

    if (savedListJson != null && savedListJson.isNotEmpty) {
      try {
        final List<dynamic> decoded = jsonDecode(savedListJson);
        subscriptions =
            decoded.map((e) => SubscriptionProfile.fromJson(e)).toList();
      } catch (_) {}
    }

    if (subscriptions.isNotEmpty) {
      activeSubIndex = savedIndex.clamp(0, subscriptions.length - 1);
      _loadActiveSubscriptionFromCache();
      if (!subscriptions[activeSubIndex].isDirectKey) {
        await refreshActiveSubscription();
      }
      if (mounted) {
        await _checkLowBalanceAndShowAlert();
      }
    }
  }

  // လက်ကျန် Data 1 GB အောက် (သို့) သက်တမ်း ၃ ရက်အောက် ကျန်ရှိပါက သတိပေးချက်ပြသခြင်း
  Future<void> _checkLowBalanceAndShowAlert() async {
    if (!mounted || subscriptions.isEmpty) return;

    const int oneGbBytes = 1024 * 1024 * 1024; // 1 GB
    final List<String> warnings = [];

    // Active profile ကို ဦးစားပေးစစ်ဆေးပြီး ကျန် profile များကိုပါ ဆက်စစ်မည်
    final orderedIndices = <int>[
      activeSubIndex,
      for (int i = 0; i < subscriptions.length; i++)
        if (i != activeSubIndex) i,
    ];

    for (final idx in orderedIndices) {
      final sub = subscriptions[idx];
      if (sub.isDirectKey || _warnedProfileIds.contains(sub.id)) continue;
      if (sub.userInfoHeader == null || sub.userInfoHeader!.trim().isEmpty) {
        continue;
      }

      final stats = _parseUserInfoHeader(sub.userInfoHeader);
      final bool isLowData = stats.total > 0 && stats.remaining < oneGbBytes;

      bool isExpiringSoon = false;
      String expireReason = "";

      if (stats.expire > 0) {
        final expireDt =
            DateTime.fromMillisecondsSinceEpoch(stats.expire * 1000);
        final diff = expireDt.difference(DateTime.now());
        if (diff.isNegative) {
          isExpiringSoon = true;
          expireReason = "သက်တမ်းကုန်ဆုံးနေပါပြီ";
        } else if (diff.inDays < 3) {
          isExpiringSoon = true;
          final daysLeft = diff.inDays;
          final hoursLeft = diff.inHours % 24;
          if (daysLeft > 0) {
            expireReason =
                "ကျန်ရှိရက်: $daysLeft ရက် ($hoursLeft နာရီ) သာ ကျန်ပါတော့သည်";
          } else {
            expireReason =
                "ကျန်ရှိချိန်: $hoursLeft နာရီသာ ကျန်ပါတော့သည်";
          }
        }
      }

      if (isLowData || isExpiringSoon) {
        _warnedProfileIds.add(sub.id);
        final details = <String>[];
        if (isLowData) {
          details.add(
              "• လက်ကျန် Data: ${_formatBytes(stats.remaining)} (1 GB အောက်)");
        }
        if (isExpiringSoon) {
          details.add("• $expireReason");
        }
        warnings.add("${sub.displayName}\n${details.join('\n')}");
      }
    }

    if (warnings.isEmpty || !mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Colors.amber,
          size: 42,
        ),
        title: const Text(
          "သတိပေးချက်",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "အောက်ပါ Account တွင် Data လက်ကျန် သို့မဟုတ် သက်တမ်းရက် နည်းပါးနေပါသည်-",
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              ...warnings.map(
                (w) => Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withAlpha(28),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.amber.withAlpha(110)),
                  ),
                  child: Text(
                    w,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text("နားလည်ပါပြီ"),
          ),
        ],
      ),
    );
  }

  Future<void> _saveSubscriptionsToStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(subscriptions.map((e) => e.toJson()).toList());
    await prefs.setString('subscriptions_list', encoded);
    await prefs.setInt('active_sub_index', activeSubIndex);
  }

  Future<void> _saveCountryCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('host_country_cache', jsonEncode(hostCountryCache));
  }

  String _decodeBase64Flexible(String input) {
    String normalized =
        input.trim().replaceAll('-', '+').replaceAll('_', '/');
    return utf8.decode(base64.decode(base64.normalize(normalized)));
  }

  String _injectStatsConfig(String rawConfig) {
    try {
      final Map<String, dynamic> cfg = jsonDecode(rawConfig);
      cfg['stats'] = cfg['stats'] ?? {};
      cfg['policy'] = {
        'levels': {
          '0': {
            'statsUserUplink': true,
            'statsUserDownlink': true,
          }
        },
        'system': {
          'statsInboundUplink': true,
          'statsInboundDownlink': true,
          'statsOutboundUplink': true,
          'statsOutboundDownlink': true,
        }
      };
      return jsonEncode(cfg);
    } catch (_) {
      return rawConfig;
    }
  }

  ServerNode? _parseOutlineOrSsLink(String cleanLink) {
    try {
      String raw = cleanLink.substring(5).trim();
      String remark = "";
      final hashIdx = raw.indexOf('#');
      if (hashIdx != -1) {
        try {
          remark = Uri.decodeComponent(raw.substring(hashIdx + 1).trim());
        } catch (_) {
          remark = raw.substring(hashIdx + 1).trim();
        }
        raw = raw.substring(0, hashIdx);
      }

      if (!raw.contains('@')) {
        raw = _decodeBase64Flexible(raw);
      }

      final atIdx = raw.lastIndexOf('@');
      if (atIdx == -1) return null;

      String userInfo = raw.substring(0, atIdx);
      String hostPort = raw.substring(atIdx + 1);

      final slashIdx = hostPort.indexOf('/');
      if (slashIdx != -1) hostPort = hostPort.substring(0, slashIdx);
      final qIdx = hostPort.indexOf('?');
      if (qIdx != -1) hostPort = hostPort.substring(0, qIdx);

      if (!userInfo.contains(':')) {
        userInfo = _decodeBase64Flexible(userInfo);
      }

      final colonUser = userInfo.indexOf(':');
      if (colonUser == -1) return null;
      final method = userInfo.substring(0, colonUser).trim();
      final password = userInfo.substring(colonUser + 1).trim();

      String host = "";
      int port = 8388;
      if (hostPort.startsWith('[')) {
        final endBracket = hostPort.indexOf(']');
        if (endBracket == -1) return null;
        host = hostPort.substring(1, endBracket);
        final portStr = hostPort.substring(endBracket + 1).replaceFirst(':', '');
        port = int.tryParse(portStr) ?? 8388;
      } else {
        final lastColon = hostPort.lastIndexOf(':');
        if (lastColon == -1) return null;
        host = hostPort.substring(0, lastColon).trim();
        port = int.tryParse(hostPort.substring(lastColon + 1).trim()) ?? 8388;
      }

      if (remark.isEmpty) {
        remark = "Outline ($host:$port)";
      }

      final detectedCountry = detectCountryFromText(remark).isNotEmpty
          ? detectCountryFromText(remark)
          : (hostCountryCache[host] ?? "");

      final stdUserB64 = base64Encode(utf8.encode('$method:$password'));
      final normalizedSs =
          "ss://$stdUserB64@$host:$port#${Uri.encodeComponent(remark)}";

      try {
        final v2 = FlutterV2ray.parseFromURL(normalizedSs);
        return ServerNode(
          rawLink: cleanLink,
          remark: v2.remark.isNotEmpty ? v2.remark : remark,
          protocol: "OUTLINE",
          host: host,
          countryLabel: detectedCountry,
          configJson: v2.getFullConfiguration(),
        );
      } catch (_) {
        final fallbackCfg = jsonEncode({
          "log": {"loglevel": "warning"},
          "inbounds": [
            {
              "tag": "socks",
              "port": 10808,
              "listen": "127.0.0.1",
              "protocol": "socks",
              "settings": {"auth": "noauth", "udp": true, "userLevel": 8},
              "sniffing": {
                "enabled": true,
                "destOverride": ["http", "tls"]
              }
            }
          ],
          "outbounds": [
            {
              "tag": "proxy",
              "protocol": "shadowsocks",
              "settings": {
                "servers": [
                  {
                    "address": host,
                    "port": port,
                    "method": method,
                    "password": password,
                    "uot": true
                  }
                ]
              }
            },
            {"tag": "direct", "protocol": "freedom"},
            {"tag": "block", "protocol": "blackhole"}
          ],
          "routing": {
            "domainStrategy": "AsIs",
            "rules": [
              {
                "type": "field",
                "ip": [
                  "127.0.0.0/8",
                  "10.0.0.0/8",
                  "172.16.0.0/12",
                  "192.168.0.0/16"
                ],
                "outboundTag": "direct"
              }
            ]
          }
        });

        return ServerNode(
          rawLink: cleanLink,
          remark: remark,
          protocol: "OUTLINE",
          host: host,
          countryLabel: detectedCountry,
          configJson: fallbackCfg,
        );
      }
    } catch (_) {
      return null;
    }
  }

  String _convertOutlineDynamicBodyToSs(String body, String originalUrl) {
    final trimmed = body.trim();
    if (trimmed.startsWith('ss://')) return trimmed;

    String remark = "";
    final uri = Uri.tryParse(originalUrl);
    if (uri != null && uri.fragment.isNotEmpty) {
      try {
        remark = Uri.decodeComponent(uri.fragment);
      } catch (_) {
        remark = uri.fragment;
      }
    }

    try {
      final Map<String, dynamic> j = jsonDecode(trimmed);
      final server = j['server']?.toString() ?? '';
      final port = j['server_port']?.toString() ?? '';
      final method = j['method']?.toString() ?? 'chacha20-ietf-poly1305';
      final password = j['password']?.toString() ?? '';
      if (server.isNotEmpty && port.isNotEmpty && password.isNotEmpty) {
        final b64 = base64Encode(utf8.encode('$method:$password'));
        final tag = remark.isNotEmpty ? remark : "Outline ($server)";
        return "ss://$b64@$server:$port#${Uri.encodeComponent(tag)}";
      }
    } catch (_) {
      final map = <String, String>{};
      for (final line in LineSplitter.split(trimmed)) {
        final idx = line.indexOf(':');
        if (idx != -1) {
          final k = line.substring(0, idx).trim();
          final v = line
              .substring(idx + 1)
              .trim()
              .replaceAll('"', '')
              .replaceAll("'", '');
          map[k] = v;
        }
      }
      final server = map['server'] ?? '';
      final port = map['server_port'] ?? '';
      final method = map['method'] ?? 'chacha20-ietf-poly1305';
      final password = map['password'] ?? '';
      if (server.isNotEmpty && port.isNotEmpty && password.isNotEmpty) {
        final b64 = base64Encode(utf8.encode('$method:$password'));
        final tag = remark.isNotEmpty ? remark : "Outline ($server)";
        return "ss://$b64@$server:$port#${Uri.encodeComponent(tag)}";
      }
    }
    return trimmed;
  }

  String _extractHostFromLink(String cleanLink) {
    final lower = cleanLink.toLowerCase();
    try {
      if (lower.startsWith('vmess://')) {
        final decoded = _decodeBase64Flexible(cleanLink.substring(8));
        final Map<String, dynamic> m = jsonDecode(decoded);
        return (m['add'] ?? '').toString().trim();
      }
      final uri = Uri.tryParse(cleanLink);
      return uri?.host ?? "";
    } catch (_) {
      return "";
    }
  }

  ServerNode? _parseSingleLink(String line) {
    final cleanLink = line.trim();
    if (cleanLink.isEmpty) return null;
    final lower = cleanLink.toLowerCase();

    if (lower.startsWith('ss://')) {
      return _parseOutlineOrSsLink(cleanLink);
    }

    if (lower.startsWith('vless://') ||
        lower.startsWith('vmess://') ||
        lower.startsWith('trojan://')) {
      try {
        final v2rayUrl = FlutterV2ray.parseFromURL(cleanLink);
        final proto = cleanLink.split('://').first.toUpperCase();
        final host = _extractHostFromLink(cleanLink);
        final remark = v2rayUrl.remark.isNotEmpty ? v2rayUrl.remark : proto;
        final country = detectCountryFromText(remark).isNotEmpty
            ? detectCountryFromText(remark)
            : (hostCountryCache[host] ?? "");

        return ServerNode(
          rawLink: cleanLink,
          remark: remark,
          protocol: proto,
          host: host,
          countryLabel: country,
          configJson: v2rayUrl.getFullConfiguration(),
        );
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<void> _resolveMissingServerCountries(List<ServerNode> nodes) async {
    bool cacheUpdated = false;
    for (final node in nodes) {
      if (node.countryLabel.isNotEmpty || node.host.isEmpty) continue;

      if (hostCountryCache.containsKey(node.host)) {
        node.countryLabel = hostCountryCache[node.host]!;
        continue;
      }

      try {
        final resp = await http
            .get(Uri.parse(
                'http://ip-api.com/json/${Uri.encodeComponent(node.host)}?fields=status,countryCode'))
            .timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body);
          if (data['status'] == 'success' && data['countryCode'] != null) {
            final formatted =
                formatCountryCode(data['countryCode'].toString());
            if (formatted.isNotEmpty) {
              hostCountryCache[node.host] = formatted;
              node.countryLabel = formatted;
              cacheUpdated = true;
              if (mounted) setState(() {});
            }
          }
        }
      } catch (_) {}
    }
    if (cacheUpdated) {
      await _saveCountryCache();
    }
  }

  SubscriptionStats _parseUserInfoHeader(String? header) {
    if (header == null || header.trim().isEmpty) {
      return SubscriptionStats(upload: 0, download: 0, total: 0, expire: 0);
    }

    int upload = 0;
    int download = 0;
    int total = 0;
    int expire = 0;

    for (final part in header.split(';')) {
      final kv = part.trim().split('=');
      if (kv.length == 2) {
        final key = kv[0].trim().toLowerCase();
        final val = int.tryParse(kv[1].trim()) ?? 0;
        if (key == 'upload') upload = val;
        if (key == 'download') download = val;
        if (key == 'total') total = val;
        if (key == 'expire') expire = val;
      }
    }

    return SubscriptionStats(
      upload: upload,
      download: download,
      total: total,
      expire: expire,
    );
  }

  void _loadActiveSubscriptionFromCache() {
    if (subscriptions.isEmpty) {
      setState(() {
        activeStats = null;
        serverList = [];
        selectedServerIndex = 0;
        errorMsg = "";
      });
      return;
    }

    final sub = subscriptions[activeSubIndex];
    String sourceText =
        sub.rawBody.trim().isNotEmpty ? sub.rawBody.trim() : sub.url.trim();

    String decodedLinks = sourceText;
    if (!sourceText.contains('://')) {
      try {
        decodedLinks = _decodeBase64Flexible(sourceText);
      } catch (_) {}
    }

    final lines = LineSplitter.split(decodedLinks)
        .where((line) => line.trim().isNotEmpty)
        .toList();

    final List<ServerNode> parsed = [];
    for (final line in lines) {
      final node = _parseSingleLink(line);
      if (node != null) {
        parsed.add(node);
      }
    }

    if (parsed.isNotEmpty) {
      sub.firstRemark = parsed.first.remark;
    }

    setState(() {
      activeStats =
          sub.isDirectKey ? null : _parseUserInfoHeader(sub.userInfoHeader);
      serverList = parsed;
      selectedServerIndex = 0;
      errorMsg = (sourceText.isNotEmpty && serverList.isEmpty)
          ? "ထည့်သွင်းထားသော Link / Key မှန်ကန်မှု မရှိပါ"
          : "";
    });

    if (parsed.isNotEmpty) {
      _resolveMissingServerCountries(parsed);
    }
  }

  Future<void> refreshActiveSubscription() async {
    if (subscriptions.isEmpty) return;
    final sub = subscriptions[activeSubIndex];

    if (sub.isDirectKey) {
      sub.rawBody = sub.url.trim();
      sub.userInfoHeader = null;
      sub.titleHeader = null;
      _loadActiveSubscriptionFromCache();
      await _saveSubscriptionsToStorage();
      return;
    }

    setState(() {
      isLoading = true;
      errorMsg = "";
    });

    try {
      String fetchUrl = sub.url.trim();
      final bool isSsConf = fetchUrl.toLowerCase().startsWith('ssconf://');
      if (isSsConf) {
        fetchUrl = 'https://${fetchUrl.substring(9)}';
      }

      final response = await http.get(
        Uri.parse(fetchUrl),
        headers: {'User-Agent': 'v2rayNG/1.8.5'},
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        String bodyText = response.body;
        if (isSsConf) {
          bodyText = _convertOutlineDynamicBodyToSs(bodyText, sub.url.trim());
        }
        sub.rawBody = bodyText;
        sub.userInfoHeader = response.headers['subscription-userinfo'] ??
            response.headers['x-subscription-userinfo'];
        sub.titleHeader = response.headers['profile-title'];

        _loadActiveSubscriptionFromCache();
        await _saveSubscriptionsToStorage();
      } else {
        setState(() => errorMsg = "Server Error: HTTP ${response.statusCode}");
      }
    } catch (e) {
      setState(() => errorMsg = "Update လုပ်၍မရပါ: $e");
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _addNewFromRawString(String rawInput) async {
    final cleanInput = rawInput.trim();
    if (cleanInput.isEmpty) return;

    final newSub = SubscriptionProfile(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      customName: "",
      url: cleanInput,
    );
    setState(() {
      subscriptions.add(newSub);
      activeSubIndex = subscriptions.length - 1;
    });

    await _saveSubscriptionsToStorage();
    await refreshActiveSubscription();
    if (mounted) {
      await _checkLowBalanceAndShowAlert();
    }
  }

  Future<void> _scanQrAndAddDirect() async {
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const QrScannerPage()),
    );
    if (scanned != null && scanned.trim().isNotEmpty) {
      await _addNewFromRawString(scanned);
    }
  }

  Future<void> _showSubscriptionDialog({SubscriptionProfile? existing}) async {
    final bool isEdit = existing != null;
    final nameController =
        TextEditingController(text: isEdit ? existing.displayName : "");
    final urlController =
        TextEditingController(text: isEdit ? existing.url : "");

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEdit ? "Edit Profile / Link" : "Add Link or Key"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isEdit) ...[
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: "Name",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: urlController,
              decoration: InputDecoration(
                labelText: "Sub URL / VLESS / VMess / Outline *",
                hintText: "https://... | vless://... | vmess://... | ss://...",
                border: const OutlineInputBorder(),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.qr_code_scanner),
                      tooltip: "Scan QR",
                      onPressed: () async {
                        final scanned = await Navigator.of(ctx).push<String>(
                          MaterialPageRoute(
                              builder: (_) => const QrScannerPage()),
                        );
                        if (scanned != null && scanned.trim().isNotEmpty) {
                          urlController.text = scanned.trim();
                        }
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.paste),
                      tooltip: "Paste",
                      onPressed: () async {
                        final data =
                            await Clipboard.getData(Clipboard.kTextPlain);
                        if (data?.text != null) {
                          urlController.text = data!.text!.trim();
                        }
                      },
                    ),
                  ],
                ),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancel"),
          ),
          FilledButton(
            onPressed: () {
              if (urlController.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text("Save"),
          ),
        ],
      ),
    );

    if (saved == true) {
      final cleanInput = urlController.text.trim();

      if (isEdit) {
        final editedName = nameController.text.trim();
        setState(() {
          existing.url = cleanInput;
          existing.customName =
              (editedName == existing.autoName) ? "" : editedName;
        });
        await _saveSubscriptionsToStorage();
        await refreshActiveSubscription();
      } else {
        await _addNewFromRawString(cleanInput);
      }
    }
  }

  Future<void> _confirmDeleteSubscription(int index) async {
    if (index < 0 || index >= subscriptions.length) return;
    final target = subscriptions[index];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Profile"),
        content: Text("\"${target.displayName}\" ကို ဖျက်မှာ သေချာပါသလား?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancel"),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Delete", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() {
        subscriptions.removeAt(index);
        if (subscriptions.isEmpty) {
          activeSubIndex = 0;
        } else if (activeSubIndex >= subscriptions.length) {
          activeSubIndex = subscriptions.length - 1;
        }
      });
      await _saveSubscriptionsToStorage();
      _loadActiveSubscriptionFromCache();
    }
  }

  Future<void> pingServer(int index) async {
    if (index < 0 || index >= serverList.length) return;
    setState(() => serverList[index].isPinging = true);

    try {
      final cfg = _injectStatsConfig(serverList[index].configJson);
      final delay = await flutterV2ray.getServerDelay(config: cfg);
      if (mounted) {
        setState(() {
          serverList[index].pingMs = delay;
          serverList[index].isPinging = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          serverList[index].pingMs = -1;
          serverList[index].isPinging = false;
        });
      }
    }
  }

  Future<void> pingAllServers() async {
    for (int i = 0; i < serverList.length; i++) {
      await pingServer(i);
    }
  }

  Future<void> toggleVpn() async {
    if (currentStatus.state == "CONNECTED") {
      flutterV2ray.stopV2Ray();
      return;
    }

    if (serverList.isEmpty) return;
    final server = serverList[selectedServerIndex];
    final currentProfileName = subscriptions.isNotEmpty
        ? subscriptions[activeSubIndex].displayName
        : server.remark;
    final label = server.countryLabel.isNotEmpty
        ? "$currentProfileName (${server.countryLabel})"
        : currentProfileName;

    final configWithStats = _injectStatsConfig(server.configJson);

    if (await flutterV2ray.requestPermission()) {
      flutterV2ray.startV2Ray(
        remark: label,
        config: configWithStats,
        proxyOnly: false,
      );
    }
  }

  String _formatBytes(int bytes, {bool perSecond = false}) {
    final suffix = perSecond ? '/s' : '';
    if (bytes < 1024) return "$bytes B$suffix";
    if (bytes < 1024 * 1024) {
      return "${(bytes / 1024).toStringAsFixed(1)} KB$suffix";
    }
    if (bytes < 1024 * 1024 * 1024) {
      return "${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB$suffix";
    }
    return "${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB$suffix";
  }

  String _formatExpireDate(int expireUnix) {
    if (expireUnix <= 0) return "Unlimited (သက်တမ်းအကန့်အသတ်မရှိ)";
    final dt = DateTime.fromMillisecondsSinceEpoch(expireUnix * 1000);
    final dateStr =
        "${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}";
    final daysLeft = dt.difference(DateTime.now()).inDays;
    if (daysLeft < 0) return "$dateStr (သက်တမ်းကုန်ပြီး)";
    return "$dateStr (ကျန် $daysLeft ရက်)";
  }

  @override
  Widget build(BuildContext context) {
    final bool isConnected = currentStatus.state == "CONNECTED";
    final SubscriptionProfile? currentSub =
        subscriptions.isNotEmpty ? subscriptions[activeSubIndex] : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text("DP NET"),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: "Scan QR Code",
            onPressed: isConnected ? null : _scanQrAndAddDirect,
          ),
          FilledButton.tonalIcon(
            onPressed: isConnected ? null : () => _showSubscriptionDialog(),
            icon: const Icon(Icons.add, size: 18),
            label: const Text("Add"),
          ),
          const SizedBox(width: 6),
          if (currentSub != null && !currentSub.isDirectKey)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: "Update Current Subscription",
              onPressed: (isLoading || isConnected)
                  ? null
                  : refreshActiveSubscription,
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: refreshActiveSubscription,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            // 1. အပေါ်ပိုင်း Profile စာရင်း (အမည်သီးသန့် အထက်အောက်စီထားသည် - ဘေးဆွဲစရာမလို)
            if (subscriptions.isNotEmpty) ...[
              Column(
                children: List.generate(subscriptions.length, (index) {
                  final sub = subscriptions[index];
                  final isSelected = index == activeSubIndex;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Material(
                      color: isSelected
                          ? Colors.teal.withAlpha(55)
                          : Theme.of(context).colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: isConnected
                            ? null
                            : () async {
                                if (activeSubIndex != index) {
                                  setState(() => activeSubIndex = index);
                                  await _saveSubscriptionsToStorage();
                                  _loadActiveSubscriptionFromCache();
                                  await _checkLowBalanceAndShowAlert();
                                }
                              },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected
                                  ? Colors.tealAccent
                                  : Colors.white12,
                              width: isSelected ? 1.4 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.check_circle
                                    : Icons.radio_button_unchecked,
                                size: 18,
                                color: isSelected
                                    ? Colors.tealAccent
                                    : Colors.grey,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  sub.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? Colors.white
                                        : Colors.grey.shade300,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 6),
            ],

            // Empty State Card
            if (subscriptions.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(Icons.qr_code_scanner,
                          size: 46, color: Colors.tealAccent),
                      const SizedBox(height: 12),
                      const Text(
                        "Subscription Link သို့မဟုတ် Key မထည့်ရသေးပါ",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "QR Code ဖတ်၍ဖြစ်စေ၊ Link / Key Paste လုပ်၍ဖြစ်စေ ထည့်နိုင်ပါသည်",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade400),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: _scanQrAndAddDirect,
                            icon: const Icon(Icons.qr_code_scanner),
                            label: const Text("Scan QR"),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: () => _showSubscriptionDialog(),
                            icon: const Icon(Icons.add),
                            label: const Text("Paste Link"),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

            if (isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: LinearProgressIndicator(),
              ),

            if (errorMsg.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withAlpha(45),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(errorMsg,
                    style: const TextStyle(color: Colors.redAccent)),
              ),

            // 2. Active Profile Info Card (အောက်က Data လက်ကျန်နှင့် ကျန်ရှိရက်များ အရင်အတိုင်း)
            if (currentSub != null)
              Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            currentSub.isDirectKey
                                ? Icons.vpn_key
                                : Icons.account_circle,
                            color: Colors.teal,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              currentSub.displayName,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit, size: 20),
                            tooltip: "Edit Name & Key",
                            onPressed: isConnected
                                ? null
                                : () => _showSubscriptionDialog(
                                    existing: currentSub),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                size: 20, color: Colors.redAccent),
                            tooltip: "Delete",
                            onPressed: isConnected
                                ? null
                                : () =>
                                    _confirmDeleteSubscription(activeSubIndex),
                          ),
                        ],
                      ),
                      if (!currentSub.isDirectKey && activeStats != null) ...[
                        const Divider(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text("Used: ${_formatBytes(activeStats!.used)}"),
                            Text(
                              activeStats!.total > 0
                                  ? "Total: ${_formatBytes(activeStats!.total)}"
                                  : "Total: Unlimited",
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (activeStats!.total > 0) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: (activeStats!.used / activeStats!.total)
                                  .clamp(0.0, 1.0),
                              minHeight: 8,
                              backgroundColor: Colors.grey.shade800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            "Remaining: ${_formatBytes(activeStats!.remaining)}",
                            style: const TextStyle(color: Colors.tealAccent),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          "Expire: ${_formatExpireDate(activeStats!.expire)}",
                          style: TextStyle(
                              fontSize: 13, color: Colors.grey.shade300),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 12),

            // 3. Connect Button & Live Speed Card
            Card(
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    SizedBox(
                      width: 132,
                      height: 132,
                      child: ElevatedButton(
                        onPressed: serverList.isEmpty ? null : toggleVpn,
                        style: ElevatedButton.styleFrom(
                          shape: const CircleBorder(),
                          backgroundColor:
                              isConnected ? Colors.redAccent : Colors.teal,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              isConnected
                                  ? Icons.power_settings_new
                                  : Icons.bolt,
                              color: Colors.white,
                              size: 34,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isConnected ? "STOP" : "CONNECT",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isConnected
                          ? "CONNECTED (${currentStatus.duration})"
                          : currentStatus.state,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isConnected ? Colors.tealAccent : Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _speedTile(
                            icon: Icons.arrow_downward,
                            color: Colors.greenAccent,
                            label: "Download Speed",
                            speed: _formatBytes(currentStatus.downloadSpeed,
                                perSecond: true),
                            total:
                                "Session: ${_formatBytes(currentStatus.download)}",
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _speedTile(
                            icon: Icons.arrow_upward,
                            color: Colors.lightBlueAccent,
                            label: "Upload Speed",
                            speed: _formatBytes(currentStatus.uploadSpeed,
                                perSecond: true),
                            total:
                                "Session: ${_formatBytes(currentStatus.upload)}",
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // 4. Server List (Profile Name + SG / Thai Badge + Ping)
            if (serverList.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Servers (${serverList.length})",
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  TextButton.icon(
                    onPressed: pingAllServers,
                    icon: const Icon(Icons.speed, size: 18),
                    label: const Text("Ping All"),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ...List.generate(serverList.length, (index) {
                final node = serverList[index];
                final isSelected = index == selectedServerIndex;
                final profileTitle =
                    currentSub?.displayName ?? cleanProfileTitle(node.remark);
                final regionTag = node.countryLabel.isNotEmpty
                    ? node.countryLabel
                    : (node.protocol.length > 4
                        ? node.protocol.substring(0, 4)
                        : node.protocol);

                return Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isSelected ? Colors.tealAccent : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: ListTile(
                    onTap: isConnected
                        ? null
                        : () => setState(() => selectedServerIndex = index),
                    leading: Container(
                      width: 48,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.teal : Colors.grey.shade800,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        regionTag,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    title: Text(
                      profileTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      node.countryLabel.isNotEmpty
                          ? "${node.countryLabel} • ${node.protocol}"
                          : node.protocol,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade400,
                      ),
                    ),
                    trailing: node.isPinging
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : InkWell(
                            onTap: () => pingServer(index),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.black26,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                node.pingMs == null
                                    ? "Ping"
                                    : (node.pingMs! > 0
                                        ? "${node.pingMs} ms"
                                        : "Timeout"),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: node.pingMs == null
                                      ? Colors.white70
                                      : (node.pingMs! > 0 && node.pingMs! < 250
                                          ? Colors.greenAccent
                                          : (node.pingMs! > 0
                                              ? Colors.orangeAccent
                                              : Colors.redAccent)),
                                ),
                              ),
                            ),
                          ),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _speedTile({
    required IconData icon,
    required Color color,
    required String label,
    required String speed,
    required String total,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
              Text(label,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
            ],
          ),
          const SizedBox(height: 5),
          Text(speed,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(total,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
        ],
      ),
    );
  }
}
