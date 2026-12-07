import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'network_api.dart';
import 'sahar_protocol.dart';

/// عنوان IP المحلي الحقيقي: أول IPv4 غير loopback.
Future<String> getLocalIpAddress() async {
  try {
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      type: InternetAddressType.IPv4,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback) return addr.address;
      }
    }
  } catch (_) {
    // تجاهل والرجوع إلى loopback.
  }
  return '127.0.0.1';
}

String _broadcastOf(String ip) {
  final parts = ip.split('.');
  if (parts.length == 4) return '${parts[0]}.${parts[1]}.${parts[2]}.255';
  return '255.255.255.255';
}

/// التنفيذ الحقيقي للخادم بـ dart:io.
class SaharServerImpl implements SaharServer {
  ServerSocket? _server;
  RawDatagramSocket? _beaconSocket;
  Timer? _beaconTimer;
  String _pin = '';
  String _localIp = '127.0.0.1';

  final _clients = <Socket>{};
  final _messagesController = StreamController<SaharMessage>.broadcast();
  final _rejectionsController = StreamController<String>.broadcast();

  @override
  String get pin => _pin;

  @override
  String get localIp => _localIp;

  @override
  bool get isRunning => _server != null;

  @override
  int get clientCount => _clients.length;

  @override
  Stream<SaharMessage> get messages => _messagesController.stream;

  @override
  Stream<String> get rejections => _rejectionsController.stream;

  @override
  Future<void> start({String? bindAddress}) async {
    if (_server != null) return;
    _pin = generatePin();
    _localIp = await getLocalIpAddress();
    final bindIp = bindAddress != null
        ? InternetAddress(bindAddress)
        : InternetAddress.anyIPv4;
    _server = await ServerSocket.bind(bindIp, SaharPorts.tcp);
    _server!.listen(_handleClient);
  }

  Future<void> _handleClient(Socket socket) async {
    var authenticated = false;
    Timer? helloTimer;
    StreamSubscription<String>? sub;

    void close() {
      helloTimer?.cancel();
      sub?.cancel();
      _clients.remove(socket);
      try {
        socket.destroy();
      } catch (_) {}
    }

    // أول رسالة hello يجب أن تصل خلال 10 ثوانٍ وإلا يُغلق الاتصال.
    helloTimer = Timer(const Duration(seconds: 10), close);

    sub = socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
      (line) {
        SaharMessage msg;
        try {
          msg = SaharMessage.decode(line);
        } catch (_) {
          return; // سطر تالف يُتجاهل.
        }
        if (!authenticated) {
          helloTimer?.cancel();
          if (msg.type == 'hello' && msg.code == _pin) {
            authenticated = true;
            _clients.add(socket);
            socket.write(SaharMessage.ok().encode());
          } else {
            // رمز خاطئ أو رسالة أولى غير hello: رفض وإغلاق.
            _rejectionsController.add(
                'rejected ${socket.remoteAddress.address} reason=${msg.type == 'hello' ? 'wrong_code' : 'bad_first_message'}');
            try {
              socket.write(
                  SaharMessage.error('wrong_code').encode());
            } catch (_) {}
            // مهلة قصيرة لضمان وصول رسالة الرفض قبل الإغلاق.
            Future.delayed(const Duration(milliseconds: 150), close);
          }
          return;
        }
        if (msg.type == 'bye') {
          close();
          return;
        }
        _messagesController.add(msg);
      },
      onError: (_) => close(),
      onDone: close,
    );
  }

  @override
  void broadcast(SaharMessage message) {
    final encoded = message.encode();
    for (final client in List<Socket>.from(_clients)) {
      try {
        client.write(encoded);
      } catch (_) {
        _clients.remove(client);
      }
    }
  }

  @override
  void startBeacon({List<String>? targetIps}) {
    stopBeacon();
    RawDatagramSocket.bind(InternetAddress.anyIPv4, 0).then((socket) {
      _beaconSocket = socket;
      socket.broadcastEnabled = true;
      _beaconTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        final payload = utf8.encode(jsonEncode({
          'type': 'SAHAR',
          'ip': _localIp,
          'port': SaharPorts.tcp,
          'name': 'سَهَر',
        }));
        final targets = <InternetAddress>{
          InternetAddress('255.255.255.255'),
          InternetAddress(_broadcastOf(_localIp)),
          for (final t in (targetIps ?? const <String>[]))
            InternetAddress(t),
        };
        for (final target in targets) {
          try {
            socket.send(payload, target, SaharPorts.udp);
          } catch (_) {}
        }
      });
    }).catchError((_) {});
  }

  @override
  void stopBeacon() {
    _beaconTimer?.cancel();
    _beaconTimer = null;
    _beaconSocket?.close();
    _beaconSocket = null;
  }

  @override
  Future<void> stop() async {
    stopBeacon();
    for (final client in List<Socket>.from(_clients)) {
      try {
        client.destroy();
      } catch (_) {}
    }
    _clients.clear();
    await _server?.close();
    _server = null;
  }
}

