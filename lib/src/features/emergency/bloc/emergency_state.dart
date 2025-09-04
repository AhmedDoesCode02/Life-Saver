part of 'emergency_bloc.dart';

abstract class EmergencyState extends Equatable {
  const EmergencyState();

  @override
  List<Object?> get props => [];
}

class EmergencyInitial extends EmergencyState {}

class EmergencyInactive extends EmergencyState {}

class EmergencyActive extends EmergencyState {
  final String senderUsername;
  final String senderName;
  final String? reason;
  final double? latitude;
  final double? longitude;

  const EmergencyActive({
    required this.senderUsername,
    required this.senderName,
    this.reason,
    this.latitude,
    this.longitude,
  });

  @override
  List<Object?> get props => [senderUsername, senderName, reason, latitude, longitude];
}

class EmergencyError extends EmergencyState {
  final String message;

  const EmergencyError({required this.message});

  @override
  List<Object> get props => [message];
}