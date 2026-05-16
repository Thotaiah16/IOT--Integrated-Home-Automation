#include <WiFi.h>
#include <WebServer.h>

const char* ssid = "HomeAutomation";
const char* password = "12345678";

WebServer server(80);

// Sensor data from FPGA
String temperature = "--";
String gas = "NO";
String flame = "NO";
String lampStatus = "OFF";
String autoMode = "AUTO";

// UART2 for FPGA communication (GPIO16=RX, GPIO17=TX)
#define RX_PIN 16
#define TX_PIN 17
#define BAUD_RATE 115200

// Message buffer for FPGA data
char fpgaBuffer[100];
int bufferIdx = 0;
unsigned long lastFPGAUpdate = 0;

void setup() {
  Serial.begin(115200);
  delay(2000);
  
  Serial.println("\n\nESP32 FPGA Gateway v2");
  Serial.println("Initializing UART2 for FPGA communication...");
  
  // Initialize UART2 for FPGA (GPIO16=RX, GPIO17=TX)
  Serial2.begin(BAUD_RATE, SERIAL_8N1, RX_PIN, TX_PIN);
  Serial.println("UART2 initialized (GPIO16 RX, GPIO17 TX @ 115200)");
  
  // WiFi AP
  WiFi.mode(WIFI_AP);
  WiFi.softAP(ssid, password);
  
  Serial.print("WiFi IP: ");
  Serial.println(WiFi.softAPIP());
  Serial.print("SSID: ");
  Serial.println(ssid);
  Serial.print("Password: ");
  Serial.println(password);
  
  // Web routes
  server.on("/", handleRoot);
  server.on("/api/data", handleData);
  server.on("/api/command", HTTP_GET, handleCommand);
  server.on("/api/command", HTTP_POST, handleCommand);
  server.begin();
  
  Serial.println("Web server on port 80");
  Serial.println("Open: http://192.168.4.1");
}

void loop() {
  server.handleClient();
  
  // Read data from FPGA UART2
  readFPGAData();
  
  delay(10);
}

// Parse FPGA data format: "STATE: MODE:AUTO LAMP:OFF LDR:0 IR:1 FLAME:1 TEMP:00"
void parseFPGAMessage(char* msg) {
  Serial.print("FPGA Data: ");
  Serial.println(msg);
  lastFPGAUpdate = millis();
  
  // Parse MODE: AUTO or MANUAL
  char* modePtr = strstr(msg, "MODE:");
  if (modePtr != NULL) {
    if (strstr(modePtr, "AUTO") != NULL) {
      autoMode = "AUTO";
    } else if (strstr(modePtr, "MANUAL") != NULL) {
      autoMode = "MANUAL";
    }
  }
  
  // Parse LAMP: ON or OFF
  char* lampPtr = strstr(msg, "LAMP:");
  if (lampPtr != NULL) {
    if (strstr(lampPtr, "ON") != NULL) {
      lampStatus = "ON";
    } else if (strstr(lampPtr, "OFF") != NULL) {
      lampStatus = "OFF";
    }
  }
  
  // Parse FLAME: 1 or 0
  char* flamePtr = strstr(msg, "FLAME:");
  if (flamePtr != NULL) {
    flame = (flamePtr[6] == '1') ? "YES" : "NO";
  }
  
  // Parse GAS: 1 or 0
  char* gasPtr = strstr(msg, "GAS:");
  if (gasPtr != NULL) {
    gas = (gasPtr[4] == '1') ? "YES" : "NO";
  }
  
  // Parse TEMP: 2 digit value
  char* tempPtr = strstr(msg, "TEMP:");
  if (tempPtr != NULL) {
    char tempStr[5];
    strncpy(tempStr, tempPtr + 5, 2);
    tempStr[2] = '\0';
    int tempVal = atoi(tempStr);
    temperature = String(tempVal) + " C";
  }

  // Optional: if an alert message contains "SMOKE" force gas YES.
  // Do NOT key off "GAS" because normal messages always contain the "GAS:" field.
  if (strstr(msg, "SMOKE") != NULL) {
    gas = "YES";
  }
}

