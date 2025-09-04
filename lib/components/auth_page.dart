import 'package:emergency_wristband/login_page.dart';
import 'package:emergency_wristband/main.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuthPage extends StatelessWidget {
  const AuthPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          // Check if the snapshot has data
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator());
          }

          // If the user is logged in, show the home page
          if (snapshot.hasData) {
            return HomePage();
          }

          // If no user is logged in, show the login screen
          return LoginPage();
        },
      ),
    );
  }
}
