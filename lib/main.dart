import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_v2ray/flutter_v2ray.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: VpnHomePage(),
  ));
}

class VpnHomePage extends StatefulWidget {
  const VpnHomePage({super.key});

  @override
  State<VpnHomePage> createState() => _VpnHomePageState();
}

class _VpnHomePageState extends State<VpnHomePage> {
  // သင့် 3X-UI Panel မှ ထုတ်ထားသော Subscription Link ကို ဤနေရာတွင် အစားထိုးပါ
  final String subUrl = "https://your-domain.com:2096/sub/your_sub_id";

  late final FlutterV2ray flutterV2ray;
  V2RayStatus currentStatus = V2RayStatus();
  List<V2RayURL> serverList = [];
  int selectedIndex = 0;
  bool isLoading = false;
  String errorMsg = "";

  @override
  void initState() {
    super.initState();
    flutterV2ray = FlutterV2ray(
      onStatusChanged: (status) {
        setState(() => currentStatus = status);
      },
    );
    _initVpn();
  }

  Future<void> _initVpn() async {
    await flutterV2ray.initializeV2Ray(
      notificationIconResourceType: "mipmap",
      notificationIconResourceName: "ic_launcher",
    );
    await fetchSubscription();
  }

  Future<void> fetchSubscription() async {
    setState(() {
      isLoading = true;
      errorMsg = "";
    });

    try {
      final response = await http.get(
        Uri.parse(subUrl),
        headers: {'User-Agent': 'v2rayNG/1.8.5'},
      );

      if (response.statusCode == 200) {
        String rawText = response.body.trim();
        String decodedLinks;

        try {
          decodedLinks = utf8.decode(base64.decode(base64.normalize(rawText)));
        } catch (_) {
          decodedLinks = rawText;
        }

        final lines = LineSplitter.split(decodedLinks)
            .where((line) => line.trim().isNotEmpty)
            .toList();

        List<V2RayURL> parsed = [];
        for (var link in lines) {
          try {
            parsed.add(FlutterV2ray.parseFromURL(link.trim()));
          } catch (_) {}
        }

        setState(() {
          serverList = parsed;
          selectedIndex = 0;
          if (serverList.isEmpty) {
            errorMsg = "Server Config ရှာမတွေ့ပါ";
          }
        });
      } else {
        setState(() => errorMsg = "Subscription Error: ${response.statusCode}");
      }
    } catch (e) {
      setState(() => errorMsg = "ချိတ်ဆက်မှု မအောင်မြင်ပါ: $e");
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> toggleVpn() async {
    if (currentStatus.state == "CONNECTED") {
      flutterV2ray.stopV2Ray();
      return;
    }

    if (serverList.isEmpty) return;
    final server = serverList[selectedIndex];

    if (await flutterV2ray.requestPermission()) {
      flutterV2ray.startV2Ray(
        remark: server.remark,
        config: server.getFullConfiguration(),
        proxyOnly: false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isConnected = currentStatus.state == "CONNECTED";

    return Scaffold(
      appBar: AppBar(
        title: const Text("3X-UI VPN"),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: (isLoading || isConnected) ? null : fetchSubscription,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading) const CircularProgressIndicator(),
            if (errorMsg.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(errorMsg, style: const TextStyle(color: Colors.red)),
              ),
            if (serverList.isNotEmpty)
              DropdownButtonFormField<int>(
                value: selectedIndex,
                decoration: const InputDecoration(
                  labelText: "Select Server",
                  border: OutlineInputBorder(),
                ),
                items: List.generate(serverList.length, (index) {
                  return DropdownMenuItem(
                    value: index,
                    child: Text(serverList[index].remark),
                  );
                }),
                onChanged: isConnected
                    ? null
                    : (val) => setState(() => selectedIndex = val ?? 0),
              ),
            const SizedBox(height: 40),
            SizedBox(
              width: 180,
              height: 180,
              child: ElevatedButton(
                onPressed: serverList.isEmpty ? null : toggleVpn,
                style: ElevatedButton.styleFrom(
                  shape: const CircleBorder(),
                  backgroundColor: isConnected ? Colors.redAccent : Colors.teal,
                ),
                child: Text(
                  isConnected ? "STOP" : "CONNECT",
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              "Status: ${currentStatus.state}",
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (isConnected) ...[
              const SizedBox(height: 8),
              Text("Duration: ${currentStatus.duration}"),
              Text("↓ ${currentStatus.downloadSpeed}  |  ↑ ${currentStatus.uploadSpeed}"),
            ],
          ],
        ),
      ),
    );
  }
}
