import processing.serial.*;
import processing.data.JSONObject;
import processing.serial.*;
import processing.data.JSONObject;
import websockets.*;
import gifAnimation.*;  // Used only for loading GIF frames once

// ----------------------------------------------------------------------
// Game State Constants
// These constants represent the different screens or modes of the game.
// ----------------------------------------------------------------------
final int MAIN_MENU      = 0;
final int SINGLE_PLAYER  = 1;
final int MULTIPLAYER    = 2;
final int GAME_OVER      = 3;
final int FILM_FORWARD   = 4;  // Play GIF animation forward manually
final int FILM_REVERSE   = 5;  // Play GIF animation in reverse manually

int gameState     = MAIN_MENU;
String gameMessage = "";
float gameOverTime = 0;

String myIdentity = "me"; // Identifies the current player

// ----------------------------------------------------------------------
// Hardware & Data Communication
// ----------------------------------------------------------------------
Serial myPort;  // Serial port for connecting to the Arduino

// JSON objects to hold sensor data from local and remote sources
JSONObject localData  = new JSONObject();      
JSONObject remoteData = new JSONObject();

// WebSocket client for communication with a remote server or peer
WebsocketClient ws;
boolean remoteConnected = false;
float lastRemoteTime = 0;

// Next game state to switch to after the GIF animation finishes
int nextState = MAIN_MENU;

// ----------------------------------------------------------------------
// User Interface Elements
// ----------------------------------------------------------------------
int buttonW = 150;  // Button width
int buttonH = 50;   // Button height

// Position and size for the "Return" button (top-left corner)
int returnButtonX = 10, returnButtonY = 10;
int returnButtonW = 80, returnButtonH = 30;

// Images for the main menu and game background
PImage mainMenuImg;
PImage gameBgImg;

// Font for the menu text
PFont menuFont;

// ----------------------------------------------------------------------
// GIF Animation Variables
// Variables used to handle a GIF animation by loading all its frames.
// ----------------------------------------------------------------------
PImage[] gifFrames;  // All frames extracted from film.gif
int totalFrames = 0; // Total number of frames in the GIF
int currentFrame = 0;
float frameInterval; // Time (in milliseconds) between each frame
float lastFrameTime; // Timestamp when the last frame was shown

int filmDuration = 3000; // Duration (in ms) to display the GIF (3 seconds)
int filmStartTime = 0;   // Timestamp when the GIF animation started


// ----------------------------------------------------------------------
// Cube Rotation Variables
// Each cube indicator has its own smooth rotation, since the two players
// can be on different levels in multiplayer.
// ----------------------------------------------------------------------
CubeRotation localCube  = new CubeRotation();
CubeRotation remoteCube = new CubeRotation();

void setup() {
  // Set up the window size, 3D rendering mode, and default text settings.
  size(600, 600, P3D);
  textSize(18);
  fill(255);

  // ---------------------
  // Load Resources
  // ---------------------
  // Load the custom font for menu text.
  menuFont = createFont("PerfectMystery.ttf", 50); 

  // Load images for the main menu and the game background.
  mainMenuImg = loadImage("image1.png");
  gameBgImg   = loadImage("image3.png");

  // ---------------------
  // Load GIF Frames
  // ---------------------
  // Load the GIF, play it once (then pause) to extract all frames.
  Gif rawGif = new Gif(this, "film.gif");
  rawGif.play();
  rawGif.pause();
  gifFrames = rawGif.getPImages();
  totalFrames = gifFrames.length;
  println("[INFO] Loaded film.gif with", totalFrames, "frames.");

  // Set the interval between frames (approx. 11ms for 3× speed)
  frameInterval = 11;

  // ---------------------
  // Initialize Serial Connection
  // ---------------------
  // Try to open a serial connection to the Arduino on COM3 at 9600 baud.
  String portName = "COM3";
  try {
    myPort = new Serial(this, portName, 9600);
    println("[INFO] Serial connection established on " + portName);
  } catch (Exception e) {
    println("[ERROR] Failed to open serial port!");
  }

  // ---------------------
  // Connect to WebSocket Server
  // ---------------------
  // Initialize the WebSocket connection using the provided URL.
  ws = new WebsocketClient(this, "ws://localhost:8080");
  println("[INFO] Connecting to WebSocket server...");
}

