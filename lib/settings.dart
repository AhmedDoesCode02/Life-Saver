import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart'; // Import Firebase Auth
import 'login_page.dart'; // Import your LoginPage

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Settings'),
      ),
      body: ListView(
        children: [
          ListTile(
            leading: Icon(Icons.notifications),
            title: Text('Notifications'),
            trailing: Switch(value: true, onChanged: (bool value) {}),
          ),
          ListTile(
            leading: Icon(Icons.language),
            title: Text('Language'),
            trailing: Icon(Icons.arrow_forward),
          ),
          ListTile(
            leading: Icon(Icons.dark_mode),
            title: Text('Dark Mode'),
            trailing: Switch(value: false, onChanged: (bool value) {}),
          ),
          ListTile(
            leading: Icon(Icons.help),
            title: Text('Help & Feedback'),
          ),
          Divider(), // Add a divider for better separation
          ListTile(
            leading: Icon(Icons.logout), // Logout icon
            title: Text(
              'Logout',
              style: TextStyle(color: Colors.red), // Make it stand out
            ),
            onTap: () async {
              try {
                // Sign out from Firebase
                await FirebaseAuth.instance.signOut();

                // Navigate to the login page
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (context) => LoginPage()),
                      (route) => false, // Clear all previous routes
                );
              } catch (e) {
                // Handle errors during sign out
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Error logging out: ${e.toString()}')),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
