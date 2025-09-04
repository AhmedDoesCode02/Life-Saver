import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';

part 'sensor_event.dart';
part 'sensor_state.dart';

class SensorBloc extends Bloc<SensorEvent, SensorState> {
  StreamSubscription? _sensorSubscription;

  SensorBloc() : super(SensorInitial()) {
    on<SensorDataRequested>(_onSensorDataRequested);
    on<SensorDataUpdated>(_onSensorDataUpdated);
    on<SensorDataStopped>(_onSensorDataStopped);
  }

  void _onSensorDataRequested(
    SensorDataRequested event,
    Emitter<SensorState> emit,
  ) {
    _sensorSubscription?.cancel();
    
    // Subscribe to the sensor data stream
    _sensorSubscription = SensorDataStream().sensorDataStream.listen(
      (data) => add(SensorDataUpdated(data: data)),
    );
    
    emit(SensorLoading());
  }

  void _onSensorDataUpdated(
    SensorDataUpdated event,
    Emitter<SensorState> emit,
  ) {
    emit(SensorDataLoaded(
      heartRate: event.data['heartRate'] ?? 0,
      spo2: event.data['spo2'] ?? 0,
      temperature: event.data['temperature'] ?? 0,
      accelX: event.data['accel_x'] ?? 0,
      accelY: event.data['accel_y'] ?? 0,
      accelZ: event.data['accel_z'] ?? 0,
      gyroX: event.data['gyro_x'] ?? 0,
      gyroY: event.data['gyro_y'] ?? 0,
      gyroZ: event.data['gyro_z'] ?? 0,
    ));
  }

  void _onSensorDataStopped(
    SensorDataStopped event,
    Emitter<SensorState> emit,
  ) {
    _sensorSubscription?.cancel();
    emit(SensorInitial());
  }

  @override
  Future<void> close() {
    _sensorSubscription?.cancel();
    return super.close();
  }
}

// This class should be moved to a separate file in a real implementation
class SensorDataStream {
  static final SensorDataStream _instance = SensorDataStream._internal();
  factory SensorDataStream() => _instance;
  SensorDataStream._internal();

  final _sensorDataController = StreamController<Map<String, double>>.broadcast();
  Stream<Map<String, double>> get sensorDataStream => _sensorDataController.stream;

  void updateSensorData(Map<String, double> data) {
    _sensorDataController.add(data);
  }

  void dispose() {
    _sensorDataController.close();
  }
}