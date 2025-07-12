#include <Wire.h>
#include "MAX30105.h"
#include "heartRate.h"
#include <BluetoothSerial.h>
#include <ArduinoJson.h>

MAX30105 particleSensor;
BluetoothSerial SerialBT;

float beatsPerMinute = 0;
int beatAvg = 0;
long lastBeat = 0;
byte rates[4];  // Store last 4 BPM readings
byte rateSpot = 0;

// Custom service and characteristic UUIDs
#define SERVICE_UUID        "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define CHARACTERISTIC_UUID "beb5483e-36e1-4688-b7f5-ea07361b26a8"

void setup() {
  Serial.begin(115200);
  SerialBT.begin("ESP32_Health_Monitor");  // Changed to match Flutter app's target device name
  Serial.println("Bluetooth started. Initializing MAX30102...");

  Wire.begin(21, 22);  // SDA, SCL

  if (!particleSensor.begin(Wire, I2C_SPEED_STANDARD)) {
    Serial.println("MAX30102 not found!");
    while (1);
  }

  particleSensor.setup(); // Default settings
  particleSensor.setPulseAmplitudeRed(0x3F);   // Turn Red LED to medium
  particleSensor.setPulseAmplitudeGreen(0);    // Turn off Green LED
}

void loop() {
  long irValue = particleSensor.getIR();

  if (checkForBeat(irValue)) {
    long delta = millis() - lastBeat;
    lastBeat = millis();

    beatsPerMinute = 60 / (delta / 1000.0);

    if (beatsPerMinute < 255 && beatsPerMinute > 30) {
      rates[rateSpot++] = (byte)beatsPerMinute;
      rateSpot %= 4;

      beatAvg = 0;
      for (byte i = 0; i < 4; i++) beatAvg += rates[i];
      beatAvg /= 4;
    }
  }

  // Send every second
  static unsigned long lastSend = 0;
  if (millis() - lastSend > 1000) {
    lastSend = millis();

    // Create JSON document with fixed size
    StaticJsonDocument<200> doc;
    
    // Add status byte (1 for valid data)
    doc["status"] = 1;
    
    // Add sensor data
    doc["ir"] = irValue;
    doc["bpm"] = (int)beatsPerMinute;  // Convert to integer
    doc["avgBpm"] = beatAvg;
    
    // Add timestamp
    doc["timestamp"] = millis();

    // Serialize to Serial for debugging
    serializeJson(doc, Serial);
    Serial.println();

    // Serialize to Bluetooth
    serializeJson(doc, SerialBT);
    SerialBT.println();
  }
} 