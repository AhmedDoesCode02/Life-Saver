import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:emergency_wristband/main.dart'; // Adjust the import path if needed

class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  _WelcomePageState createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  final nameController = TextEditingController();
  final ageController = TextEditingController();
  final weightController = TextEditingController();
  final heightController = TextEditingController();
  final usernameController = TextEditingController();
  List<String> preExistingConditions = [];
  bool loading = false;
  String? selectedGender;

  // This function checks if the username is unique
  Future<bool> isUsernameUnique(String username) async {
    var userSnapshot = await FirebaseFirestore.instance
        .collection('users')
        .where('username', isEqualTo: username)
        .get();

    return userSnapshot.docs.isEmpty;
  }

  // This function saves the user's data to Firestore
  Future<void> saveUserData() async {
    try {
      // Check if gender is selected
      if (selectedGender == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select a gender')),
        );
        return;
      }

      String name = nameController.text;
      String age = ageController.text;
      String weight = weightController.text;
      String height = heightController.text;
      String username = usernameController.text;

      // Check if any field is empty
      if (name.isEmpty || age.isEmpty || weight.isEmpty || height.isEmpty || username.isEmpty || selectedGender == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please fill all fields')),
        );
        return; // Don't submit until all fields are filled
      }

      setState(() {
        loading = true;
      });

      if (await isUsernameUnique(username)) {
        // Get the current user
        User? user = FirebaseAuth.instance.currentUser;

        if (user != null) {
          // Add user data to Firestore
          await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
            'name': name,
            'age': age,
            'weight': weight,
            'height': height,
            'username': username,
            'gender': selectedGender, // Save gender
            'pre_existing_conditions': preExistingConditions,
            'friends': [],
          });

          // Navigate to another page
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => HomePage()),
          );

        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Error: No user authenticated')),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Username is already taken')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    } finally {
      setState(() {
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Welcome')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
        padding: const EdgeInsets.all(16.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Enter your details'),
              const SizedBox(height: 20),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextField(
                controller: ageController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Age'),
              ),
              TextField(
                controller: weightController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Weight'),
              ),
              TextField(
                controller: heightController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Height'),
              ),
              TextField(
                controller: usernameController,
                decoration: const InputDecoration(labelText: 'Username'),
              ),
              const SizedBox(height: 20),
              const Text('Pre-existing conditions'),
              CheckboxListTile(
                title: const Text('Diabetes'),
                value: preExistingConditions.contains('Diabetes'),
                onChanged: (bool? value) {
                  setState(() {
                    if (value == true) {
                      preExistingConditions.add('Diabetes');
                    } else {
                      preExistingConditions.remove('Diabetes');
                    }
                  });
                },
              ),
              CheckboxListTile(
                title: const Text('Hypertension'),
                value: preExistingConditions.contains('Hypertension'),
                onChanged: (bool? value) {
                  setState(() {
                    if (value == true) {
                      preExistingConditions.add('Hypertension');
                    } else {
                      preExistingConditions.remove('Hypertension');
                    }
                  });
                },
              ),
              // Gender selection
              const SizedBox(height: 20),
              const Text('Select Gender'),
              Row(
                children: [
                  Radio<String>(
                    value: 'male',
                    groupValue: selectedGender,
                    onChanged: (String? value) {
                      setState(() {
                        selectedGender = value;
                      });
                    },
                  ),
                  const Text('Male'),
                  Radio<String>(
                    value: 'female',
                    groupValue: selectedGender,
                    onChanged: (String? value) {
                      setState(() {
                        selectedGender = value;
                      });
                    },
                  ),
                  const Text('Female'),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: saveUserData,
                child: const Text('Submit'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