void draw() {
  // Clear the background with a dark color.
  background(30);

  // ---------------------
  // Render the Current Game State
  // ---------------------
  // Depending on the game state, call the appropriate function to render the scene.
  if (gameState == MAIN_MENU) {
    drawMainMenu();
    // In the main menu, send a heartbeat message every 60 frames.
    if (frameCount % 60 == 0 && ws != null) {
      JSONObject heartbeat = new JSONObject();
      heartbeat.setString("type", "state");
      heartbeat.setString("state", "main_menu");
      heartbeat.setString("sender", myIdentity);
      ws.sendMessage(heartbeat.toString());
      println("[INFO] Sent heartbeat: " + heartbeat.toString());
    }
  } 
  else if (gameState == FILM_FORWARD) {
    drawFilmForward();
  }
  else if (gameState == FILM_REVERSE) {
    drawFilmReverse();
  }
  else if (gameState == SINGLE_PLAYER) {
    runSinglePlayer();
  } 
  else if (gameState == MULTIPLAYER) {
    runMultiplayer();
  } 
  else if (gameState == GAME_OVER) {
    drawGameOver();
  }

  // ---------------------
  // Draw the Return Button on Top
  // ---------------------
  // The return button is drawn last so it appears above other elements.
  if (gameState != MAIN_MENU && gameState != FILM_FORWARD && gameState != FILM_REVERSE) {
    drawReturnButton();
  }
}

// ----------------------------------------------------------------------
// GIF Forward Animation (Used for transitions from the main menu)
// ----------------------------------------------------------------------
void startFilmForward(int next) {
  nextState = next;
  gameState = FILM_FORWARD;
  localData  = new JSONObject();
  remoteData = new JSONObject();

  // Reset the GIF animation to start at the first frame.
  currentFrame = 0;
  lastFrameTime = millis();
  filmStartTime = millis();

  println("[INFO] Starting GIF forward, nextState=" + nextState);
}

void drawFilmForward() {
  // Advance to the next frame if enough time has passed.
  if (millis() - lastFrameTime >= frameInterval) {
    lastFrameTime = millis();
    currentFrame++;
    if (currentFrame >= totalFrames) {
      currentFrame = totalFrames - 1;
    }
  }

  // Display the current frame.
  background(0);
  image(gifFrames[currentFrame], 0, 0, width, height);

  // After the set duration, stop the animation.
  if (millis() - filmStartTime >= filmDuration) {
    stopFilmForward();
  }
}

void stopFilmForward() {
  // End the forward animation and switch to the next game state.
  println("[INFO] GIF forward ended. Going to state " + nextState);
  gameState = nextState;
}

// ----------------------------------------------------------------------
// GIF Reverse Animation (Used for transitions back to the main menu)
// ----------------------------------------------------------------------
void startFilmReverse() {
  nextState = MAIN_MENU;
  gameState = FILM_REVERSE;

  // Start the reverse animation from the last frame.
  currentFrame = totalFrames - 1;
  lastFrameTime = millis();
  filmStartTime = millis();

  println("[INFO] Starting GIF in reverse, returning to main menu");
}

void drawFilmReverse() {
  // Move to the previous frame if enough time has passed.
  if (millis() - lastFrameTime >= frameInterval) {
    lastFrameTime = millis();
    currentFrame--;
    if (currentFrame < 0) {
      currentFrame = 0; 
    }
  }

  // Display the current frame.
  background(0);
  image(gifFrames[currentFrame], 0, 0, width, height);

  // After the set duration, stop the reverse animation.
  if (millis() - filmStartTime >= filmDuration) {
    stopFilmReverse();
  }
}

void stopFilmReverse() {
  // End the reverse animation and return to the main menu.
  println("[INFO] GIF reverse ended. Going to MAIN_MENU");
  gameState = MAIN_MENU;
}

// ----------------------------------------------------------------------
// Mouse Input Handling
// This function checks for mouse clicks to handle button presses.
// ----------------------------------------------------------------------
void mousePressed() {
  // If in game modes (single or multiplayer), check if the return button was clicked.
  if (gameState == SINGLE_PLAYER || gameState == MULTIPLAYER) {
    if (mouseOver(returnButtonX, returnButtonY, returnButtonW, returnButtonH)) {
      println("[INFO] Return to Main Menu (play reverse GIF)");
      startFilmReverse();
      return;
    }
  }
  // If in the main menu, check for clicks on the Single Player or Multiplayer buttons.
  if (gameState == MAIN_MENU) {
    float centerY = height / 2.0;
    float spX = width / 2.0 - buttonW - 10; 
    float spY = centerY;
    float mpX = width / 2.0 + 10;           
    float mpY = centerY;

    if (mouseOver((int)spX, (int)spY, buttonW, buttonH)) {
      println("[INFO] Single Player selected");
      startFilmForward(SINGLE_PLAYER);
    }
    else if (remoteConnected && mouseOver((int)mpX, (int)mpY, buttonW, buttonH)) {
      println("[INFO] Multiplayer selected");
      startFilmForward(MULTIPLAYER);
    }
  }
}

// ----------------------------------------------------------------------
// Draw the "Return" Button and Helper for Mouse Over Detection
// ----------------------------------------------------------------------
void drawReturnButton() {
  if (mouseOver(returnButtonX, returnButtonY, returnButtonW, returnButtonH)) {
    fill(200); // Highlight when hovered
  } else {
    fill(255);
  }
  rect(returnButtonX, returnButtonY, returnButtonW, returnButtonH);

  fill(0);
  textAlign(CENTER, CENTER);
  text("Return", returnButtonX + returnButtonW / 2, returnButtonY + returnButtonH / 2);
  textAlign(LEFT, BASELINE);
}