// Read and parse FPGA UART messages (ending with \r\n)
void readFPGAData() {
  while (Serial2.available()) {
    char c = Serial2.read();
    
    if (c == '\r' || c == '\n') {
      if (bufferIdx > 0) {
        fpgaBuffer[bufferIdx] = '\0';
        if (strlen(fpgaBuffer) > 0) {
          parseFPGAMessage(fpgaBuffer);
        }
        bufferIdx = 0;
      }
    } else {
      if (bufferIdx < 99) {
        fpgaBuffer[bufferIdx++] = c;
      }
    }
  }
}

// Send command to FPGA via UART2
void sendCommandToFPGA(const char* cmd) {
  Serial.print(">>> Sending to FPGA: ");
  Serial.println(cmd);
  Serial2.print(cmd);
  Serial2.print("\r\n");
  Serial2.flush();
}

// Handle incoming HTTP POST commands
void handleCommand() {
  String command = "";
  if (server.hasArg("cmd")) {
    command = server.arg("cmd");
  }

  if (command.length() > 0) {
    
    // Validate command format
    if (command.length() > 0 && command.length() < 50) {
      // Send to FPGA
      sendCommandToFPGA(command.c_str());
      
      // Echo back with success
      server.send(200, "application/json", "{\"status\":\"OK\",\"cmd\":\"" + command + "\"}");
    } else {
      server.send(400, "application/json", "{\"status\":\"ERROR\",\"msg\":\"Invalid command\"}");
    }
  } else {
    Serial.println("✗ No command arg");
    server.send(400, "application/json", "{\"status\":\"ERROR\",\"msg\":\"No command\"}");
  }
}

