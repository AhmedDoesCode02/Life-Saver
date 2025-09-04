import 'package:flutter/material.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Life Saver',  // Updated title
          style: TextStyle(
            fontWeight: FontWeight.bold,  // Make the text bold
            fontSize: 24,  // Adjust font size as needed
          ),
        ),
        centerTitle: true,  // Center the title
      ),
      body: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          children: [
            // Card displaying heart rate
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: Icon(Icons.favorite, color: Colors.red),
                title: Text('Heart Rate'),
                subtitle: Text('72 bpm'),
              ),
            ),
            SizedBox(height: 16),
            // Card displaying blood pressure
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: Icon(Icons.local_hospital, color: Colors.blue),
                title: Text('Blood Pressure'),
                subtitle: Text('120/80 mmHg'),
              ),
            ),
            SizedBox(height: 16),
            // Card displaying movement
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: Icon(Icons.directions_walk, color: Colors.green),
                title: Text('Steps'),
                subtitle: Text('5,000 steps'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
