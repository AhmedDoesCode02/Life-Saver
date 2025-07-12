import 'package:flutter/material.dart';

class DevicePage extends StatelessWidget {
  const DevicePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Device")),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text("Device Stats", style: Theme.of(context).textTheme.headlineMedium),
            SizedBox(height: 20),
            Text("Battery Level: 80%", style: Theme.of(context).textTheme.bodyLarge),
            Text("Connection Status: Connected", style: Theme.of(context).textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}
