part of 'emergency_bloc.dart';

abstract class EmergencyEvent extends Equatable {
  const EmergencyEvent();

  @override
  List<Object?> get props => [];
}

class EmergencyStatusRequested extends EmergencyEvent {}

class EmergencyAcknowledged extends EmergencyEvent {}

class EmergencyTriggered extends EmergencyEvent {
  final String senderUsername;
  final String senderName;
  final String? reason;
  final double? latitude;
  final double? longitude;

  const EmergencyTriggered({
    required this.senderUsername,
    required this.senderName,
    this.reason,
    this.latitude,
    this.longitude,
  });

  @override
  List<Object?> get props => [senderUsername, senderName, reason, latitude, longitude];
}