void handleRoot() {
  String html = "";
  html += "<!DOCTYPE html><html><head>";
  html += "<meta charset='UTF-8'>";
  html += "<meta name='viewport' content='width=device-width,initial-scale=1'>";
  html += "<title>Smart Home</title>";
  html += "<style>";
  html += "* { margin:0; padding:0; box-sizing:border-box; }";
  html += "body { font-family:Arial,sans-serif; background:#1a1a1a; color:#ffffff; padding:20px; }";
  html += ".container { max-width:800px; margin:0 auto; }";
  html += "h1 { text-align:center; margin-bottom:30px; color:#ffffff; }";
  html += ".section { background:#2a2a2a; padding:20px; margin-bottom:20px; border-radius:8px; border:1px solid #444; }";
  html += ".section-title { font-size:16px; font-weight:bold; margin-bottom:15px; color:#ffffff; border-bottom:2px solid #444; padding-bottom:10px; }";
  html += ".button-group { display:flex; gap:10px; margin-bottom:15px; flex-wrap:wrap; }";
  html += ".btn { flex:1; min-width:140px; padding:12px; border:none; border-radius:6px; font-size:14px; font-weight:bold; cursor:pointer; transition:0.2s; }";
  html += ".btn:hover { opacity:0.8; }";
  html += ".btn-mode { background:#444; color:#fff; }";
  html += ".btn-on { background:#2d5f2d; color:#fff; }";
  html += ".btn-off { background:#5f2d2d; color:#fff; }";
  html += ".btn-active { background:#2d5f2d; color:#fff; }";
  html += ".btn-inactive { background:#5f2d2d; color:#fff; }";
  html += ".status-grid { display:grid; grid-template-columns:1fr 1fr; gap:15px; }";
  html += ".status-box { background:#333; padding:15px; border-radius:6px; border:1px solid #444; }";
  html += ".status-label { font-size:12px; color:#aaa; margin-bottom:8px; text-transform:uppercase; }";
  html += ".status-value { font-size:24px; font-weight:bold; color:#fff; }";
  html += ".indicator { display:inline-block; width:10px; height:10px; border-radius:50%; margin-right:8px; }";
  html += ".indicator.yes { background:#2d5f2d; }";
  html += ".indicator.no { background:#5f2d2d; }";
  html += ".temp-box { background:#333; padding:20px; border-radius:6px; border:1px solid #444; text-align:center; }";
  html += ".temp-label { font-size:12px; color:#aaa; margin-bottom:8px; }";
  html += ".temp-value { font-size:36px; font-weight:bold; color:#fff; }";
  html += "</style></head>";
  html += "<body>";
  html += "<div class='container'>";
  html += "<h1>Smart Home Control</h1>";
  
  html += "<div class='section'>";
  html += "<div class='section-title'>Controls</div>";
  html += "<div class='button-group'>";
  html += "<button class='btn btn-mode' id='modeBtn' onclick=\"toggleMode()\">Mode: --</button>";
  html += "<button class='btn btn-mode' id='lampBtn' onclick=\"toggleLamp()\">Lamp: --</button>";
  html += "</div>";
  html += "</div>";
  
  html += "<div class='section'>";
  html += "<div class='section-title'>System Status</div>";
  html += "<div class='status-grid'>";
  html += "<div class='status-box'><div class='status-label'>Mode</div><div class='status-value' id='mode'>--</div></div>";
  html += "<div class='status-box'><div class='status-label'>Lamp</div><div class='status-value' id='lamp'>--</div></div>";
  html += "<div class='status-box'><div class='status-label'>Flame</div><div><span class='indicator' id='flameInd'></span><span id='flame'>--</span></div></div>";
  html += "<div class='status-box'><div class='status-label'>Gas</div><div><span class='indicator' id='gasInd'></span><span id='gas'>--</span></div></div>";
  html += "</div>";
  html += "</div>";
  
  html += "<div class='section'>";
  html += "<div class='temp-box'>";
  html += "<div class='temp-label'>Temperature</div>";
  html += "<div class='temp-value' id='temp'>--</div>";
  html += "</div>";
  html += "</div>";
  
  html += "</div>";
  html += "<script>";
  html += "var currentMode='AUTO';";
  html += "var currentLamp='OFF';";
  html += "function refreshButtons(){";
  html += "var modeBtn=document.getElementById('modeBtn');";
  html += "var lampBtn=document.getElementById('lampBtn');";
  html += "modeBtn.textContent='Mode: '+currentMode;";
  html += "lampBtn.textContent='Lamp: '+currentLamp;";
  html += "modeBtn.className='btn '+(currentMode==='AUTO'?'btn-active':'btn-inactive');";
  html += "lampBtn.className='btn '+(currentLamp==='ON'?'btn-active':'btn-inactive');";
  html += "}";
  html += "function update() {";
  html += "fetch('/api/data').then(r=>r.json()).then(d=>{";
  html += "document.getElementById('temp').textContent=d.temp;";
  html += "document.getElementById('gas').textContent=d.gas;";
  html += "document.getElementById('flame').textContent=d.flame;";
  html += "document.getElementById('lamp').textContent=d.lamp;";
  html += "document.getElementById('mode').textContent=d.mode;";
  html += "currentMode=d.mode;";
  html += "currentLamp=d.lamp;";
  html += "refreshButtons();";
  html += "var flameEl=document.getElementById('flameInd');";
  html += "flameEl.className='indicator '+(d.flame==='YES'?'yes':'no');";
  html += "var gasEl=document.getElementById('gasInd');";
  html += "gasEl.className='indicator '+(d.gas==='YES'?'yes':'no');";
  html += "});";
  html += "}";
  html += "function sendCommand(cmd) {";
  html += "fetch('/api/command?cmd='+encodeURIComponent(cmd),{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'cmd='+encodeURIComponent(cmd)})";
  html += ".then(r=>r.json()).then(d=>{";
  html += "if(d.status==='OK'){setTimeout(update,120);setTimeout(update,450);}";
  html += "});";
  html += "}";
  html += "function toggleMode(){";
  html += "var next=(currentMode==='AUTO')?'MODE:MANUAL':'MODE:AUTO';";
  html += "currentMode=(currentMode==='AUTO')?'MANUAL':'AUTO';";
  html += "refreshButtons();";
  html += "sendCommand(next);";
  html += "}";
  html += "function toggleLamp(){";
  html += "var next=(currentLamp==='ON')?'LAMP:OFF':'LAMP:ON';";
  html += "currentLamp=(currentLamp==='ON')?'OFF':'ON';";
  html += "currentMode='MANUAL';";
  html += "refreshButtons();";
  html += "sendCommand(next);";
  html += "}";
  html += "update();";
  html += "setInterval(update,1000);";
  html += "</script>";
  html += "</body></html>";

  server.send(200, "text/html", html);
}

void handleData() {
  String json = "{";
  json += "\"temp\":\"" + temperature + "\",";
  json += "\"gas\":\"" + gas + "\",";
  json += "\"flame\":\"" + flame + "\",";
  json += "\"lamp\":\"" + lampStatus + "\",";
  json += "\"mode\":\"" + autoMode + "\"";
  json += "}";
  server.send(200, "application/json", json);
}