boolean mouseOver(int x, int y, int w, int h) {
  // Check if the mouse coordinates are within a rectangle defined by (x, y, w, h)
  return (mouseX >= x && mouseX <= x + w && mouseY >= y && mouseY <= y + h);
}

// ----------------------------------------------------------------------
// Main Menu Rendering
// Draws the main menu background, title, and buttons.
// ----------------------------------------------------------------------
void drawMainMenu() {
  image(mainMenuImg, 0, 0, width, height);

  // Draw the main menu title.
  fill(255, 220, 180);
  textFont(menuFont);
  textAlign(CENTER, CENTER);
  text("Main Menu", width / 2, 60);

  float centerY = height / 2.0 + 80; 
  float spX = width / 2.0 - buttonW - 10;
  float spY = centerY;
  float mpX = width / 2.0 + 10;         
  float mpY = centerY;

  textFont(menuFont);
  textSize(28);

  int mpBoxHeight = buttonH;
  if (!remoteConnected) {
    mpBoxHeight += 24;  // Increase height if waiting for a remote connection
  }

  // Single Player Button
  if (mouseOver((int)spX, (int)spY, buttonW, buttonH)) {
    fill(255, 220, 180);
  } else {
    fill(255);
  }
  text("Single Player", spX + buttonW / 2, spY + buttonH / 2 + 8);

  // Multiplayer Button (with waiting message if not connected)
  if (!remoteConnected) {
    if (mouseOver((int)mpX, (int)mpY, buttonW, mpBoxHeight)) {
      fill(180);
    } else {
      fill(150);
    }
    text("Multiplayer", mpX + buttonW / 2, mpY + buttonH / 2 + 8);
    textSize(22); 
    text("(Waiting...)", mpX + buttonW / 2, mpY + buttonH / 2 + 36);
  } else {
    if (mouseOver((int)mpX, (int)mpY, buttonW, buttonH)) {
      fill(255, 220, 180);
    } else {
      fill(255);
    }
    text("Multiplayer", mpX + buttonW / 2, mpY + buttonH / 2 + 8);
  }

  textAlign(LEFT, BASELINE);
}

// ----------------------------------------------------------------------
// Single Player Mode
// Reads sensor data, updates the cube indicator, and displays game info.
// ----------------------------------------------------------------------
void runSinglePlayer() {
  // Get the current level from sensor data.
  int level = localData.getInt("level", 0);

  // Turn the cube towards the face of the current level.
  localCube.turnTo(level);

  // Draw the cube indicator at a fixed position (e.g., 100,100).
  drawCubeIndicatorAt(100, 100, level, localCube);

  // Display the game background image.
  image(gameBgImg, 0, 0, width, height);

  // Read sensor data from the Arduino via the serial port.
  if (myPort != null && myPort.available() > 0) {
    String sensorData = myPort.readStringUntil('\n');
    if (sensorData != null) {
      println("[DEBUG] Received from serial: " + sensorData);
      updateLocalData(sensorData);
    }
  }

  // Draw the title for Single Player Mode.
  fill(255);
  textAlign(CENTER, TOP);
  text("Single Player Mode", width / 2, 20);
  textAlign(LEFT, BASELINE);

  // Display the sensor data in a horizontal layout.
  if (localData.size() > 0) {
    displaySensorsHorizontally(localData, width / 2, height / 2);
  }

  // Check if the win condition (level 6) is reached.
  if (level == 6) {
    gameMessage = "Congrats, you won!";
    gameState = GAME_OVER;
    gameOverTime = millis();
  }
}

