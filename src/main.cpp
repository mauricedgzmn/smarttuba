
#include <WiFi.h>
#include <HTTPClient.h>
#include <WiFiClient.h>
#include <OneWire.h>
#include <DallasTemperature.h>
#include "secrets.h"

// Local Firebase emulator endpoint
// NOTE: this is your PC's Wi-Fi IPv4 address (check with ipconfig).
const char *serverUrl =
"http://192.168.1.28:5001/smart-tuba/us-central1/receiveSensorReading";

const char *deviceToken = "smarttuba-local-test-token";
const char *deviceId = "smarttuba-esp32-01";
const char *batchId = "test-batch-001";

#define PH_PIN 34
#define ONE_WIRE_BUS 4

OneWire oneWire(ONE_WIRE_BUS);
DallasTemperature sensors(&oneWire);

unsigned long lastSendTime = 0;
const unsigned long sendInterval = 10000;

// pH calibration (two-point: pH 4.01 and pH 6.86 buffers)
// pH = PH_SLOPE * millivolts + PH_INTERCEPT
// Values come from the calibration sketch result.
// Recalibrate if you change the electrode, the module, the resistors or the offset trimmer.
const double PH_SLOPE = -0.015085;
const double PH_INTERCEPT = 32.0654;

void connectWiFi()
{
  Serial.print("Connecting to Wi-Fi");

  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);

  unsigned long startTime = millis();

  while (WiFi.status() != WL_CONNECTED &&
         millis() - startTime < 20000)
  {
    delay(500);
    Serial.print(".");
  }

  Serial.println();

  if (WiFi.status() == WL_CONNECTED)
  {
    Serial.println("Wi-Fi connected!");
    Serial.print("ESP32 IP: ");
    Serial.println(WiFi.localIP());
  }
  else
  {
    Serial.println("Wi-Fi connection failed.");
  }
}

// Read pH using the saved two-point buffer calibration
float readPH()
{
  const int SAMPLES = 300;
  double sum = 0;

  for (int i = 0; i < SAMPLES; i++)
  {
    sum += analogReadMilliVolts(PH_PIN);
    delay(2);
  }

  double mv = sum / SAMPLES;

  Serial.print("pH pin voltage: ");
  Serial.print(mv, 1);
  Serial.println(" mV");

  double ph = PH_SLOPE * mv + PH_INTERCEPT;

  Serial.println("Calibration: pH 4.01 and pH 6.86 buffers");

  Serial.print("Calculated pH: ");
  Serial.println(ph, 2);

  return (float)ph;
}

void sendReading()
{
  if (WiFi.status() != WL_CONNECTED)
  {
    Serial.println("Wi-Fi disconnected; skipping send.");
    return;
  }

  // Read temperature from the DS18B20 on GPIO4
  sensors.requestTemperatures();
  float temperatureC = sensors.getTempCByIndex(0);

  if (temperatureC == DEVICE_DISCONNECTED_C)
  {
    Serial.println("DS18B20 not detected. Check wiring; skipping send.");
    return;
  }

  // Read pH and print diagnostic values
  float ph = readPH();

  Serial.print("Temperature: ");
  Serial.print(temperatureC, 2);
  Serial.println(" C");

  Serial.print("Final pH sent to backend: ");
  Serial.println(ph, 2);

  WiFiClient client;
  HTTPClient http;

  Serial.println("Connecting to: " + String(serverUrl));

  if (!http.begin(client, serverUrl))
  {
    Serial.println("Could not start HTTP connection.");
    return;
  }

  http.setTimeout(5000);
  http.addHeader("Content-Type", "application/json");
  http.addHeader(
      "Authorization",
      String("Bearer ") + deviceToken);

  String body =
      "{\"batchId\":\"" + String(batchId) +
      "\",\"deviceId\":\"" + String(deviceId) +
      "\",\"pH\":" + String(ph, 2) +
      ",\"temperature\":" + String(temperatureC, 2) + "}";

  Serial.println("Sending reading...");

  int statusCode = http.POST(body);

  Serial.print("HTTP status: ");
  Serial.println(statusCode);

  if (statusCode > 0)
  {
    Serial.println(http.getString());
  }
  else
  {
    Serial.println(http.errorToString(statusCode));
  }

  http.end();
}

void setup()
{
  Serial.begin(115200);
  delay(1000);

  analogReadResolution(12);
  analogSetAttenuation(ADC_11db);

  sensors.begin();

  Serial.println();
  Serial.println("SmartTuba pH monitor");
  Serial.println("Using two-point calibration (pH 4.01 and pH 6.86).");
  Serial.println("pH sensor pin: GPIO34");

  connectWiFi();
}

void loop()
{
  if (WiFi.status() != WL_CONNECTED)
  {
    connectWiFi();
  }

  if (millis() - lastSendTime >= sendInterval)
  {
    lastSendTime = millis();
    sendReading();
  }

  delay(100);
}