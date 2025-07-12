import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key});

  @override
  _FriendsPageState createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  final _searchController = TextEditingController();
  List<String> friendRequests = [];
  List<String> friends = [];
  String searchResult = '';

  @override
  void initState() {
    super.initState();
    _loadFriendRequests();
    _loadFriends();
  }

  Future<void> _loadFriendRequests() async {
    var user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      var requests = await FirebaseFirestore.instance
          .collection('friendRequests')
          .doc(user.uid)
          .get();
      setState(() {
        friendRequests = List<String>.from(requests.data()?['received'] ?? []);
      });
    }
  }

  Future<void> _loadFriends() async {
    var user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      var friendsList = await FirebaseFirestore.instance
          .collection('friends')
          .doc(user.uid)
          .get();
      setState(() {
        friends = List<String>.from(friendsList.data()?['friends'] ?? []);
      });
    }
  }

  Future<void> _sendFriendRequest() async {
    if (searchResult.isNotEmpty) {
      var user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance.collection('friendRequests').doc(searchResult).update({
          'received': FieldValue.arrayUnion([user.uid]),
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Friend request sent to $searchResult!')));
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please enter a valid username to search for.')));
    }
  }

  Future<void> _acceptFriendRequest(String userId) async {
    var user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      // Add user to the friend list
      await FirebaseFirestore.instance.collection('friends').doc(user.uid).update({
        'friends': FieldValue.arrayUnion([userId]),
      });
      // Remove from friend requests
      await FirebaseFirestore.instance.collection('friendRequests').doc(user.uid).update({
        'received': FieldValue.arrayRemove([userId]),
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Friend request accepted!')));
      _loadFriendRequests(); // Refresh the friend requests
      _loadFriends(); // Refresh the friend list
    }
  }

  Future<void> _deleteFriendRequest(String userId) async {
    var user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance.collection('friendRequests').doc(user.uid).update({
        'received': FieldValue.arrayRemove([userId]),
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Friend request deleted!')));
      _loadFriendRequests(); // Refresh the friend requests
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Friend Search TextField
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Search for friends...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) {
                setState(() {
                  searchResult = value; // Update the search result as the user types
                });
              },
            ),
            SizedBox(height: 16),

            // Submit button to send friend request, placed right below the TextField
            ElevatedButton(
              onPressed: _sendFriendRequest,
              child: Text('Send Friend Request'),
            ),
            SizedBox(height: 16),

            // Pending Friend Requests Section
            Text('Pending Friend Requests'),
            ListView.builder(
              shrinkWrap: true,
              itemCount: friendRequests.length,
              itemBuilder: (context, index) {
                return ListTile(
                  title: Text(friendRequests[index]),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(Icons.check),
                        onPressed: () => _acceptFriendRequest(friendRequests[index]),
                      ),
                      IconButton(
                        icon: Icon(Icons.delete),
                        onPressed: () => _deleteFriendRequest(friendRequests[index]),
                      ),
                    ],
                  ),
                );
              },
            ),
            SizedBox(height: 16),

            // Friends List Section
            Text('Your Friends'),
            ListView.builder(
              shrinkWrap: true,
              itemCount: friends.length,
              itemBuilder: (context, index) {
                return ListTile(
                  title: Text(friends[index]),
                  trailing: IconButton(
                    icon: Icon(Icons.star),
                    onPressed: () {
                      // Handle setting friend as emergency contact (you can add logic here)
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