// ----------------------------------------------------------------------
// Multiplayer Mode
// Handles local sensor updates, remote data via WebSocket, and game outcomes.
// ----------------------------------------------------------------------
void runMultiplayer() {
  image(gameBgImg, 0, 0, width, height);

  // Reset the remote connection if no heartbeat has been received in over 3 seconds.
  if (millis() - lastRemoteTime > 3000) {
    remoteConnected = false;
    remoteData = new JSONObject();
  }
  
  // Read sensor data from the serial port and update local data.
  if (myPort != null && myPort.available() > 0) {
    String sensorData = myPort.readStringUntil('\n');
    if (sensorData != null) {
      println("[DEBUG] Received from serial: " + sensorData);
      updateLocalData(sensorData);
      int level = localData.getInt("level", 0);
      // If the local level reaches 6, declare a win locally.
      if (level == 6 && gameState == MULTIPLAYER) {
        JSONObject gameOverMsg = new JSONObject();
        gameOverMsg.setString("type", "gameOver");
        gameOverMsg.setString("sender", myIdentity);
        gameOverMsg.setString("winner", myIdentity);
        ws.sendMessage(gameOverMsg.toString());
        println("[INFO] Sent gameOver message: " + gameOverMsg.toString());

        gameMessage = "You won!";
        gameState = GAME_OVER;
        gameOverTime = millis();
      }
    }
  }

  // Draw the title for Multiplayer Mode.
  fill(255);
  textAlign(CENTER, TOP);
  text("Multiplayer Mode", width / 2, 20);
  textAlign(LEFT, BASELINE);

  // Define positions for local (left) and opponent (right) displays.
  float localCubeX = 100, localCubeY = 150;
  float remoteCubeX = 400, remoteCubeY = 150;

  // ---------------------
  // Local Player Display (Left Column)
  // ---------------------
  pushMatrix();
  translate(localCubeX, localCubeY);
  scale(0.5);  // Draw at half size
  int localCubeLevel = localData.getInt("level", 0);
  localCube.turnTo(localCubeLevel);
  drawCubeIndicatorAt(0, 0, localCubeLevel, localCube);
  popMatrix();

  // Draw animated sensor gauges for the local player.
  pushMatrix();
  translate(localCubeX - 20, localCubeY + 100);
  scale(0.5);
  displaySensorsVerticallyAnimated(localData, 0, 0);
  popMatrix();

  // ---------------------
  // Opponent Display (Right Column)
  // ---------------------
  if (remoteConnected && remoteData.size() > 0) {
    int remoteLevel = remoteData.getInt("level", remoteData.getInt("Level", 0));
    pushMatrix();
    translate(remoteCubeX, remoteCubeY);
    scale(0.5);
    remoteCube.turnTo(remoteLevel);
    drawCubeIndicatorAt(0, 0, remoteLevel, remoteCube);
    popMatrix();
    
    pushMatrix();
    translate(remoteCubeX - 20, remoteCubeY + 100);
    scale(0.5);
    displaySensorsVerticallyAnimated(remoteData, 0, 0);
    popMatrix();
  } else {
    // If no opponent data is available, show a waiting message.
    fill(255);
    textAlign(CENTER, CENTER);
    text("Waiting for opponent...", remoteCubeX + 25, remoteCubeY);
  }

  int localLevel = localData.getInt("level", 0);
  int remoteLevelCheck = remoteData.getInt("level", remoteData.getInt("Level", 0));

  // Check win/lose conditions based on both players' levels.
  if (remoteLevelCheck == 6 && localLevel < 6 && gameState == MULTIPLAYER) {
    gameMessage = "You lost!";
    gameState = GAME_OVER;
    gameOverTime = millis();
  }
  if (localLevel == 6 && remoteLevelCheck == 6 && gameState == MULTIPLAYER) {
    gameMessage = "It's a tie!";
    gameState = GAME_OVER;
    gameOverTime = millis();
  }
}

// ----------------------------------------------------------------------
// Game Over Screen
// Displays a message and then resets the game after a delay.
// ----------------------------------------------------------------------
void drawGameOver() {
  background(30);
  fill(255);
  textAlign(CENTER, CENTER);
  text("Game Over", width / 2, height / 2 - 40);
  text(gameMessage, width / 2, height / 2);
  text("Returning to main menu...", width / 2, height / 2 + 40);

  // After 5 seconds, reset the game back to the main menu.
  if (millis() - gameOverTime > 5000) {
    gameState = MAIN_MENU;
    localData  = new JSONObject();
    remoteData = new JSONObject();
    remoteConnected = false;
  }
  textAlign(LEFT, BASELINE);
}

// ----------------------------------------------------------------------
// Sensor Data and WebSocket Communication Handling
// ----------------------------------------------------------------------
void updateLocalData(String sensorData) {
  // Remove extra whitespace and try to parse the sensor data as JSON.
  sensorData = trim(sensorData);
  try {
    JSONObject json = parseJSONObject(sensorData);
    if (json != null) {
      // Tag the JSON data with its type and the sender's identity.
      json.setString("type", "sensorData");
      json.setString("sender", myIdentity);

      // Ensure that the level is stored under a consistent key.
      if (json.hasKey("Level")) {
        json.setInt("level", json.getInt("Level", 0));
      }
      localData = json;
      println("[INFO] Local JSON: " + json.toString());

      // In Multiplayer mode, send the sensor data over the WebSocket.
      if (gameState == MULTIPLAYER && ws != null) {
        ws.sendMessage(json.toString());
        println("[INFO] Sent: " + json.toString());
      }
    }
  } catch (Exception e) {
    println("[ERROR] Invalid JSON: " + sensorData);
  }
}