/// التنفيذ الحقيقي للاكتشاف UDP بـ dart:io.
class SaharDiscoveryImpl implements SaharDiscovery {
  RawDatagramSocket? _socket;
  final _foundController = StreamController<DiscoveredServer>.broadcast();
  final Map<String, DiscoveredServer> _servers = {};

  @override
  Stream<DiscoveredServer> get found => _foundController.stream;

  @override
  List<DiscoveredServer> get servers => _servers.values.toList();

  @override
  Future<void> start() async {
    if (_socket != null) return;
    _socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      SaharPorts.udp,
    );
    _socket!.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = _socket!.receive();
      if (datagram == null) return;
      try {
        final map =
            jsonDecode(utf8.decode(datagram.data)) as Map<String, dynamic>;
        if (map['type'] != 'SAHAR') return;
        final ip = map['ip'] as String? ?? datagram.address.address;
        final server = DiscoveredServer(
          ip: ip,
          port: (map['port'] as num?)?.toInt() ?? SaharPorts.tcp,
          name: map['name'] as String? ?? 'سَهَر',
          lastSeen: DateTime.now(),
        );
        final isNew = !_servers.containsKey(ip);
        _servers[ip] = server;
        if (isNew) _foundController.add(server);
      } catch (_) {
        // حزمة ليست من سَهَر: تُتجاهل.
      }
    });
  }

  @override
  Future<void> stop() async {
    _socket?.close();
    _socket = null;
    _servers.clear();
  }
}

/// التنفيذ الحقيقي للعميل بـ dart:io.
class SaharClientImpl implements SaharClient {
  Socket? _socket;
  StreamSubscription<String>? _sub;
  final _messagesController = StreamController<SaharMessage>.broadcast();
  bool _connected = false;

  @override
  bool get isConnected => _connected;

  @override
  Stream<SaharMessage> get messages => _messagesController.stream;

  @override
  Future<void> connect(String ip, int port, String pin) async {
    if (_connected) return;
    late Socket socket;
    try {
      socket = await Socket.connect(
        ip,
        port,
        timeout: const Duration(seconds: 5),
      );
    } catch (e) {
      throw SaharConnectionException('تعذّر الوصول إلى $ip:$port ($e)');
    }
    _socket = socket;
    socket.write(SaharMessage.hello(pin, 'parent').encode());

    // انتظار أول رد: ok أو error، بمهلة 5 ثوانٍ.
    final completer = Completer<void>();
    Timer? timeout;
    timeout = Timer(const Duration(seconds: 5), () {
      if (!completer.isCompleted) {
        completer.completeError(const SaharConnectionException(
            'انتهت المهلة دون رد من هاتف الطفل'));
        _destroySocket();
      }
    });
    _sub = socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
      (line) {
        SaharMessage msg;
        try {
          msg = SaharMessage.decode(line);
        } catch (_) {
          return;
        }
        if (!completer.isCompleted) {
          timeout?.cancel();
          if (msg.type == 'ok') {
            _connected = true;
            completer.complete();
          } else if (msg.type == 'error') {
            completer.completeError(SaharAuthException(msg.reason));
            _destroySocket();
          } else {
            completer.completeError(const SaharConnectionException(
                'رد غير متوقع من السيرفر'));
            _destroySocket();
          }
          return;
        }
        if (msg.type == 'bye') {
          disconnect();
          return;
        }
        _messagesController.add(msg);
      },
      onError: (_) {
        if (!completer.isCompleted) {
          timeout?.cancel();
          completer.completeError(
              const SaharConnectionException('انقطع الاتصال أثناء الربط'));
        }
        _connected = false;
      },
      onDone: () {
        _connected = false;
        if (!completer.isCompleted) {
          timeout?.cancel();
          completer.completeError(
              const SaharConnectionException('أغلق السيرفر الاتصال'));
        }
      },
    );
    await completer.future;
  }

  void _destroySocket() {
    try {
      _socket?.destroy();
    } catch (_) {}
    _socket = null;
    _sub?.cancel();
    _sub = null;
    _connected = false;
  }

  @override
  void send(SaharMessage message) {
    if (!_connected || _socket == null) return;
    try {
      _socket!.write(message.encode());
    } catch (_) {}
  }

  @override
  Future<void> disconnect() async {
    if (_socket != null) {
      try {
        _socket!.write(SaharMessage.bye().encode());
      } catch (_) {}
    }
    _destroySocket();
  }
}

SaharServer createSaharServer() => SaharServerImpl();
SaharDiscovery createSaharDiscovery() => SaharDiscoveryImpl();
SaharClient createSaharClient() => SaharClientImpl();
