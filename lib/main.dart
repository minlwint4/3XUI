import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_v2ray/flutter_v2ray.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(MaterialApp(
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

class ServerNode {
  final String rawLink;
  final V2RayURL v2rayUrl;
  final String protocol;
  int? pingMs;
  bool isPinging;

  ServerNode({
    required this.rawLink,
    required this.v2rayUrl,
    required this.protocol,
    this.pingMs,
    this.isPinging = false,
  });
}

class SubscriptionInfo {
  final String title;
  final int upload;
  final int download;
  final int total;
  final int expire;

  SubscriptionInfo({
    required this.title,
    required this.upload,
    required this.download,
    required this.total,
    required this.expire,
  });

  int get used => upload + download;
  int get remaining => total > 0 ? (total - used).clamp(0, total) : 0;
}

class VpnHomePage extends StatefulWidget {
  const VpnHomePage({super.key});

  @override
  State<VpnHomePage> createState() => _VpnHomePageState();
}

class _VpnHomePageState extends State<VpnHomePage> {
  late final FlutterV2ray flutterV2ray;
  V2RayStatus currentStatus = V2RayStatus();

  String subUrl = "";
  SubscriptionInfo? subInfo;
  List<ServerNode> serverList = [];
  int selectedIndex = 0;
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
    final savedUrl = prefs.getString('sub_url') ?? "";
    final savedBody = prefs.getString('cached_body') ?? "";
    final savedUserInfo = prefs.getString('cached_userinfo');
    final savedTitle = prefs.getString('cached_title');

    if (savedUrl.isNotEmpty) {
      setState(() => subUrl = savedUrl);
      if (savedBody.isNotEmpty) {
        _applySubscriptionData(savedBody, savedUserInfo, savedTitle);
      }
      await fetchSubscription();
    }
  }

  // Xray JSON ထဲတွင် Live Speed ဖတ်နိုင်ရန် stats & policy အလိုအလျောက်ထည့်ပေးခြင်း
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

  String _decodeProfileTitle(String? rawTitle) {
    if (rawTitle == null || rawTitle.trim().isEmpty) {
      return "3X-UI Subscription";
    }
    final trimmed = rawTitle.trim();
    if (trimmed.startsWith('base64:')) {
      try {
        final b64 = trimmed.substring(7).trim();
        return utf8.decode(base64.decode(base64.normalize(b64)));
      } catch (_) {
        return trimmed;
      }
    }
    try {
      return Uri.decodeComponent(trimmed);
    } catch (_) {
      return trimmed;
    }
  }

  SubscriptionInfo? _parseUserInfoHeader(String? header, String? titleHeader) {
    final title = _decodeProfileTitle(titleHeader);
    if (header == null || header.trim().isEmpty) {
      return SubscriptionInfo(
        title: title,
        upload: 0,
        download: 0,
        total: 0,
        expire: 0,
      );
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

    return SubscriptionInfo(
      title: title,
      upload: upload,
      download: download,
      total: total,
      expire: expire,
    );
  }

  void _applySubscriptionData(
      String rawBody, String? userInfoHeader, String? titleHeader) {
    String decodedLinks;
    try {
      decodedLinks = utf8.decode(base64.decode(base64.normalize(rawBody.trim())));
    } catch (_) {
      decodedLinks = rawBody.trim();
    }

    final lines = LineSplitter.split(decodedLinks)
        .where((line) => line.trim().isNotEmpty)
        .toList();

    final List<ServerNode> parsed = [];
    for (final line in lines) {
      final cleanLink = line.trim();
      try {
        final v2rayUrl = FlutterV2ray.parseFromURL(cleanLink);
        final proto = cleanLink.contains('://')
            ? cleanLink.split('://').first.toUpperCase()
            : 'PROXY';
        parsed.add(ServerNode(
          rawLink: cleanLink,
          v2rayUrl: v2rayUrl,
          protocol: proto,
        ));
      } catch (_) {}
    }

    setState(() {
      subInfo = _parseUserInfoHeader(userInfoHeader, titleHeader);
      serverList = parsed;
      if (selectedIndex >= serverList.length) {
        selectedIndex = 0;
      }
      if (serverList.isEmpty) {
        errorMsg = "Subscription ထဲတွင် Server Config မတွေ့ပါ";
      }
    });
  }

  Future<void> fetchSubscription() async {
    if (subUrl.trim().isEmpty) return;

    setState(() {
      isLoading = true;
      errorMsg = "";
    });

    try {
      final response = await http.get(
        Uri.parse(subUrl.trim()),
        headers: {'User-Agent': 'v2rayNG/1.8.5'},
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final userInfoHeader = response.headers['subscription-userinfo'] ??
            response.headers['x-subscription-userinfo'];
        final titleHeader = response.headers['profile-title'];

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('sub_url', subUrl.trim());
        await prefs.setString('cached_body', response.body);
        if (userInfoHeader != null) {
          await prefs.setString('cached_userinfo', userInfoHeader);
        }
        if (titleHeader != null) {
          await prefs.setString('cached_title', titleHeader);
        }

        _applySubscriptionData(response.body, userInfoHeader, titleHeader);
      } else {
        setState(() => errorMsg = "Server Error: HTTP ${response.statusCode}");
      }
    } catch (e) {
      setState(() => errorMsg = "Subscription ဆွဲယူ၍ မရပါ: $e");
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> pingServer(int index) async {
    if (index < 0 || index >= serverList.length) return;
    setState(() => serverList[index].isPinging = true);

    try {
      final cfg = _injectStatsConfig(
        serverList[index].v2rayUrl.getFullConfiguration(),
      );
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
    final server = serverList[selectedIndex];
    final configWithStats =
        _injectStatsConfig(server.v2rayUrl.getFullConfiguration());

    if (await flutterV2ray.requestPermission()) {
      flutterV2ray.startV2Ray(
        remark: server.v2rayUrl.remark,
        config: configWithStats,
        proxyOnly: false,
      );
    }
  }

  Future<void> _showAddSubDialog() async {
    final controller = TextEditingController(text: subUrl);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("3X-UI Subscription Link"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              decoration: InputDecoration(
                hintText: "https://domain:2096/sub/...",
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.paste),
                  tooltip: "Paste",
                  onPressed: () async {
                    final data = await Clipboard.getData(Clipboard.kTextPlain);
                    if (data?.text != null) {
                      controller.text = data!.text!.trim();
                    }
                  },
                ),
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text("Save & Update"),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      setState(() => subUrl = result);
      await fetchSubscription();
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

    return Scaffold(
      appBar: AppBar(
        title: const Text("3X-UI VPN"),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_link),
            tooltip: "Add Subscription Link",
            onPressed: isConnected ? null : _showAddSubDialog,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: "Update Subscription",
            onPressed: (isLoading || isConnected || subUrl.isEmpty)
                ? null
                : fetchSubscription,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: fetchSubscription,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 1. Subscription Link မထည့်ရသေးပါက ပြသမည့် Card
            if (subUrl.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const Icon(Icons.link_off, size: 42, color: Colors.amber),
                      const SizedBox(height: 10),
                      const Text(
                        "Subscription Link မထည့်ရသေးပါ",
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _showAddSubDialog,
                        icon: const Icon(Icons.add),
                        label: const Text("Add Subscription Link"),
                      ),
                    ],
                  ),
                ),
              ),

            if (isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: LinearProgressIndicator(),
              ),

            if (errorMsg.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(errorMsg,
                    style: const TextStyle(color: Colors.redAccent)),
              ),

            // 2. 3X-UI Subscription Info Card (Data Usage & Expiry)
            if (subInfo != null)
              Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.account_circle, color: Colors.teal),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              subInfo!.title,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: isConnected ? null : _showAddSubDialog,
                            icon: const Icon(Icons.edit, size: 16),
                            label: const Text("Change"),
                          ),
                        ],
                      ),
                      const Divider(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text("Used: ${_formatBytes(subInfo!.used)}"),
                          Text(
                            subInfo!.total > 0
                                ? "Total: ${_formatBytes(subInfo!.total)}"
                                : "Total: Unlimited",
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (subInfo!.total > 0) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: (subInfo!.used / subInfo!.total)
                                .clamp(0.0, 1.0),
                            minHeight: 8,
                            backgroundColor: Colors.grey.shade800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Remaining: ${_formatBytes(subInfo!.remaining)}",
                          style: const TextStyle(color: Colors.tealAccent),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        "Expire: ${_formatExpireDate(subInfo!.expire)}",
                        style: TextStyle(
                            fontSize: 13, color: Colors.grey.shade300),
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 16),

            // 3. Connect Button & Live Speed Card
            Card(
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    SizedBox(
                      width: 140,
                      height: 140,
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
                              size: 36,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isConnected ? "STOP" : "CONNECT",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      isConnected
                          ? "CONNECTED (${currentStatus.duration})"
                          : currentStatus.state,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isConnected ? Colors.tealAccent : Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Live Speed Row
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

            const SizedBox(height: 16),

            // 4. Server List + Ping Header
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
              const SizedBox(height: 6),
              ...List.generate(serverList.length, (index) {
                final node = serverList[index];
                final isSelected = index == selectedIndex;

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
                        : () => setState(() => selectedIndex = index),
                    leading: CircleAvatar(
                      backgroundColor:
                          isSelected ? Colors.teal : Colors.grey.shade800,
                      child: Text(
                        node.protocol.length > 4
                            ? node.protocol.substring(0, 4)
                            : node.protocol,
                        style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.white),
                      ),
                    ),
                    title: Text(
                      node.v2rayUrl.remark,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(node.protocol),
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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
              Text(label,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
            ],
          ),
          const SizedBox(height: 6),
          Text(speed,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(total,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
        ],
      ),
    );
  }
}