void webSocketEvent(String message) {
  println("[WS] Received: " + message);
  try {
    JSONObject json = parseJSONObject(message);
    if (json != null) {
      String type = json.getString("type");
      if (type.equals("gameOver")) {
        // Handle game over messages from the remote player.
        String winner = json.getString("winner");
        if (winner.equals(myIdentity)) {
          gameMessage = "You won!";
        } else {
          gameMessage = "You lost!";
        }
        gameState = GAME_OVER;
        gameOverTime = millis();
      }
      else if (type.equals("sensorData")) {
        // Process sensor data from the opponent.
        String sender = json.getString("sender");
        if (!sender.equals(myIdentity)) {
          // Map older key names to the newer ones if necessary.
          if (!json.hasKey("hall") && json.hasKey("Water")) {
            json.setInt("hall", json.getInt("Water", 0));
          }
          if (!json.hasKey("hallScore") && json.hasKey("WaterProximity")) {
            json.setInt("hallScore", json.getInt("WaterProximity", 0));
          }
          if (!json.hasKey("encoder") && json.hasKey("Distance")) {
            json.setInt("encoder", json.getInt("Distance", 0));
          }
          if (!json.hasKey("encoderScore") && json.hasKey("DistanceProximity")) {
            json.setInt("encoderScore", json.getInt("DistanceProximity", 0));
          }
          if (!json.hasKey("ldr") && json.hasKey("XAxis")) {
            json.setInt("ldr", json.getInt("XAxis", 0));
          }
          if (!json.hasKey("ldrScore") && json.hasKey("XAxisProximity")) {
            json.setInt("ldrScore", json.getInt("XAxisProximity", 0));
          }
          // Ensure the level key is set properly.
          if (json.hasKey("Level") && !json.hasKey("level")) {
            json.setInt("level", json.getInt("Level", 0));
          }
          remoteData = json;
          remoteConnected = true;
          lastRemoteTime = millis();
          println("[INFO] Updated remote data: " + remoteData.toString());
        }
      }
      else if (type.equals("state")) {
        // Process heartbeat messages indicating the remote is at the main menu.
        String stateVal = json.getString("state");
        if (stateVal.equals("main_menu")) {
          remoteConnected = true;
          lastRemoteTime = millis();
          println("[INFO] Received remote heartbeat");
        }
      }
    }
  } catch (Exception e) {
    println("[ERROR] Parsing WS JSON: " + message);
  }
}

// ----------------------------------------------------------------------
// Display Functions for Sensor Data and Gauges
// ----------------------------------------------------------------------

// Displays sensor data for an opponent in a vertical list.
void displayFriendData(JSONObject data, int x, int y) {
  int spacing = 30;
  text("Water: " + data.getInt("Water", 0), x, y);
  text("WaterProximity: " + data.getInt("WaterProximity", 0), x, y + spacing);
  text("Distance: " + data.getInt("Distance", 0), x, y + spacing * 2);
  text("DistanceProximity: " + data.getInt("DistanceProximity", 0), x, y + spacing * 3);
  text("XAxis: " + data.getInt("XAxis", 0), x, y + spacing * 4);
  text("XAxisProximity: " + data.getInt("XAxisProximity", 0), x, y + spacing * 5);
  text("ServoAngle: " + data.getInt("ServoAngle", 0), x, y + spacing * 6);
  text("Level: " + data.getInt("Level", 0), x, y + spacing * 7);
}

// ----------------------------------------------------------------------
// Display Sensors Horizontally
// This function arranges sensor data into three columns.
// ----------------------------------------------------------------------
void displaySensorsHorizontally(JSONObject data, float centerX, float centerY) {
  // Extract sensor values.
  int hall       = data.getInt("hall", 0);
  int hallScore  = data.getInt("hallScore", 0);

  int encoder    = data.getInt("encoder", 0);
  int encoderScore = data.getInt("encoderScore", 0);

  int ldr        = data.getInt("ldr", 0);
  int ldrScore   = data.getInt("ldrScore", 0);

  // Define dimensions and spacing for the sensor boxes.
  float boxWidth = 120;
  float spacing  = 30;

  // Calculate starting x-position for the first column.
  float startX   = centerX - (boxWidth + spacing) * 1.5;
  float y        = centerY;

  // Draw sensor boxes for each sensor type.
  drawSensorBox("Magnetic Hall", hall, hallScore, startX, y);
  drawSensorBox("Rotation", encoder, encoderScore, startX + boxWidth + spacing, y);
  drawSensorBox("Light Power", ldr, ldrScore, startX + 2 * (boxWidth + spacing), y);
}

