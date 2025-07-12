const functions = require('firebase-functions');
const admin = require('firebase-admin');
admin.initializeApp();

exports.sendEmergencyNotification = functions.firestore
  .document('users/{userId}')
  .onUpdate(async (change, context) => {
    const before = change.before.data();
    const after = change.after.data();

    // Only trigger if emergency changed from false to true
    if (!before.emergency && after.emergency) {
      const fcmToken = after.fcmToken;
      if (!fcmToken) {
        console.log('No FCM token for user:', context.params.userId);
        return null;
      }

      const payload = {
        notification: {
          title: 'Emergency Alert',
          body: `Emergency triggered by ${after.emergencySenderName || 'a contact'}`,
        },
        data: {
          emergency: 'true',
          sender: after.emergencySender || '',
          senderName: after.emergencySenderName || '',
          latitude: after.emergencyLatitude ? after.emergencyLatitude.toString() : '',
          longitude: after.emergencyLongitude ? after.emergencyLongitude.toString() : '',
          reason: after.emergencyReason || '',
        },
      };

      try {
        await admin.messaging().sendToDevice(fcmToken, payload);
        console.log('Notification sent to', fcmToken);
      } catch (error) {
        console.error('Error sending notification:', error);
      }
    }
    return null;
  });