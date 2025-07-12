import 'package:flutter/material.dart';
import 'package:emergency_wristband/components/my_button.dart';
import 'package:emergency_wristband/components/my_textfield.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:emergency_wristband/main.dart';
import 'package:emergency_wristband/signup_page.dart';
import 'package:emergency_wristband/components/square_tile.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:emergency_wristband/welcome_page.dart';
class LoginPage extends StatelessWidget {
  LoginPage({super.key});

  // text editing controllers
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  // sign user in method
  void signUserIn(BuildContext context) async {
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailController.text,
        password: passwordController.text,
      );

      User? user = FirebaseAuth.instance.currentUser;
      if (user != null && !user.emailVerified) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please verify your email first!')),
        );
        FirebaseAuth.instance.signOut(); // Sign out the user if not verified
        return;
      }

      // Fetch the user document
      DocumentSnapshot userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .get();

      // Check if the user document exists
      if (userDoc.exists) {
        // Check if the weight field exists and is not '0'
        var weight = userDoc['weight'];
        if (weight == null || weight == '0') {
          // Navigate to the welcome page if weight is missing or set to '0'
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => WelcomePage()),
          );
        } else {
          // Otherwise, navigate to the home page
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => HomePage()),
          );
        }
      } else {
        // Handle case where the user document does not exist
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => WelcomePage()),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to sign in: ${e.toString()}')),
      );
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black, // Dark background
      body: SafeArea(
        child: SingleChildScrollView( // Ensures content is scrollable when keyboard is visible
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 50),
                Text(
                  'Life Saver',
                  style: TextStyle(
                    fontSize: 50, // Adjust as needed
                    fontWeight: FontWeight.bold,
                    color: Colors.white, // White text for title
                    fontFamily: 'Roboto', // Default font for the theme
                  ),
                  textAlign: TextAlign.center, // Ensure it's centered
                ),
                const SizedBox(height: 50),

                // welcome back, you've been missed!
                Text(
                  'Please enter your login details.',
                  style: TextStyle(
                    color: Colors.grey[400], // Light grey text for instruction
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 25),

                // username textfield
                MyTextField(
                  controller: emailController,
                  hintText: 'Email',
                  obscureText: false,
                ),
                const SizedBox(height: 10),

                // password textfield
                MyTextField(
                  controller: passwordController,
                  hintText: 'Password',
                  obscureText: true,
                ),
                const SizedBox(height: 10),

                // forgot password?
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 25.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'Forgot Password?',
                        style: TextStyle(color: Colors.grey[400]), // Light grey text for 'Forgot Password'
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 25, width: 250),

                // sign in button
                MyButton(

                  onTap: () => signUserIn(context),
                  buttonColor: Colors.blueGrey, // Dark button color
                  textColor: Colors.white, // White text on button
                  buttonText: 'Sign In', // Pass 'Sign In' text
                ),
                const SizedBox(height: 50, width: 250),

                // or continue with
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 25.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Divider(
                          thickness: 0.5,
                          color: Colors.grey[600], // Light grey dividers
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10.0),
                        child: Text(
                          'Or continue with',
                          style: TextStyle(color: Colors.grey[400]), // Light grey text
                        ),
                      ),
                      Expanded(
                        child: Divider(
                          thickness: 0.5,
                          color: Colors.grey[600], // Light grey dividers
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 50),

                // google + apple sign in buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    // google button
                    SquareTile(imagePath: 'lib/images/google.png'),
                    SizedBox(width: 25),
                    // apple button
                    SquareTile(imagePath: 'lib/images/apple.png')
                  ],
                ),
                const SizedBox(height: 50),

                // not a member? register now
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Not a member?',
                      style: TextStyle(color: Colors.grey[400]), // Light grey text
                    ),
                    const SizedBox(width: 4),
                    GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => SignUpPage()),
                        );
                      },
                      child: const Text(
                        'Register now',
                        style: TextStyle(
                          color: Colors.blue, // Blue for registration link
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                )
              ],
            ),
          ),
        ),
      ),
    );
  }
}
