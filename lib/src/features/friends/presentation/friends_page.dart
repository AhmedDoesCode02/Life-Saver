import 'package:flutter/material.dart';

class FriendsPage extends StatelessWidget {
  const FriendsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Emergency Contacts',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(Icons.person),
                ),
                title: Text('Jane Smith'),
                subtitle: Text('Sister'),
                trailing: Icon(Icons.phone),
                onTap: () {
                  // TODO: Call contact
                },
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(Icons.person),
                ),
                title: Text('Dr. Johnson'),
                subtitle: Text('Family Doctor'),
                trailing: Icon(Icons.phone),
                onTap: () {
                  // TODO: Call contact
                },
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  // TODO: Add new contact
                },
                icon: Icon(Icons.add),
                label: Text('Add Emergency Contact'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}