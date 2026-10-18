
#include <WiFi.h>
#include <HTTPClient.h>
#include <WiFiClient.h>
#include "secrets.h"

// Local Firebase emulator endpoint
const char *serverUrl =
    "http://192.168.1.25:5001/smart-tuba/us-central1/receiveSensorReading";

const char *deviceToken = "smarttuba-local-test-token";
const char *deviceId = "smarttuba-esp32-01";
const char *batchId = "test-batch-001";

unsigned long lastSendTime = 0;
const unsigned long sendInterval = 10000;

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

void sendTestReading()
{
  if (WiFi.status() != WL_CONNECTED)
  {
    Serial.println("Wi-Fi disconnected; skipping send.");
    return;
  }

  WiFiClient client;
  HTTPClient http;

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

  // MOCK VALUES ONLY — not physical sensor readings
  String body =
      "{\"batchId\":\"" + String(batchId) +
      "\",\"deviceId\":\"" + String(deviceId) +
      "\",\"pH\":4.2,\"temperature\":24.0}";

  Serial.println("Sending MOCK test reading...");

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

  Serial.println();
  Serial.println("SmartTuba local backend test");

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
    sendTestReading();
  }

  delay(100);
}