// ----------------------------------------------------------------------
// Draw One Sensor's Box and Gauge
// Depending on the sensor type, a specific gauge is drawn.
// ----------------------------------------------------------------------
void drawSensorBox(String label, int rawValue, int score, float x, float y) {
  float centerX = x + 60; 
  float centerY = y;

  // Display the sensor label and its raw value.
  textAlign(CENTER, CENTER);
  fill(255);
  text(label, centerX, centerY - 90);
  text("Value: " + rawValue, centerX, centerY - 70);

  // Choose the gauge type based on the sensor label.
  if (label.equals("Light Power")) {
    // Draw a heatmap-like gauge for Light Power.
    drawLightFlower(score, centerX, centerY);
  } 
  else if (label.equals("Magnetic Hall")) {
    // Draw a magnet gauge for Magnetic Hall.
    drawMagnetGauge(score, centerX, centerY);
  } 
  else if (label.equals("Rotation")) {
    // Draw a larger radial gauge for the Rotation sensor.
    float gaugeSize = 100;
    float angle = map(score, 0, 100, 0, TWO_PI);

    noStroke();
    fill(80);
    ellipse(centerX, centerY, gaugeSize, gaugeSize);

    fill(255, 0, 0);  // Red arc to show the score.
    arc(centerX, centerY, gaugeSize, gaugeSize, -HALF_PI, -HALF_PI + angle);

    noFill();
    stroke(255);
    strokeWeight(2);
    ellipse(centerX, centerY, gaugeSize, gaugeSize);

    noStroke();
    fill(255);
    textAlign(CENTER, CENTER);
    textSize(16);
    text(score + "/100", centerX, centerY);
  }
  else {
    // For other sensors, draw a smaller radial gauge.
    float gaugeSize = 60;
    float angle = map(score, 0, 100, 0, TWO_PI);

    noStroke();
    fill(80);
    ellipse(centerX, centerY, gaugeSize, gaugeSize);

    fill(0, 200, 0); 
    arc(centerX, centerY, gaugeSize, gaugeSize, -HALF_PI, -HALF_PI + angle);

    noFill();
    stroke(255);
    strokeWeight(2);
    ellipse(centerX, centerY, gaugeSize, gaugeSize);

    noStroke();
    fill(255);
    textAlign(CENTER, CENTER);
    text(score + "/100", centerX, centerY);
  }

  textAlign(LEFT, BASELINE);
}

// ----------------------------------------------------------------------
// Draw Light Flower Gauge
// Creates a flower-like pattern of hexagons where the number of lit hexagons
// corresponds to the Light Power sensor's score.
// ----------------------------------------------------------------------
void drawLightFlower(int ldrScore, float centerX, float centerY) {
  float hexRadius = 8;      // Size of each hexagon
  float ring1Dist = 16;     // Distance for the first ring of hexagons
  float ring2Dist = 32;     // Distance for the second ring
  float ring3Dist = 48;     // Distance for the third ring
  
  // Calculate total number of hexagons in the pattern.
  int totalHex = 1 + 6 + 12 + 18;
  
  // Map the sensor score (0–100) to the number of hexagons to light up.
  int numLit = int(map(ldrScore, 0, 100, 0, totalHex));
  
  // Set the outline style for hexagons.
  stroke(255);
  strokeWeight(1);
  
  int counter = 0; // Counter for hexagons drawn (center first, then rings)
  
  // --- Draw the center hexagon ---
  if (counter < numLit) {
    fill(255, 255, 0); // Lit (yellow)
  } else {
    fill(50);        // Unlit (gray)
  }
  drawHexagon(centerX, centerY, hexRadius);
  counter++;
  
  // --- Draw the first ring (6 hexagons) ---
  for (int i = 0; i < 6; i++) {
    float angle = i * TWO_PI / 6;
    float x = centerX + ring1Dist * cos(angle);
    float y = centerY + ring1Dist * sin(angle);
    if (counter < numLit) {
      fill(255, 255, 0);
    } else {
      fill(50);
    }
    drawHexagon(x, y, hexRadius);
    counter++;
  }
  
  // --- Draw the second ring (12 hexagons) ---
  for (int i = 0; i < 12; i++) {
    float angle = i * TWO_PI / 12;
    float x = centerX + ring2Dist * cos(angle);
    float y = centerY + ring2Dist * sin(angle);
    if (counter < numLit) {
      fill(255, 255, 0);
    } else {
      fill(50);
    }
    drawHexagon(x, y, hexRadius);
    counter++;
  }
  
  // --- Draw the third ring (18 hexagons) ---
  for (int i = 0; i < 18; i++) {
    float angle = i * TWO_PI / 18;
    float x = centerX + ring3Dist * cos(angle);
    float y = centerY + ring3Dist * sin(angle);
    if (counter < numLit) {
      fill(255, 255, 0);
    } else {
      fill(50);
    }
    drawHexagon(x, y, hexRadius);
    counter++;
  }
}

// ----------------------------------------------------------------------
// Helper Function: Draw Hexagon
// Draws a hexagon centered at (cx, cy) with a given radius.
// ----------------------------------------------------------------------
void drawHexagon(float cx, float cy, float r) {
  beginShape();
  for (int i = 0; i < 6; i++) {
    float angle = TWO_PI / 6 * i;
    float x = cx + r * cos(angle);
    float y = cy + r * sin(angle);
    vertex(x, y);
  }
  endShape(CLOSE);
}

