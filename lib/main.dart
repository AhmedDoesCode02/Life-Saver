import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'dart:io';
import 'firebase_options.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'login_page.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:badges/badges.dart' as badges;
import 'emergency_screen.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:permission_handler/permission_handler.dart' as permission_handler;
import 'dart:async';
import 'dart:convert';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:location/location.dart' as location;
import 'package:geolocator/geolocator.dart';

// Handle background messages
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Update the emergency state in Firestore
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

// Add this class at the top level of the file, before the MyApp class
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
      print('Connected to ${device.name}');

      isConnected = true;
      connectedDevice = device;

      // Listen for incoming data
      connection!.input!.listen((data) {
        try {
          String jsonString = String.fromCharCodes(data);
          print('Received: $jsonString');
          
          // Parse the JSON data
          jsonString = jsonString.trim();
          if (!jsonString.startsWith('{')) {
            jsonString = '{' + jsonString;
          }
          if (!jsonString.endsWith('}')) {
            jsonString = jsonString + '}';
          }
          
          Map<String, dynamic> sensorData = json.decode(jsonString);
          
          // Parse all fields from ESP32
          final accel = sensorData['accel'] ?? {};
          final gyro = sensorData['gyro'] ?? {};
          final temp = sensorData['temp'] ?? {};
          final pulse = sensorData['pulse'] ?? {};
          
          SensorDataStream().updateSensorData({
            'accel_x': (accel['x'] ?? 0).toDouble(),
            'accel_y': (accel['y'] ?? 0).toDouble(),
            'accel_z': (accel['z'] ?? 0).toDouble(),
            'gyro_x': (gyro['x'] ?? 0).toDouble(),
            'gyro_y': (gyro['y'] ?? 0).toDouble(),
            'gyro_z': (gyro['z'] ?? 0).toDouble(),
            'temp_object': (temp['object'] ?? 0).toDouble(),
            'temp_ambient': (temp['ambient'] ?? 0).toDouble(),
            'heartrate': (pulse['heartrate'] ?? 0).toDouble(),
            'spo2': (pulse['spo2'] ?? 0).toDouble(),
          });
          
          // Update battery level if present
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

    // Cooldown check
    if (_lastAlertTime != null && DateTime.now().difference(_lastAlertTime!) < _cooldown) return;

    // Extract user info
    int age = int.tryParse(_userProfile?['age']?.toString() ?? '') ?? 30;
    String gender = (_userProfile?['gender'] ?? 'male').toString().toLowerCase();
    List<String> conditions = List<String>.from(_userProfile?['pre_existing_conditions'] ?? []);
    bool isElderly = age >= 65;
    bool hasDiabetes = conditions.contains('Diabetes');
    bool hasCardio = conditions.contains('Cardiovascular disease');
    bool hasCOPD = conditions.contains('COPD/Asthma');
    bool hasCKD = conditions.contains('Chronic kidney disease');
    bool isImmuno = conditions.contains('Immunocompromised');

    // Extract sensor data
    double hr = data['heartrate'] ?? 0;
    double spo2 = data['spo2'] ?? 100;
    double temp = data['temp_object'] ?? 36.5;
    double accelX = data['accel_x'] ?? 0;
    double accelY = data['accel_y'] ?? 0;
    double accelZ = data['accel_z'] ?? 0;
    double gyroX = data['gyro_x'] ?? 0;
    double gyroY = data['gyro_y'] ?? 0;
    double gyroZ = data['gyro_z'] ?? 0;

    // --- Decision Tree Logic ---
    // 1. Heart Rate thresholds
    double hrHigh = 110;
    if (age >= 45 && age < 60) hrHigh = 100;
    if (age >= 60) hrHigh = 95;
    if (hasDiabetes || hasCardio) hrHigh -= 10;
    if (isElderly && (hasCOPD || hasCardio)) hrHigh -= 5;
    double hrLow = 50;

    // 2. SpO2 thresholds
    double spo2Emergency = 92;
    if (hasCOPD || hasDiabetes || isElderly) spo2Emergency = 94;

    // 3. Temperature thresholds
    bool fever = temp > 38.0;
    bool hypothermia = temp < 35.0;

    // 4. Motion/Fall detection (simple: large accel/gyro spike)
    bool fallDetected = (accelX.abs() > 15 || accelY.abs() > 15 || accelZ.abs() > 15) &&
                       (gyroX.abs() > 100 || gyroY.abs() > 100 || gyroZ.abs() > 100);

    // 5. Alerts
    bool hrAlert = hr > hrHigh || (hr < hrLow && hr > 0);
    bool spo2Alert = spo2 <= spo2Emergency;
    bool tempAlert = fever || hypothermia;

    // Escalation: 2+ alerts or fall
    int alertCount = 0;
    if (hrAlert) alertCount++;
    if (spo2Alert) alertCount++;
    if (tempAlert) alertCount++;
    if (fallDetected) alertCount++;

    bool emergency = false;
    String reason = '';
    if (fallDetected) {
      emergency = true;
      reason = 'Fall detected';
    } else if (alertCount >= 2) {
      emergency = true;
      reason = 'Multiple critical health alerts';
    } else if (spo2Alert && (isElderly || hasDiabetes || hasCOPD)) {
      emergency = true;
      reason = 'Low SpO₂ in high-risk user';
    } else if (hrAlert && (isElderly || hasCardio)) {
      emergency = true;
      reason = 'Abnormal heart rate in high-risk user';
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
    final userFullName = userData['name']?.toString() ?? '';
    // Get location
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
        final contactData = contactDoc.data();
        final String? fcmToken = contactData['fcmToken']?.toString();
        if (fcmToken != null && fcmToken.isNotEmpty) {
          try {
            await FirebaseMessaging.instance.sendMessage(
              to: fcmToken,
              data: {
                'emergency': 'true',
                'sender': _userProfile?['username'] ?? '',
                'senderName': userName,
                'reason': reason,
                if (latitude != null && longitude != null) ...{
                  'latitude': latitude.toString(),
                  'longitude': longitude.toString(),
                },
              },
            );
          } catch (e) {
            print('Error sending FCM message: $e');
          }
        }
        batch.update(contactDoc.reference, {
          'emergency': true,
          'emergencySender': _userProfile?['username'] ?? '',
          'emergencySenderName': userFullName,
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

// Start the service in main()
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Initialize Awesome Notifications
  await AwesomeNotifications().initialize(
    null, // null means use default app icon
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
    debug: true, // Enable debug mode
  );

  // Request notification permissions
  await AwesomeNotifications().isNotificationAllowed().then((isAllowed) {
    if (!isAllowed) {
      AwesomeNotifications().requestPermissionToSendNotifications();
    }
  });

  // Set up background message handler
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  // Request FCM permissions
  await FirebaseMessaging.instance.requestPermission(
    alert: true,
    badge: true,
    sound: true,
    provisional: false,
  );

  // Handle foreground messages
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    print('Got a message whilst in the foreground!');
    print('Message data: ${message.data}');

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

        // Show local notification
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

  // Handle notification taps
  AwesomeNotifications().setListeners(
    onActionReceivedMethod: (ReceivedAction receivedAction) async {
      print('Notification tapped: ${receivedAction.payload}');
      // Handle notification tap here
    },
  );

  // Get FCM token and save it to user's document
  FirebaseMessaging.instance.getToken().then((token) {
    if (token != null && FirebaseAuth.instance.currentUser != null) {
      print('FCM Token for testing: $token');
      FirebaseFirestore.instance
          .collection('users')
          .doc(FirebaseAuth.instance.currentUser!.uid)
          .update({'fcmToken': token.toString()})
          .then((_) => print('FCM Token saved successfully'))
          .catchError((error) => print('Error saving FCM token: $error'));
    }
  });

  // Listen for token refresh
  FirebaseMessaging.instance.onTokenRefresh.listen((token) {
    if (FirebaseAuth.instance.currentUser != null) {
      FirebaseFirestore.instance
          .collection('users')
          .doc(FirebaseAuth.instance.currentUser!.uid)
          .update({'fcmToken': token.toString()});
    }
  });

  runApp(MyApp());
  EmergencyDetectionService().start();
}

extension Capitalize on String {
  String capitalize() {
    if (isEmpty) return this;
    return this[0].toUpperCase() + substring(1).toLowerCase();
  }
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
  void initState() {
    super.initState();
    _requestPermissions();
  }

  Future<void> _requestPermissions() async {
    // Request each permission individually to trigger system dialogs
    await permission_handler.Permission.bluetooth.request();
    await permission_handler.Permission.bluetoothScan.request();
    await permission_handler.Permission.bluetoothConnect.request();
    await permission_handler.Permission.location.request();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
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
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, authSnapshot) {
          if (authSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!authSnapshot.hasData) {
            return LoginPage();
          }

          // User is signed in, now check for emergency
          return StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(authSnapshot.data!.uid)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasData) {
                final data = snapshot.data!.data() as Map<String, dynamic>?;
                if (data != null && data['emergency'] == true) {
                  return EmergencyScreen(
                    userName: data['emergencySender'] ?? 'Unknown',
                    userFullName: data['emergencySenderName'] ?? 'Unknown User',
                    onAcknowledge: () async {
                      await snapshot.data!.reference.update({'emergency': false});
                    },
                    latitude: (data['emergencyLatitude'] is num) ? (data['emergencyLatitude'] as num).toDouble() : null,
                    longitude: (data['emergencyLongitude'] is num) ? (data['emergencyLongitude'] as num).toDouble() : null,
                    reason: data['emergencyReason'] as String?,
                  );
                }
              }
              return HomePage();
            },
          );
        },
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
    DashboardPage(),
    DevicePage(),
    ProfilePage(),
    FriendsPage(),
    SettingsPage(),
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
      ),
      body: _widgetOptions.elementAt(_selectedIndex),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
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

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  // Add variables to store sensor data
  double ir = 0;
  double bpm = 0;
  double avgBpm = 0;
  double spo2 = 0;
  late StreamSubscription _sensorSubscription;

  @override
  void initState() {
    super.initState();
    _sensorSubscription = SensorDataStream().sensorDataStream.listen((data) {
      setState(() {
        ir = data['ir'] ?? ir;
        bpm = data['bpm'] ?? bpm;
        avgBpm = data['avgBpm'] ?? avgBpm;
        spo2 = data['spo2'] ?? spo2;
      });
    });
  }

  @override
  void dispose() {
    _sensorSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Text(
              'Today\'s Stats',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 24),
            
            // Main Stats Card
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Heart Rate',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                          ),
                        ),
                        Icon(Icons.favorite, color: colors.error, size: 24),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Current',
                              style: TextStyle(
                                fontSize: 14,
                                color: colors.onSurface.withOpacity(0.7),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${bpm.toStringAsFixed(0)} BPM',
                              style: TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                                color: colors.primary,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Average',
                              style: TextStyle(
                                fontSize: 14,
                                color: colors.onSurface.withOpacity(0.7),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${avgBpm.toStringAsFixed(0)} BPM',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w500,
                                color: colors.secondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            
            // Secondary Stats
            Row(
              children: [
                Expanded(
                  child: Card(
                    elevation: 4,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.bloodtype, color: colors.primary, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                'SpO₂',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: colors.onSurface.withOpacity(0.7),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${spo2.toStringAsFixed(1)}%',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: colors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Card(
                    elevation: 4,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.battery_full, color: colors.secondary, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                'Battery',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: colors.onSurface.withOpacity(0.7),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '85%',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: colors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            
            // Health Tips Section
            Text(
              'Health Tips',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.health_and_safety, color: colors.primary, size: 24),
                        const SizedBox(width: 12),
                        Text(
                          'Heart Rate Zones',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Your current heart rate is within the normal range. Remember to stay hydrated and take regular breaks during physical activity.',
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.onSurface.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DevicePage extends StatefulWidget {
  const DevicePage({super.key});

  @override
  State<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends State<DevicePage> {
  List<BluetoothDevice> discoveredDevices = [];
  bool isScanning = false;
  final bluetoothManager = BluetoothManager();

  @override
  void initState() {
    super.initState();
    _initializeBluetooth();
  }

  Future<void> _initializeBluetooth() async {
    try {
      // Request permissions
      await permission_handler.Permission.bluetooth.request();
      await permission_handler.Permission.bluetoothConnect.request();
      await permission_handler.Permission.location.request();

      // Start scanning
      await _startScan();
    } catch (e) {
      print('Error initializing Bluetooth: $e');
      setState(() {
        // Update UI to show error
      });
    }
  }

  Future<void> _startScan() async {
    setState(() {
      isScanning = true;
      discoveredDevices.clear();
    });

    try {
      // Get paired devices
      List<BluetoothDevice> pairedDevices = await FlutterBluetoothSerial.instance.getBondedDevices();
      setState(() {
        discoveredDevices = pairedDevices;
        isScanning = false;
      });
    } catch (e) {
      print('Error scanning: $e');
      setState(() {
        isScanning = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          Center(
            child: Image.asset('assets/images/wristband.png', height: 150),
          ),
          SizedBox(height: 16),
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              leading: Icon(Icons.battery_full, color: Colors.amber),
              title: Text('Battery Status'),
              subtitle: Text('${bluetoothManager.batteryLevel.toStringAsFixed(1)}% remaining'),
            ),
          ),
          SizedBox(height: 16),
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              leading: Icon(
                bluetoothManager.isConnected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                color: bluetoothManager.isConnected ? Colors.blue : Colors.grey,
              ),
              title: Text('Bluetooth Status'),
              subtitle: Text(bluetoothManager.isConnected ? 'Connected to ${bluetoothManager.connectedDevice?.name ?? "Unknown"}' : 'Disconnected'),
              trailing: bluetoothManager.isConnected
                  ? ElevatedButton(
                      onPressed: () => bluetoothManager.disconnectDevice(),
                      child: Text('Disconnect'),
                    )
                  : ElevatedButton(
                      onPressed: _startScan,
                      child: Text('Scan'),
                    ),
            ),
          ),
          if (!bluetoothManager.isConnected && discoveredDevices.isNotEmpty) ...[
            SizedBox(height: 16),
            Text(
              'Available Devices',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: discoveredDevices.length,
                itemBuilder: (context, index) {
                  final device = discoveredDevices[index];
                  return Card(
                    child: ListTile(
                      leading: Icon(Icons.bluetooth),
                      title: Text(device.name?.isNotEmpty == true ? device.name! : 'Unknown Device'),
                      subtitle: Text(device.address),
                      trailing: ElevatedButton(
                        onPressed: () => bluetoothManager.connectToDevice(device),
                        child: Text('Connect'),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  _ProfilePageState createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final nameController = TextEditingController();
  final usernameController = TextEditingController();
  final ageController = TextEditingController();
  final weightController = TextEditingController();
  final heightController = TextEditingController();
  String gender = 'male';
  List<String> preExistingConditions = [];
  bool _hasUnsavedChanges = false;

  final List<String> allPreExistingConditions = [
    'Diabetes',
    'Hypertension',
    'Cardiovascular disease',
    'COPD/Asthma',
    'Chronic kidney disease',
    'Immunocompromised',
  ];

  @override
  void initState() {
    super.initState();
    _getUserData();
    // Add listeners to all controllers to track changes
    nameController.addListener(_onFieldChanged);
    ageController.addListener(_onFieldChanged);
    weightController.addListener(_onFieldChanged);
    heightController.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    setState(() {
      _hasUnsavedChanges = true;
    });
  }

  Future<bool> _onWillPop() async {
    if (!_hasUnsavedChanges) return true;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unsaved Changes'),
        content: const Text('Do you wish to save changes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.primary,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (result == true) {
      await _saveUserData();
    }
    return true;
  }

  @override
  void dispose() {
    nameController.removeListener(_onFieldChanged);
    ageController.removeListener(_onFieldChanged);
    weightController.removeListener(_onFieldChanged);
    heightController.removeListener(_onFieldChanged);
    nameController.dispose();
    usernameController.dispose();
    ageController.dispose();
    weightController.dispose();
    heightController.dispose();
    super.dispose();
  }

  Future<void> _getUserData() async {
    var user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      var userData = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      var data = userData.data();

      nameController.text = data?['name'] ?? '';
      usernameController.text = data?['username'] ?? '';
      ageController.text = data?['age'] ?? '';
      weightController.text = data?['weight'] ?? '';
      heightController.text = data?['height'] ?? '';
      gender = data?['gender'] ?? 'male';
      preExistingConditions = List<String>.from(data?['pre_existing_conditions'] ?? []);
      setState(() {
        _hasUnsavedChanges = false;
      });
    }
  }

  Future<void> _saveUserData() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save Changes'),
        content: const Text('Are you sure you want to save changes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.primary,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (result == true) {
      var user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'name': nameController.text,
          'age': ageController.text,
          'weight': weightController.text,
          'height': heightController.text,
          'gender': gender,
          'pre_existing_conditions': preExistingConditions,
        });
        setState(() {
          _hasUnsavedChanges = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Changes saved successfully')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                nameController.text.isNotEmpty ? nameController.text : '-',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text(
                'Username: ${usernameController.text}',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.normal),
              ),
              SizedBox(height: 16),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextField(
                controller: ageController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Age'),
              ),
              TextField(
                controller: weightController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Weight'),
              ),
              TextField(
                controller: heightController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Height'),
              ),
              const SizedBox(height: 16),
              const Text('Gender'),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Radio<String>(
                    value: 'male',
                    groupValue: gender,
                    onChanged: (String? value) {
                      setState(() {
                        gender = value!;
                        _hasUnsavedChanges = true;
                      });
                    },
                  ),
                  const Text('Male'),
                  Radio<String>(
                    value: 'female',
                    groupValue: gender,
                    onChanged: (String? value) {
                      setState(() {
                        gender = value!;
                        _hasUnsavedChanges = true;
                      });
                    },
                  ),
                  const Text('Female'),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Pre-existing conditions'),
              Column(
                children: allPreExistingConditions.map((condition) => CheckboxListTile(
                  title: Text(condition),
                  value: preExistingConditions.contains(condition),
                  onChanged: (bool? value) {
                    setState(() {
                      if (value == true) {
                        preExistingConditions.add(condition);
                      } else {
                        preExistingConditions.remove(condition);
                      }
                      _hasUnsavedChanges = true;
                    });
                  },
                )).toList(),
              ),
              SizedBox(height: 20),
              ElevatedButton(
                onPressed: _saveUserData,
                child: const Text('Save Changes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key});

  @override
  _FriendsPageState createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String? _currentUsername;

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
  }

  Future<void> _loadCurrentUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      setState(() {
        _currentUsername = doc['username'];
      });
    }
  }

  Stream<List<Map<String, dynamic>>> _getFriendRequests() {
    if (_currentUsername == null) return const Stream.empty();

    return FirebaseFirestore.instance
        .collection('friendRequests')
        .where('receiver', isEqualTo: _currentUsername)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .asyncMap((snapshot) async {
      final requests = await Future.wait(
        snapshot.docs.map((doc) async {
          final sender = doc['sender'];
          final userDoc = await FirebaseFirestore.instance
              .collection('users')
              .where('username', isEqualTo: sender)
              .limit(1)
              .get();

          return {
            'id': doc.id,
            'sender': sender,
            'name': userDoc.docs.first.get('name') ?? sender,
            'timestamp': doc['timestamp']?.toDate(),
          };
        }),
      );
      return requests;
    });
  }

  Stream<List<Map<String, dynamic>>> _getFriendsList() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _currentUsername == null) return const Stream.empty();

    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .asyncMap((doc) async {
      final friends = List<String>.from(doc['friends'] ?? []);
      final emergencyContacts = List<String>.from(doc['emergencyContacts'] ?? []);

      final friendsData = await Future.wait(
        friends.map((username) async {
          final friendDoc = await FirebaseFirestore.instance
              .collection('users')
              .where('username', isEqualTo: username)
              .limit(1)
              .get();

          return {
            'username': username,
            'name': friendDoc.docs.first.get('name') ?? username,
            'isEmergency': emergencyContacts.contains(username),
          };
        }),
      );

      return friendsData;
    });
  }

  Future<void> _sendFriendRequest() async {
    if (_searchQuery.isEmpty || _currentUsername == null) return;

    try {
      final receiverQuery = await FirebaseFirestore.instance
          .collection('users')
          .where('username', isEqualTo: _searchQuery)
          .limit(1)
          .get();

      if (receiverQuery.docs.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('User not found')),
        );
        return;
      }

      final existingRequest = await FirebaseFirestore.instance
          .collection('friendRequests')
          .where('sender', isEqualTo: _currentUsername)
          .where('receiver', isEqualTo: _searchQuery)
          .limit(1)
          .get();

      if (existingRequest.docs.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Request already sent')),
        );
        return;
      }

      await FirebaseFirestore.instance.collection('friendRequests').add({
        'sender': _currentUsername,
        'receiver': _searchQuery,
        'status': 'pending',
        'timestamp': FieldValue.serverTimestamp(),
      });

      _searchController.clear();
      setState(() => _searchQuery = '');
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    }
  }

  Future<void> _handleFriendRequest(String requestId, bool accept) async {
    try {
      final requestRef = FirebaseFirestore.instance
          .collection('friendRequests')
          .doc(requestId);

      if (!accept) {
        await requestRef.delete();
        return;
      }

      final requestDoc = await requestRef.get();
      final sender = requestDoc['sender'];
      final receiver = requestDoc['receiver'];

      final batch = FirebaseFirestore.instance.batch();

      final senderQuery = await FirebaseFirestore.instance
          .collection('users')
          .where('username', isEqualTo: sender)
          .limit(1)
          .get();
      if (senderQuery.docs.isNotEmpty) {
        batch.update(senderQuery.docs.first.reference, {
          'friends': FieldValue.arrayUnion([receiver]),
        });
      }

      final receiverQuery = await FirebaseFirestore.instance
          .collection('users')
          .where('username', isEqualTo: receiver)
          .limit(1)
          .get();
      if (receiverQuery.docs.isNotEmpty) {
        batch.update(receiverQuery.docs.first.reference, {
          'friends': FieldValue.arrayUnion([sender]),
        });
      }

      batch.delete(requestRef);
      await batch.commit();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error handling request: ${e.toString()}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: _buildSearchBar(colors),
            ),
            SliverPadding(
              padding: const EdgeInsets.only(top: 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _buildSectionHeader('Pending Requests', Icons.person_add),
                ]),
              ),
            ),
            _buildFriendRequestsList(colors),
            SliverPadding(
              padding: const EdgeInsets.only(top: 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _buildSectionHeader('Your Friends', Icons.group),
                ]),
              ),
            ),
            _buildFriendsList(colors),
            const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
          ],
        ),
      ),
    floatingActionButton: Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        FloatingActionButton.extended(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => EmergencyScreen(
                  userName: "Test Emergency",
                  userFullName: "Test User",
                  onAcknowledge: () {
                    Navigator.pop(context);
                  },
                ),
              ),
            );
          },
          icon: const Icon(Icons.warning_amber),
          label: const Text('SIMULATION'),
          backgroundColor: Colors.orange,
          foregroundColor: Colors.white,
        ),
        const SizedBox(width: 16),
        FloatingActionButton.extended(
          onPressed: _triggerEmergencyTest,
          icon: const Icon(Icons.warning),
          label: const Text('EMERGENCY TEST'),
          backgroundColor: Colors.red,
          foregroundColor: Colors.white,
        ),
      ],
    )
    );
  }
  Future<void> _triggerEmergencyTest() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _currentUsername == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('User not logged in')),
      );
      return;
    }

    try {
      // Get current user's emergency contacts
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (!userDoc.exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('User profile not found')),
        );
        return;
      }

      final userData = userDoc.data();
      if (userData == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('User data not found')),
        );
        return;
      }

      // Safely get emergency contacts with null check
      final List<dynamic>? emergencyContactsRaw = userData['emergencyContacts'];
      final List<String> emergencyContacts = emergencyContactsRaw?.map((e) => e.toString()).toList() ?? [];

      if (emergencyContacts.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No emergency contacts set!')),
        );
        return;
      }

      // Get current user's name
      final userName = userData['name']?.toString() ?? _currentUsername!;
      final userFullName = userData['name']?.toString() ?? _currentUsername!;

      // Get current location
      double? latitude;
      double? longitude;
      try {
        final position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
        latitude = position.latitude;
        longitude = position.longitude;
      } catch (e) {
        print('Could not get location: $e');
        // Optionally, show a message or continue without location
      }

      // Create a batch write
      final batch = FirebaseFirestore.instance.batch();

      // For each emergency contact username, find their document and send notification
      for (final contactUsername in emergencyContacts) {
        try {
          // Query to find the user document with matching username
          final contactQuery = await FirebaseFirestore.instance
              .collection('users')
              .where('username', isEqualTo: contactUsername)
              .limit(1)
              .get();

          if (contactQuery.docs.isEmpty) {
            print('No user found with username: $contactUsername');
            continue;
          }

          final contactDoc = contactQuery.docs.first;
          final contactData = contactDoc.data();
          
          if (contactData == null) {
            print('Contact data is null for user: $contactUsername');
            continue;
          }

          // Get FCM token safely
          final String? fcmToken = contactData['fcmToken']?.toString();

          if (fcmToken != null && fcmToken.isNotEmpty) {
            try {
              // Send FCM notification (location included if available)
              await FirebaseMessaging.instance.sendMessage(
                to: fcmToken,
                data: {
                  'emergency': 'true',
                  'sender': _currentUsername!,
                  'senderName': userName,
                  if (latitude != null && longitude != null) ...{
                    'latitude': latitude.toString(),
                    'longitude': longitude.toString(),
                  },
                },
              );
            } catch (e) {
              print('Error sending FCM message: $e');
              // Continue with the update even if FCM fails
            }
          }

          // Update the contact's document with emergency field set to true and location
          batch.update(contactDoc.reference, {
            'emergency': true,
            'emergencySender': _currentUsername!,
            'emergencySenderName': userFullName,
            'emergencyTimestamp': FieldValue.serverTimestamp(),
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

      // Commit all updates
      await batch.commit();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Emergency test sent to all emergency contacts')),
      );
    } catch (e) {
      print('Error in emergency test: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error sending emergency test: $e')),
      );
    }
  }
  Widget _buildSearchBar(ColorScheme colors) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search by username...',
                  border: InputBorder.none,
                  icon: Icon(Icons.search, color: colors.primary),
                  hintStyle: TextStyle(color: colors.onSurface.withOpacity(0.5)),
                ),
                style: TextStyle(color: colors.onSurface),
                onChanged: (value) => setState(() => _searchQuery = value.trim()),
              ),
            ),
            IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.send, color: Colors.white),
              ),
              onPressed: _sendFriendRequest,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 24),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildFriendRequestsList(ColorScheme colors) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _getFriendRequests(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return SliverFillRemaining(child: Center(child: CircularProgressIndicator()));
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No pending requests',
                  style: TextStyle(
                    color: colors.onSurface.withOpacity(0.5),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
          );
        }

        return SliverList(
          delegate: SliverChildBuilderDelegate(
                (context, index) {
              final request = snapshot.data![index];
              return _buildRequestItem(request, colors);
            },
            childCount: snapshot.data!.length,
          ),
        );
      },
    );
  }

  Widget _buildRequestItem(Map<String, dynamic> request, ColorScheme colors) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: colors.primaryContainer,
          child: Text(
            request['name'][0],
            style: TextStyle(
              color: colors.onPrimaryContainer,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          request['name'],
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
        subtitle: Text(
          '@${request['sender']}',
          style: TextStyle(color: colors.onSurface.withOpacity(0.7)),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Container(
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(6),
                child: Icon(Icons.check, color: colors.primary, size: 20),
              ),
              onPressed: () => _handleFriendRequest(request['id'], true),
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: Container(
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(6),
                child: Icon(Icons.close, color: colors.error, size: 20),
              ),
              onPressed: () => _handleFriendRequest(request['id'], false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFriendsList(ColorScheme colors) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _getFriendsList(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return SliverFillRemaining(child: Center(child: CircularProgressIndicator()));
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'Start adding friends to see them here!',
                  style: TextStyle(
                    color: colors.onSurface.withOpacity(0.5),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
          );
        }

        return SliverList(
          delegate: SliverChildBuilderDelegate(
                (context, index) {
              final friend = snapshot.data![index];
              return _buildFriendItem(friend, colors);
            },
            childCount: snapshot.data!.length,
          ),
        );
      },
    );
  }

  Widget _buildFriendItem(Map<String, dynamic> friend, ColorScheme colors) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: colors.primaryContainer,
                  child: Text(
                    friend['name'][0],
                    style: TextStyle(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        friend['name'],
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        '@${friend['username']}',
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.onSurface.withOpacity(0.7),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.delete_outline, color: colors.error),
                  onPressed: () => _showRemoveFriendDialog(friend['username']),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: friend['isEmergency'] 
                    ? colors.errorContainer.withOpacity(0.2)
                    : colors.surfaceVariant.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.emergency,
                        size: 20,
                        color: friend['isEmergency'] 
                            ? colors.error
                            : colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Emergency Contact',
                        style: TextStyle(
                          color: friend['isEmergency'] 
                              ? colors.error
                              : colors.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  Switch(
                    value: friend['isEmergency'],
                    activeColor: colors.error,
                    onChanged: (value) => _showEmergencyContactDialog(
                      friend['username'],
                      value,
                      friend['name'],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showRemoveFriendDialog(String username) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Friend'),
        content: Text('Are you sure you want to remove this friend?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (result == true) {
      await _removeFriend(username);
    }
  }

  Future<void> _showEmergencyContactDialog(
    String username,
    bool newValue,
    String friendName,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(newValue ? 'Set as Emergency Contact' : 'Remove as Emergency Contact'),
        content: Text(
          newValue
              ? 'Are you sure you want to set $friendName as an emergency contact? They will be notified in case of an emergency.'
              : 'Are you sure you want to remove $friendName as an emergency contact? They will no longer be notified in case of an emergency.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: newValue
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.primary,
            ),
            child: Text(newValue ? 'Set as Emergency Contact' : 'Remove'),
          ),
        ],
      ),
    );

    if (result == true) {
      await _updateEmergencyContact(username, newValue);
    }
  }

  Future<void> _updateEmergencyContact(String username, bool isEmergency) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({
        'emergencyContacts': isEmergency
            ? FieldValue.arrayUnion([username])
            : FieldValue.arrayRemove([username]),
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update emergency contact')),
      );
    }
  }

  Future<void> _removeFriend(String username) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final batch = FirebaseFirestore.instance.batch();

      batch.update(
        FirebaseFirestore.instance.collection('users').doc(user.uid),
        {
          'friends': FieldValue.arrayRemove([username]),
          'emergencyContacts': FieldValue.arrayRemove([username]),
        },
      );

      final friendQuery = await FirebaseFirestore.instance
          .collection('users')
          .where('username', isEqualTo: username)
          .limit(1)
          .get();

      if (friendQuery.docs.isNotEmpty) {
        batch.update(
          friendQuery.docs.first.reference,
          {
            'friends': FieldValue.arrayRemove([_currentUsername]),
            'emergencyContacts': FieldValue.arrayRemove([_currentUsername]),
          },
        );
      }

      await batch.commit();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error removing friend: ${e.toString()}')),
      );
    }
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late bool _isDarkMode;

  @override
  void initState() {
    super.initState();
    _isDarkMode = MyApp.of(context)?._themeMode == ThemeMode.dark;
  }

  Future<void> _showLogoutDialog() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (result == true) {
      try {
        await FirebaseAuth.instance.signOut();
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => LoginPage()),
          (route) => false,
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error logging out: ${e.toString()}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListView(
        children: [
          ListTile(
            leading: Icon(Icons.notifications),
            title: Text('Notifications'),
            trailing: Switch(value: true, onChanged: (bool value) {}),
          ),
          ListTile(
            leading: const Icon(Icons.dark_mode),
            title: const Text('Dark Mode'),
            trailing: Switch(
              value: _isDarkMode,
              onChanged: (value) {
                setState(() {
                  _isDarkMode = value;
                });
                MyApp.of(context)?.toggleTheme(value);
              },
            ),
          ),
          ListTile(
            leading: Icon(Icons.logout),
            title: Text('Logout'),
            onTap: _showLogoutDialog,
          ),
        ],
      ),
    );
  }
}

