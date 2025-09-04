import 'package:flutter/material.dart';
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          // Profile Image
          CircleAvatar(
            radius: 50,
            backgroundImage: AssetImage('assets/profile.jpg'), // Add a profile picture here
          ),
          SizedBox(height: 16),
          // User Info
          Text('John Doe', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          SizedBox(height: 8),
          Text('Age: 30 | Gender: Male'),
          SizedBox(height: 20),
          // User Stats
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              leading: Icon(Icons.directions_walk),
              title: Text('Steps Today'),
              subtitle: Text('5,000 steps'),
            ),
          ),
        ],
      ),
    );
  }
}