// ----------------------------------------------------------------------
// Draw Magnet Gauge
// Draws a gauge for the Magnetic Hall sensor with a rectangular magnet and
// blue arches to indicate the sensor's score.
// ----------------------------------------------------------------------
void drawMagnetGauge(int hallScore, float centerX, float centerY) {
  // Define dimensions and position for the magnet gauge.
  float gaugeW = 40;
  float gaugeH = 100;
  float gaugeX = centerX - gaugeW / 2;
  float gaugeY = centerY - gaugeH / 2;
  
  // Draw the rectangular magnet.
  stroke(255);
  fill(80);
  rect(gaugeX, gaugeY, gaugeW, gaugeH);
  
  // Draw a horizontal line to divide the magnet into two halves.
  line(gaugeX, gaugeY + gaugeH / 2, gaugeX + gaugeW, gaugeY + gaugeH / 2);
  
  // Label the top (N) and bottom (S) parts.
  fill(255);
  textAlign(CENTER, CENTER);
  text("N", centerX, gaugeY + gaugeH / 4);
  text("S", centerX, gaugeY + 3 * gaugeH / 4);
  
  // Draw blue arches based on the hall sensor score.
  if (hallScore > 0) {
    float t = hallScore / 100.0; // t ranges from 0 (no arch) to 1 (full arch)
    
    stroke(0, 0, 255); // Blue color for arches
    strokeWeight(3);
    
    float curveOffset = 60; // Controls the curvature of the arches
    
    // Left arch: from the top-left to bottom-left of the magnet.
    PVector p0 = new PVector(gaugeX, gaugeY);
    PVector p2 = new PVector(gaugeX, gaugeY + gaugeH);
    PVector p1 = new PVector(gaugeX - curveOffset, gaugeY + gaugeH / 2);
    drawPartialQuadraticCurve(p0, p1, p2, t);
    
    // Right arch: from the top-right to bottom-right of the magnet.
    PVector q0 = new PVector(gaugeX + gaugeW, gaugeY);
    PVector q2 = new PVector(gaugeX + gaugeW, gaugeY + gaugeH);
    PVector q1 = new PVector(gaugeX + gaugeW + curveOffset, gaugeY + gaugeH / 2);
    drawPartialQuadraticCurve(q0, q1, q2, t);
  }
}

// ----------------------------------------------------------------------
// Helper Function: Draw Partial Quadratic Curve
// Draws a portion of a quadratic Bezier curve from t=0 to t=tEnd using small line segments.
// ----------------------------------------------------------------------
void drawPartialQuadraticCurve(PVector p0, PVector p1, PVector p2, float tEnd) {
  int steps = 30;  // Number of segments for smoothness
  PVector prev = p0.copy();
  for (int i = 1; i <= steps; i++) {
    float t = (tEnd / steps) * i;
    PVector current = quadraticPoint(p0, p1, p2, t);
    line(prev.x, prev.y, current.x, current.y);
    prev = current;
  }
}

// ----------------------------------------------------------------------
// Helper Function: Compute a Point on a Quadratic Bezier Curve
// Given control points p0, p1, p2 and parameter t (0 ≤ t ≤ 1), computes the curve point.
// ----------------------------------------------------------------------
PVector quadraticPoint(PVector p0, PVector p1, PVector p2, float t) {
  float u = 1 - t;
  float x = u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x;
  float y = u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y;
  return new PVector(x, y);
}

// ----------------------------------------------------------------------
// Cube Rotation
// Turns a cube indicator smoothly so that the face of a level points
// towards the player. Other level values leave the target unchanged.
// ----------------------------------------------------------------------
class CubeRotation {
  float currentYAngle = 0, targetYAngle = 0;
  float currentXAngle = 0, targetXAngle = 0;

  void turnTo(int level) {
    if (level == 1) {            // Front face ("I")
      targetYAngle = 0;
      targetXAngle = 0;
    } else if (level == 2) {     // Right face ("II")
      targetYAngle = -HALF_PI;
      targetXAngle = 0;
    } else if (level == 3) {     // Back face ("III")
      targetYAngle = PI;
      targetXAngle = 0;
    } else if (level == 4) {     // Left face ("IV")
      targetYAngle = HALF_PI;
      targetXAngle = 0;
    } else if (level == 5) {     // Top face ("V")
      targetYAngle = 0;
      targetXAngle = -HALF_PI;
    }
    currentYAngle = lerp(currentYAngle, targetYAngle, 0.1);
    currentXAngle = lerp(currentXAngle, targetXAngle, 0.1);
  }
}

