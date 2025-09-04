part of 'sensor_bloc.dart';

abstract class SensorState extends Equatable {
  const SensorState();

  @override
  List<Object?> get props => [];
}

class SensorInitial extends SensorState {}

class SensorLoading extends SensorState {}

class SensorDataLoaded extends SensorState {
  final double heartRate;
  final double spo2;
  final double temperature;
  final double accelX;
  final double accelY;
  final double accelZ;
  final double gyroX;
  final double gyroY;
  final double gyroZ;

  const SensorDataLoaded({
    required this.heartRate,
    required this.spo2,
    required this.temperature,
    required this.accelX,
    required this.accelY,
    required this.accelZ,
    required this.gyroX,
    required this.gyroY,
    required this.gyroZ,
  });

  @override
  List<Object> get props => [
    heartRate,
    spo2,
    temperature,
    accelX,
    accelY,
    accelZ,
    gyroX,
    gyroY,
    gyroZ,
  ];
}