import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:permission_handler/permission_handler.dart' as permission_handler;
import 'dart:async';
import 'dart:convert';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'firebase_options.dart';
import 'src/core/bloc/app_bloc_observer.dart';
import 'src/features/auth/bloc/auth_bloc.dart';
import 'src/features/emergency/bloc/emergency_bloc.dart';
import 'src/features/sensor/bloc/sensor_bloc.dart';
import 'src/features/auth/presentation/login_page.dart';
import 'src/features/emergency/presentation/emergency_screen.dart';
import 'src/features/dashboard/presentation/dashboard_page.dart';
import 'src/features/device/presentation/device_page.dart';
import 'src/features/profile/presentation/account_page.dart';
import 'src/features/friends/presentation/friends_page.dart';
import 'src/features/settings/presentation/settings_page.dart';
import 'welcome_page.dart';

// Background message handler
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (message.data['emergency'] == 'true') {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({
        'emergency': true,
        'emergencySender': message.data['sender'],
        'emergencySenderName': message.data['senderName'],
        'emergencyTimestamp': FieldValue.serverTimestamp(),
      });
    }
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Set up Bloc observer
  Bloc.observer = AppBlocObserver();

  // Initialize notifications
  await _initializeNotifications();
  
  // Set up Firebase messaging
  await _setupFirebaseMessaging();

  // Request permissions
  await _requestPermissions();

  runApp(MyApp());
  
  // Start emergency detection service
  EmergencyDetectionService().start();
}

Future<void> _initializeNotifications() async {
  await AwesomeNotifications().initialize(
    null,
    [
      NotificationChannel(
        channelKey: 'emergency_channel',
        channelName: 'Emergency Notifications',
        channelDescription: 'This channel is used for emergency alerts',
        defaultColor: Colors.red,
        ledColor: Colors.red,
        importance: NotificationImportance.High,
        channelShowBadge: true,
        enableVibration: true,
        enableLights: true,
      ),
    ],
    debug: true,
  );

  await AwesomeNotifications().isNotificationAllowed().then((isAllowed) {
    if (!isAllowed) {
      AwesomeNotifications().requestPermissionToSendNotifications();
    }
  });
}

Future<void> _setupFirebaseMessaging() async {
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  await FirebaseMessaging.instance.requestPermission(
    alert: true,
    badge: true,
    sound: true,
    provisional: false,
  );

  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    if (message.data['emergency'] == 'true') {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .update({
          'emergency': true,
          'emergencySender': message.data['sender'],
          'emergencySenderName': message.data['senderName'],
          'emergencyTimestamp': FieldValue.serverTimestamp(),
        });

        AwesomeNotifications().createNotification(
          content: NotificationContent(
            id: 10,
            channelKey: 'emergency_channel',
            title: 'Emergency Alert',
            body: 'Emergency alert from ${message.data['senderName']}',
            notificationLayout: NotificationLayout.Default,
            category: NotificationCategory.Message,
            wakeUpScreen: true,
            fullScreenIntent: true,
            criticalAlert: true,
          ),
        );
      }
    }
  });

  FirebaseMessaging.instance.getToken().then((token) {
    if (token != null && FirebaseAuth.instance.currentUser != null) {
      FirebaseFirestore.instance
          .collection('users')
          .doc(FirebaseAuth.instance.currentUser!.uid)
          .update({'fcmToken': token.toString()});
    }
  });

  FirebaseMessaging.instance.onTokenRefresh.listen((token) {
    if (FirebaseAuth.instance.currentUser != null) {
      FirebaseFirestore.instance
          .collection('users')
          .doc(FirebaseAuth.instance.currentUser!.uid)
          .update({'fcmToken': token.toString()});
    }
  });
}

Future<void> _requestPermissions() async {
  await permission_handler.Permission.bluetooth.request();
  await permission_handler.Permission.bluetoothScan.request();
  await permission_handler.Permission.bluetoothConnect.request();
  await permission_handler.Permission.location.request();
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();

  static _MyAppState? of(BuildContext context) =>
      context.findAncestorStateOfType<_MyAppState>();
}

class _MyAppState extends State<MyApp> {
  ThemeMode _themeMode = ThemeMode.dark;

