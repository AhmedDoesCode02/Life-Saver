import 'package:flutter/material.dart';
class ServicesPage extends StatelessWidget {
  const ServicesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        ListTile(
          leading: Icon(Icons.local_car_wash),
          title: Text('Car Wash'),
          subtitle: Text('Request a car wash service'),
          trailing: Icon(Icons.arrow_forward),
        ),
        ListTile(
          leading: Icon(Icons.build),
          title: Text('Light Mechanic'),
          subtitle: Text('Request a light mechanic service'),
          trailing: Icon(Icons.arrow_forward),
        ),
        ListTile(
          leading: Icon(Icons.settings),
          title: Text('Heavy Mechanic'),
          subtitle: Text('Request a heavy mechanic service'),
          trailing: Icon(Icons.arrow_forward),
        ),
      ],
    );
  }
}
