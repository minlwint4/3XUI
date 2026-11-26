import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_v2ray/flutter_v2ray.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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

  // Link / Subscription ထဲမှ အလိုအလျောက် ရယူမည့်အမည်
  String get autoName {
    if (titleHeader != null && titleHeader!.trim().isNotEmpty) {
      final trimmed = titleHeader!.trim();
      if (trimmed.startsWith('base64:')) {
        try {
          final b64 = trimmed.substring(7).trim();
          final decoded = utf8.decode(base64.decode(base64.normalize(b64)));
          if (decoded.trim().isNotEmpty) return decoded.trim();
        } catch (_) {}
      }
      try {
        final decoded = Uri.decodeComponent(trimmed);
        if (decoded.trim().isNotEmpty) return decoded.trim();
      } catch (_) {
        return trimmed;
      }
    }

    if (firstRemark.trim().isNotEmpty) {
      return firstRemark.trim();
    }

    final uri = Uri.tryParse(url.trim());
    if (uri != null) {
      if (uri.fragment.trim().isNotEmpty) {
        try {
          return Uri.decodeComponent(uri.fragment.trim());
        } catch (_) {
          return uri.fragment.trim();
        }
      }
      if (uri.pathSegments.isNotEmpty && uri.pathSegments.last.isNotEmpty) {
        return uri.pathSegments.last;
      }
    }

    return "Subscription #${id.substring(id.length - 4)}";
  }

  // Edit လုပ်ထားသော Custom Name ရှိပါက ၎င်းကိုပြမည်၊ မရှိပါက autoName ကိုပြမည်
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
      await refreshActiveSubscription();
    }
  }

  Future<void> _saveSubscriptionsToStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(subscriptions.map((e) => e.toJson()).toList());
    await prefs.setString('subscriptions_list', encoded);
    await prefs.setInt('active_sub_index', activeSubIndex);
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
    String decodedLinks = "";
    if (sub.rawBody.trim().isNotEmpty) {
      try {
        decodedLinks =
            utf8.decode(base64.decode(base64.normalize(sub.rawBody.trim())));
      } catch (_) {
        decodedLinks = sub.rawBody.trim();
      }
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

    if (parsed.isNotEmpty) {
      sub.firstRemark = parsed.first.v2rayUrl.remark;
    }

    setState(() {
      activeStats = _parseUserInfoHeader(sub.userInfoHeader);
      serverList = parsed;
      selectedServerIndex = 0;
      errorMsg = (sub.rawBody.isNotEmpty && serverList.isEmpty)
          ? "ဤ Subscription ထဲတွင် Server Config မတွေ့ပါ"
          : "";
    });
  }

  Future<void> refreshActiveSubscription() async {
    if (subscriptions.isEmpty) return;
    final sub = subscriptions[activeSubIndex];

    setState(() {
      isLoading = true;
      errorMsg = "";
    });

    try {
      final response = await http.get(
        Uri.parse(sub.url.trim()),
        headers: {'User-Agent': 'v2rayNG/1.8.5'},
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        sub.rawBody = response.body;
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

  // စထည့်လျှင် URL တစ်ခုတည်းသာ တောင်းမည်၊ Edit လုပ်မှသာ Name ပြင်ခွင့်ပေးမည်
  Future<void> _showSubscriptionDialog({SubscriptionProfile? existing}) async {
    final bool isEdit = existing != null;
    final nameController =
        TextEditingController(text: isEdit ? existing.displayName : "");
    final urlController =
        TextEditingController(text: isEdit ? existing.url : "");

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEdit ? "Edit Subscription" : "Add Subscription Link"),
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
                labelText: "Subscription URL *",
                hintText: "https://domain:2096/sub/...",
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.paste),
                  tooltip: "Paste",
                  onPressed: () async {
                    final data = await Clipboard.getData(Clipboard.kTextPlain);
                    if (data?.text != null) {
                      urlController.text = data!.text!.trim();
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
      final cleanUrl = urlController.text.trim();

      if (isEdit) {
        final editedName = nameController.text.trim();
        setState(() {
          existing.customName =
              (editedName == existing.autoName) ? "" : editedName;
          existing.url = cleanUrl;
        });
      } else {
        final newSub = SubscriptionProfile(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          customName: "",
          url: cleanUrl,
        );
        setState(() {
          subscriptions.add(newSub);
          activeSubIndex = subscriptions.length - 1;
        });
      }

      await _saveSubscriptionsToStorage();
      await refreshActiveSubscription();
    }
  }

  Future<void> _confirmDeleteSubscription(int index) async {
    if (index < 0 || index >= subscriptions.length) return;
    final target = subscriptions[index];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Subscription"),
        content: Text(
            "\"${target.displayName}\" Subscription Link ကို ဖျက်မှာ သေချာပါသလား?"),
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
    final server = serverList[selectedServerIndex];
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
          FilledButton.tonalIcon(
            onPressed: isConnected ? null : () => _showSubscriptionDialog(),
            icon: const Icon(Icons.add, size: 18),
            label: const Text("Add Link"),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: "Update Current Subscription",
            onPressed: (isLoading || isConnected || currentSub == null)
                ? null
                : refreshActiveSubscription,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: refreshActiveSubscription,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 1. Subscription Tabs
            if (subscriptions.isNotEmpty) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(subscriptions.length, (index) {
                    final sub = subscriptions[index];
                    final isSelected = index == activeSubIndex;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8, bottom: 10),
                      child: ChoiceChip(
                        label: Text(sub.displayName),
                        selected: isSelected,
                        onSelected: isConnected
                            ? null
                            : (selected) async {
                                if (selected && activeSubIndex != index) {
                                  setState(() => activeSubIndex = index);
                                  await _saveSubscriptionsToStorage();
                                  _loadActiveSubscriptionFromCache();
                                }
                              },
                      ),
                    );
                  }),
                ),
              ),
            ],

            // Subscription မရှိသေးပါက ပြသမည့် Card
            if (subscriptions.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(Icons.link_off, size: 46, color: Colors.amber),
                      const SizedBox(height: 12),
                      const Text(
                        "Subscription Link မထည့်ရသေးပါ",
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () => _showSubscriptionDialog(),
                        icon: const Icon(Icons.add),
                        label: const Text("Add Subscription Link"),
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

            // 2. Active Subscription Info Card (Edit နှိပ်မှ Name ပြင်နိုင်မည်)
            if (currentSub != null && activeStats != null)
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
                              currentSub.displayName,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit, size: 20),
                            tooltip: "Edit Name & Link",
                            onPressed: isConnected
                                ? null
                                : () => _showSubscriptionDialog(
                                    existing: currentSub),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                size: 20, color: Colors.redAccent),
                            tooltip: "Delete Link",
                            onPressed: isConnected
                                ? null
                                : () =>
                                    _confirmDeleteSubscription(activeSubIndex),
                          ),
                        ],
                      ),
                      const Divider(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text("Used: ${_formatBytes(activeStats!.used)}"),
                          Text(
                            activeStats!.total > 0
                                ? "Total: ${_formatBytes(activeStats!.total)}"
                                : "Total: Unlimited",
                            style: const TextStyle(fontWeight: FontWeight.w600),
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

            // 4. Server List + Ping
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
                final isSelected = index == selectedServerIndex;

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
