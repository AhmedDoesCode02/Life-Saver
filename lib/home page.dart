import 'package:flutter/material.dart';
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(  // Allows scrolling on long content
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Vitals Section
          SectionWidget(title: "Vitals", content: "Vitals data will be shown here"),

          // Friends & Emergency Contacts Section
          SectionWidget(title: "Friends & Emergency Contacts", content: "List of friends and contacts"),

          // Reminders Section
          SectionWidget(title: "Reminders", content: "Add your reminders here"),
        ],
      ),
    );
  }
}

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
