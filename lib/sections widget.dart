import 'package:flutter/material.dart';

class SectionWidget extends StatelessWidget {
  final String title;
  final String content;

  const SectionWidget({super.key, required this.title, required this.content});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Card(
        child: ListTile(
          title: Text(title),
          subtitle: Text(content),
          onTap: () {
            // Placeholder for tap functionality
          },
        ),
      ),
    );
  }
}