// ----------------------------------------------------------------------
// Draw Cube Indicator
// Draws a 3D cube with Roman numeral faces. The face corresponding to the current
// level (1-5) is highlighted.
// ----------------------------------------------------------------------
void drawCubeIndicatorAt(float posX, float posY, int level, CubeRotation rotation) {
  pushMatrix();
  // Move to the specified position.
  translate(posX, posY, 0);
  // Place the light before rotating, so it always shines from the player's side.
  lights();
  // Apply current rotation for a smooth effect.
  rotateY(rotation.currentYAngle);
  rotateX(rotation.currentXAngle);
  
  float s = 50;
  float half = s / 2;
  
  // FRONT FACE ("I")
  if (level == 1) {
    fill(255, 215, 0);  // Highlighted (gold)
  } else {
    fill(101, 67, 33);  // Normal (brown)
  }
  beginShape();
    vertex(-half, -half, half);
    vertex(half, -half, half);
    vertex(half, half, half);
    vertex(-half, half, half);
  endShape(CLOSE);
  pushMatrix();
    translate(0, 0, half + 0.1);
    textAlign(CENTER, CENTER);
    fill(0);
    text("I", 0, 0);
  popMatrix();
  
  // RIGHT FACE ("II")
  if (level == 2) {
    fill(255, 215, 0);
  } else {
    fill(101, 67, 33);
  }
  beginShape();
    vertex(half, -half, half);
    vertex(half, -half, -half);
    vertex(half, half, -half);
    vertex(half, half, half);
  endShape(CLOSE);
  pushMatrix();
    translate(half + 0.1, 0, 0);
    rotateY(-HALF_PI);
    textAlign(CENTER, CENTER);
    fill(0);
    text("II", 0, 0);
  popMatrix();
  
  // BACK FACE ("III")
  if (level == 3) {
    fill(255, 215, 0);
  } else {
    fill(101, 67, 33);
  }
  beginShape();
    vertex(half, -half, -half);
    vertex(-half, -half, -half);
    vertex(-half, half, -half);
    vertex(half, half, -half);
  endShape(CLOSE);
  pushMatrix();
    translate(0, 0, -half - 0.1);
    rotateY(PI);
    textAlign(CENTER, CENTER);
    fill(0);
    text("III", 0, 0);
  popMatrix();
  
  // LEFT FACE ("IV")
  if (level == 4) {
    fill(255, 215, 0);
  } else {
    fill(101, 67, 33);
  }
  beginShape();
    vertex(-half, -half, -half);
    vertex(-half, -half, half);
    vertex(-half, half, half);
    vertex(-half, half, -half);
  endShape(CLOSE);
  pushMatrix();
    translate(-half - 0.1, 0, 0);
    rotateY(-HALF_PI);
    textAlign(CENTER, CENTER); 
    fill(0);
    text("IV", 0, 0);
  popMatrix();
  
  // TOP FACE ("V")
  if (level == 5) {
    fill(255, 215, 0);
  } else {
    fill(101, 67, 33);
  }
  beginShape();
    vertex(-half, -half, -half);
    vertex(half, -half, -half);
    vertex(half, -half, half);
    vertex(-half, -half, half);
  endShape(CLOSE);
  pushMatrix();
    translate(0, -half - 0.1, 0);
    rotateX(HALF_PI);
    textAlign(CENTER, CENTER);
    fill(0);
    text("V", 0, 0);
  popMatrix();
  
  popMatrix();
  noLights();  // Keep the light from affecting the rest of the screen
}

// ----------------------------------------------------------------------
// Display Sensor Data Vertically (Simple Text)
// Shows sensor names, raw values, and scores in a vertical list.
// ----------------------------------------------------------------------
void displaySensorsVertically(JSONObject data, float startX, float startY) {
  float spacing = 30;
  textAlign(LEFT, CENTER);
  fill(255);
  text("Magnetic Hall: " + data.getInt("hall", 0) +
       " (" + data.getInt("hallScore", 0) + ")", startX, startY);
  text("Rotation: " + data.getInt("encoder", 0) +
       " (" + data.getInt("encoderScore", 0) + ")", startX, startY + spacing);
  text("Light Power: " + data.getInt("ldr", 0) +
       " (" + data.getInt("ldrScore", 0) + ")", startX, startY + 2 * spacing);
  text("Level: " + data.getInt("level", 0), startX, startY + 3 * spacing);
}

// ----------------------------------------------------------------------
// Display Animated Sensor Gauges Vertically
// Draws sensor boxes with animated gauges and displays the current level below.
// ----------------------------------------------------------------------
void displaySensorsVerticallyAnimated(JSONObject data, float startX, float startY) {
  float spacing = 180;  // Vertical gap between sensor boxes
  drawSensorBox("Magnetic Hall", data.getInt("hall", 0), data.getInt("hallScore", 0), startX, startY);
  drawSensorBox("Rotation", data.getInt("encoder", 0), data.getInt("encoderScore", 0), startX, startY + spacing);
  drawSensorBox("Light Power", data.getInt("ldr", 0), data.getInt("ldrScore", 0), startX, startY + 2 * spacing);
  textAlign(LEFT, CENTER);
  fill(255);
  text("Level: " + data.getInt("level", 0), startX, startY + 3 * spacing);
}
