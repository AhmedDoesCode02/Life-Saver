part of 'sensor_bloc.dart';

abstract class SensorEvent extends Equatable {
  const SensorEvent();

  @override
  List<Object?> get props => [];
}

class SensorDataRequested extends SensorEvent {}

class SensorDataUpdated extends SensorEvent {
  final Map<String, double> data;

  const SensorDataUpdated({required this.data});

  @override
  List<Object> get props => [data];
}

class SensorDataStopped extends SensorEvent {}