  void toggleTheme(bool isDark) {
    setState(() {
      _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>(
          create: (context) => AuthBloc()..add(AuthCheckRequested()),
        ),
        BlocProvider<EmergencyBloc>(
          create: (context) => EmergencyBloc()..add(EmergencyStatusRequested()),
        ),
        BlocProvider<SensorBloc>(
          create: (context) => SensorBloc(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.light().copyWith(
          scaffoldBackgroundColor: Colors.white,
          appBarTheme: const AppBarTheme(
            backgroundColor: Colors.white,
            foregroundColor: Colors.black87,
            elevation: 0,
            iconTheme: IconThemeData(color: Colors.black54),
          ),
          bottomNavigationBarTheme: BottomNavigationBarThemeData(
            backgroundColor: Colors.grey[50],
            selectedItemColor: Colors.blue[700],
            unselectedItemColor: Colors.grey[600],
            selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
        darkTheme: ThemeData.dark().copyWith(
          primaryColor: Colors.blueGrey,
          scaffoldBackgroundColor: Colors.black87,
          appBarTheme: const AppBarTheme(
              backgroundColor: Colors.black54,
              iconTheme: IconThemeData(color: Colors.white)),
          bottomNavigationBarTheme: const BottomNavigationBarThemeData(
            backgroundColor: Colors.blueGrey,
            selectedItemColor: Colors.white,
            unselectedItemColor: Colors.grey,
          ),
        ),
        themeMode: _themeMode,
        home: BlocBuilder<AuthBloc, AuthState>(
          builder: (context, authState) {
            if (authState is AuthLoading || authState is AuthInitial) {
              return const Center(child: CircularProgressIndicator());
            }

            if (authState is AuthUnauthenticated || authState is AuthError) {
              return LoginPage();
            }

            if (authState is AuthNeedsProfile) {
              return WelcomePage();
            }

            if (authState is AuthAuthenticated) {
              return BlocBuilder<EmergencyBloc, EmergencyState>(
                builder: (context, emergencyState) {
                  if (emergencyState is EmergencyActive) {
                    return EmergencyScreen(
                      userName: emergencyState.senderUsername,
                      userFullName: emergencyState.senderName,
                      onAcknowledge: () {
                        context.read<EmergencyBloc>().add(EmergencyAcknowledged());
                      },
                      latitude: emergencyState.latitude,
                      longitude: emergencyState.longitude,
                      reason: emergencyState.reason,
                    );
                  }
                  return HomePage();
                },
              );
            }

            return LoginPage();
          },
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static int _persistedIndex = 0;
  int _selectedIndex = _persistedIndex;

  final List<Widget> _widgetOptions = <Widget>[
    const DashboardPage(),
    const DevicePage(),
    const ProfilePage(),
    const FriendsPage(),
    const SettingsPage(),
  ];

  final List<String> _pageTitles = [
    'Dashboard',
    'Device',
    'Profile',
    'Friends',
    'Settings',
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
      _persistedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _pageTitles[_selectedIndex],
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.logout),
            onPressed: () {
              context.read<AuthBloc>().add(AuthSignOutRequested());
            },
          ),
        ],
      ),
      body: _widgetOptions.elementAt(_selectedIndex),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.devices), label: 'Device'),
          BottomNavigationBarItem(icon: Icon(Icons.account_circle), label: 'Profile'),
          BottomNavigationBarItem(icon: Icon(Icons.group), label: 'Friends'),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}

// Keep existing classes for now - these can be refactored later
class BluetoothManager {
  static final BluetoothManager _instance = BluetoothManager._internal();
  factory BluetoothManager() => _instance;
  BluetoothManager._internal();

  BluetoothConnection? connection;
  BluetoothDevice? connectedDevice;
  bool isConnected = false;
  double batteryLevel = 85.0;

  Future<void> connectToDevice(BluetoothDevice device) async {
    try {
      connection = await BluetoothConnection.toAddress(device.address);
      isConnected = true;
      connectedDevice = device;

      connection!.input!.listen((data) {
        try {
          String jsonString = String.fromCharCodes(data);
          jsonString = jsonString.trim();
          if (!jsonString.startsWith('{')) {
            jsonString = '{' + jsonString;
          }
          if (!jsonString.endsWith('}')) {
            jsonString = jsonString + '}';
          }
          
          Map<String, dynamic> sensorData = json.decode(jsonString);
          
          final accel = sensorData['accel'] ?? {};
          final gyro = sensorData['gyro'] ?? {};
          final heartRate = sensorData['heartRate'] ?? 0;
          final spo2 = sensorData['spo2'] ?? 0;
          final temperature = sensorData['temperature'] ?? 0;
          
          SensorDataStream().updateSensorData({
            'accel_x': (accel['x'] ?? 0).toDouble(),
            'accel_y': (accel['y'] ?? 0).toDouble(),
            'accel_z': (accel['z'] ?? 0).toDouble(),
            'gyro_x': (gyro['x'] ?? 0).toDouble(),
            'gyro_y': (gyro['y'] ?? 0).toDouble(),
            'gyro_z': (gyro['z'] ?? 0).toDouble(),
            'heartRate': (heartRate ?? 0).toDouble(),
            'spo2': (spo2 ?? 0).toDouble(),
            'temperature': (temperature ?? 0).toDouble(),
          });
          
          if (sensorData.containsKey('battery')) {
            batteryLevel = (sensorData['battery'] ?? 85.0).toDouble();
          }
        } catch (e) {
          print('Error parsing data: $e');
        }
      }).onDone(() {
        isConnected = false;
        connectedDevice = null;
      });
    } catch (e) {
      print('Error connecting to device: $e');
      isConnected = false;
      connectedDevice = null;
    }
  }

  Future<void> disconnectDevice() async {
    try {
      if (connection != null) {
        await connection!.close();
        isConnected = false;
        connectedDevice = null;
      }
    } catch (e) {
      print('Error disconnecting: $e');
    }
  }
}

class EmergencyDetectionService {
  static final EmergencyDetectionService _instance = EmergencyDetectionService._internal();
  factory EmergencyDetectionService() => _instance;
  EmergencyDetectionService._internal();

  StreamSubscription? _sensorSub;
  Map<String, double> _lastSensorData = {};
  Map<String, dynamic>? _userProfile;
  DateTime? _lastAlertTime;
  final Duration _cooldown = Duration(minutes: 3);

  void start() {
    _sensorSub?.cancel();
    _sensorSub = SensorDataStream().sensorDataStream.listen(_onSensorData);
    _fetchUserProfile();
  }

  void stop() {
    _sensorSub?.cancel();
  }

  Future<void> _fetchUserProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
    _userProfile = doc.data();
  }

  void _onSensorData(Map<String, double> data) async {
    _lastSensorData = data;
    if (_userProfile == null) await _fetchUserProfile();
    if (_userProfile == null) return;

    if (_lastAlertTime != null && DateTime.now().difference(_lastAlertTime!) < _cooldown) return;

    // Emergency detection logic (simplified)
    double hr = data['heartRate'] ?? 0;
    double spo2 = data['spo2'] ?? 100;
    double temp = data['temperature'] ?? 36.5;
    
    bool emergency = false;
    String reason = '';
    
    if (hr > 120 || hr < 50) {
      emergency = true;
      reason = 'Abnormal heart rate detected';
    } else if (spo2 < 92) {
      emergency = true;
      reason = 'Low oxygen saturation detected';
    } else if (temp > 38.5 || temp < 35.0) {
      emergency = true;
      reason = 'Abnormal body temperature detected';
    }

    if (emergency) {
      _lastAlertTime = DateTime.now();
      await _triggerAutomaticEmergency(reason);
    }
  }

  Future<void> _triggerAutomaticEmergency(String reason) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _userProfile == null) return;
    
    final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
    final userData = userDoc.data();
    if (userData == null) return;
    
    final List<dynamic>? emergencyContactsRaw = userData['emergencyContacts'];
    final List<String> emergencyContacts = emergencyContactsRaw?.map((e) => e.toString()).toList() ?? [];
    if (emergencyContacts.isEmpty) return;
    
    final userName = userData['name']?.toString() ?? '';
    
    double? latitude;
    double? longitude;
    try {
      final position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      latitude = position.latitude;
      longitude = position.longitude;
    } catch (e) {
      print('Could not get location: $e');
    }
    
    final batch = FirebaseFirestore.instance.batch();
    for (final contactUsername in emergencyContacts) {
      try {
        final contactQuery = await FirebaseFirestore.instance
            .collection('users')
            .where('username', isEqualTo: contactUsername)
            .limit(1)
            .get();
        if (contactQuery.docs.isEmpty) continue;
        
        final contactDoc = contactQuery.docs.first;
        batch.update(contactDoc.reference, {
          'emergency': true,
          'emergencySender': _userProfile?['username'] ?? '',
          'emergencySenderName': userName,
          'emergencyTimestamp': FieldValue.serverTimestamp(),
          'emergencyReason': reason,
          if (latitude != null && longitude != null) ...{
            'emergencyLatitude': latitude,
            'emergencyLongitude': longitude,
          },
        });
      } catch (e) {
        print('Error processing contact $contactUsername: $e');
        continue;
      }
    }
    await batch.commit();
    print('Automatic emergency alert sent: $reason');
  }
}

class SensorDataStream {
  static final SensorDataStream _instance = SensorDataStream._internal();
  factory SensorDataStream() => _instance;
  SensorDataStream._internal();

  final _sensorDataController = StreamController<Map<String, double>>.broadcast();
  Stream<Map<String, double>> get sensorDataStream => _sensorDataController.stream;

  void updateSensorData(Map<String, double> data) {
    _sensorDataController.add(data);
  }

  void dispose() {
    _sensorDataController.close();
  }
}