class EmergencyScreen extends StatefulWidget {
  final String userName;
  final String userFullName;
  final VoidCallback onAcknowledge;
  final double? latitude;
  final double? longitude;
  final String? reason;

  const EmergencyScreen({
    Key? key,
    required this.userName,
    required this.userFullName,
    required this.onAcknowledge,
    this.latitude,
    this.longitude,
    this.reason,
  }) : super(key: key);

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  late AnimationController _colorController;
  late Animation<Color?> _colorAnimation;
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    _initializeAnimations();
    _playEmergencySound();
  }

  void _initializeAnimations() {
    // Pulse animation
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.2).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );

    // Color transition animation
    _colorController = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    );

    _colorAnimation = ColorTween(
      begin: Colors.red.shade900,
      end: Colors.black,
    ).animate(
      CurvedAnimation(
        parent: _colorController,
        curve: Curves.easeInOut,
      ),
    );

    _pulseController.repeat(reverse: true);
    _colorController.repeat(reverse: true);
  }

  Future<void> _playEmergencySound() async {
    try {
      await _audioPlayer.play(AssetSource('sounds/emergency_beep.mp3'));
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      setState(() => _isPlaying = true);
    } catch (e) {
      print('Error playing sound: $e');
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _colorController.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: Listenable.merge([_pulseAnimation, _colorAnimation]),
        builder: (context, child) {
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  _colorAnimation.value ?? Colors.red.shade900,
                  Colors.black,
                ],
              ),
            ),
            child: Stack(
              children: [
                // Pulsing background
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _pulseAnimation,
                    builder: (context, child) {
                      return Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: (_colorAnimation.value ?? Colors.red.shade900).withOpacity(0.2 * _pulseAnimation.value),
                        ),
                        margin: EdgeInsets.all(50 * _pulseAnimation.value),
                      );
                    },
                  ),
                ),
                // Main content
                SafeArea(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 40),
                      // Emergency icon
                      AnimatedBuilder(
                        animation: _pulseAnimation,
                        builder: (context, child) {
                          return Transform.scale(
                            scale: _pulseAnimation.value,
                            child: Icon(
                              Icons.warning_rounded,
                              size: 100,
                              color: Colors.white,
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 40),
                      // Emergency text
                      Text(
                        'EMERGENCY ALERT',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(height: 20),
                      // User name
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Column(
                          children: [
                            Text(
                              widget.userFullName,
                              style: const TextStyle(
                                fontSize: 24,
                                color: Colors.white,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '@${widget.userName}',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.white.withOpacity(0.7),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.reason != null && widget.reason!.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Text(
                            'Reason: ${widget.reason}',
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.white,
                              fontWeight: FontWeight.w500,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                      if (widget.latitude != null && widget.longitude != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'Last Known Location:',
                                style: TextStyle(
                                  fontSize: 16,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Lat:  ${widget.latitude!.toStringAsFixed(6)}',
                                style: TextStyle(
                                  fontSize: 15,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                'Lng: ${widget.longitude!.toStringAsFixed(6)}',
                                style: TextStyle(
                                  fontSize: 15,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      // Instructions
                      Container(
                        padding: const EdgeInsets.all(20),
                        margin: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          children: [
                            Text(
                              'This person needs your help immediately!',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 18,
                                color: Colors.white.withOpacity(0.9),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Please check on them as soon as possible.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.white.withOpacity(0.7),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      // Acknowledge button
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: ElevatedButton(
                          onPressed: () {
                            _audioPlayer.stop();
                            widget.onAcknowledge();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.red.shade900,
                            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                            elevation: 5,
                          ),
                          child: const Text(
                            'ACKNOWLEDGE EMERGENCY',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
