import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

part 'emergency_event.dart';
part 'emergency_state.dart';

class EmergencyBloc extends Bloc<EmergencyEvent, EmergencyState> {
  final FirebaseAuth _firebaseAuth;
  final FirebaseFirestore _firestore;

  EmergencyBloc({
    FirebaseAuth? firebaseAuth,
    FirebaseFirestore? firestore,
  })  : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        super(EmergencyInitial()) {
    on<EmergencyStatusRequested>(_onEmergencyStatusRequested);
    on<EmergencyAcknowledged>(_onEmergencyAcknowledged);
    on<EmergencyTriggered>(_onEmergencyTriggered);
  }

  void _onEmergencyStatusRequested(
    EmergencyStatusRequested event,
    Emitter<EmergencyState> emit,
  ) async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return;

    await emit.forEach(
      _firestore.collection('users').doc(user.uid).snapshots(),
      onData: (DocumentSnapshot snapshot) {
        if (snapshot.exists) {
          final data = snapshot.data() as Map<String, dynamic>?;
          if (data != null && data['emergency'] == true) {
            return EmergencyActive(
              senderUsername: data['emergencySender'] ?? 'Unknown',
              senderName: data['emergencySenderName'] ?? 'Unknown User',
              reason: data['emergencyReason'] as String?,
              latitude: (data['emergencyLatitude'] is num) 
                  ? (data['emergencyLatitude'] as num).toDouble() 
                  : null,
              longitude: (data['emergencyLongitude'] is num) 
                  ? (data['emergencyLongitude'] as num).toDouble() 
                  : null,
            );
          }
        }
        return EmergencyInactive();
      },
      onError: (error, stackTrace) => EmergencyError(message: error.toString()),
    );
  }

  void _onEmergencyAcknowledged(
    EmergencyAcknowledged event,
    Emitter<EmergencyState> emit,
  ) async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return;

    try {
      await _firestore.collection('users').doc(user.uid).update({
        'emergency': false,
      });
      emit(EmergencyInactive());
    } catch (e) {
      emit(EmergencyError(message: e.toString()));
    }
  }

  void _onEmergencyTriggered(
    EmergencyTriggered event,
    Emitter<EmergencyState> emit,
  ) async {
    // This would be called by the emergency detection service
    // Implementation would depend on your specific requirements
    emit(EmergencyActive(
      senderUsername: event.senderUsername,
      senderName: event.senderName,
      reason: event.reason,
      latitude: event.latitude,
      longitude: event.longitude,
    ));
  }
}