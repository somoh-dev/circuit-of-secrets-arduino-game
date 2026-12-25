#include <Servo.h>

// Sensor pins
const int hallSensorPin = A1;   // Hall sensor (magnetic) - analog input
const int ldrPin = A0;          // Light sensor (LDR) - analog input
const int encoderPinA = 3;      // Rotary encoder CLK - digital input
const int encoderPinB = 4;      // Rotary encoder DT - digital input

// Servo motor
const int servoPin = 6;
Servo myServo;

// Variables for sensor readings and encoder
volatile int encoderValue = 0; // Encoder value (0–100)
int lastEncoderA = LOW;        // Previous state of encoder pin A

// Moving Average filter for Hall sensor
const int FILTER_SIZE = 10;     
int hallReadings[FILTER_SIZE];   // Buffer for recent Hall sensor readings
int hallIndex = 0;               // Current index in the buffer
int hallSum = 0;                 // Sum of values in the buffer

// Exponential Moving Average (EMA) for LDR sensor
float ldrFiltered = 0;
const float ALPHA = 0.2;         // Smoothing factor for EMA

// Level configuration
int currentLevel = 1;
const int maxLevel = 6;
int intervalWidth;  // Width of target range for current level

// Target ranges for encoder and LDR (randomized per level)
int encoderTargetMin, encoderTargetMax;
int ldrTargetMin, ldrTargetMax;

// Timer for level 6 (end game)
unsigned long level6Start = 0;

void setup() {
  Serial.begin(9600);
  randomSeed(analogRead(0));  // Seed the random generator

  // Set sensor pins modes
  pinMode(hallSensorPin, INPUT);
  pinMode(ldrPin, INPUT);
  pinMode(encoderPinA, INPUT_PULLUP);
  pinMode(encoderPinB, INPUT_PULLUP);

  // Initialize the Hall sensor filter buffer with initial readings
  for (int i = 0; i < FILTER_SIZE; i++) {
    hallReadings[i] = analogRead(hallSensorPin);
    hallSum += hallReadings[i];
  }

  // Attach interrupt for the rotary encoder (using encoderPinA)
  attachInterrupt(digitalPinToInterrupt(encoderPinA), updateEncoder, CHANGE);

  // Initialize the servo motor and set its initial angle to 0°
  myServo.attach(servoPin);
  myServo.write(0);

  // Set initial targets for level 1 and print start message
  setLevelTargets(currentLevel);
  Serial.println("{\"message\":\"Puzzle Game with Levels Started\", \"level\":1}");
  printLevelTargets();
}

void loop() {
  // Level 6: End game state. Set servo to 180° and restart game after 5 seconds.
  if (currentLevel == 6) {
    myServo.write(180); // Fixed angle for game end
    if (millis() - level6Start >= 5000) {
      Serial.println("{\"message\":\"PUZZLE COMPLETE! Restarting Game.\"}");
      currentLevel = 1;  // Reset to level 1
      setLevelTargets(currentLevel);
      printLevelTargets();
    }
    delay(50);
    return; // Skip rest of loop during level 6
  }

  // Read and filter sensor values
  int hallMapped = readFilteredHallSensor();   // Hall sensor value mapped to 0–100
  int ldrMapped = readFilteredLDRSensor();       // LDR sensor value mapped to 0–100
  // encoderValue is already in the range 0–100

  // Calculate scores for each sensor:

  int scoreHall = constrain(map(hallMapped, 0, 20, 0, 100), 0, 100);
  
  // Encoder: score is 100 if within target range, else scaled down.
  int scoreEncoder = calculateScore(encoderValue, encoderTargetMin, encoderTargetMax);
  
  // LDR: score is 100 if within target range, else scaled down.
  int scoreLDR = calculateScore(ldrMapped, ldrTargetMin, ldrTargetMax);
  
  // Overall score is the average of the three sensor scores (0–100)
  int overallScore = (scoreHall + scoreEncoder + scoreLDR) / 3;
  
  // Map the overall score to a servo angle (0–180°)
  int servoAngle = map(overallScore, 0, 100, 0, 180);
  
  // Update the servo position
  myServo.write(servoAngle);
  
  // Create and send a JSON message with sensor values and scores
  Serial.print("{\"hall\":"); Serial.print(hallMapped);
  Serial.print(", \"hallScore\":"); Serial.print(scoreHall);
  Serial.print(", \"encoder\":"); Serial.print(encoderValue);
  Serial.print(", \"encoderScore\":"); Serial.print(scoreEncoder);
  Serial.print(", \"ldr\":"); Serial.print(ldrMapped);
  Serial.print(", \"ldrScore\":"); Serial.print(scoreLDR);
  Serial.print(", \"overallScore\":"); Serial.print(overallScore);
  Serial.print(", \"servoAngle\":"); Serial.print(servoAngle);
  Serial.print(", \"level\":"); Serial.print(currentLevel);
  Serial.println("}");
  
  // Check if all sensors are within target ranges (level complete)
  if (overallScore == 100) {
    Serial.println("{\"message\":\"Level Complete!\"}");
    delay(1000); // Short pause to show success
    encoderValue = 0;

    currentLevel++;
    if (currentLevel < maxLevel) {
      setLevelTargets(currentLevel);
      Serial.print("{\"message\":\"Advancing to Level\", \"level\":");
      Serial.print(currentLevel);
      Serial.println("}");
      printLevelTargets();
    } else { // After level 5, move to level 6 (game end)
      level6Start = millis(); // Record start time for level 6
      // The Processing sketch shows the win screen when it receives "level":6
      Serial.println("{\"message\":\"Advancing to Level 6 (Game End), waiting 5 seconds...\", \"level\":6}");
    }
  }
  
  delay(50);  // Short delay for smoother updates
}

// Calculate a sensor score (0–100) based on how close 'value' is to the target range.
int calculateScore(int value, int targetMin, int targetMax) {
  if (value >= targetMin && value <= targetMax) {
    return 100;
  } else if (value < targetMin) {
    int error = targetMin - value;
    int maxError = targetMin;  // Worst case when value = 0
    int score = 100 - (error * 100) / maxError;
    return constrain(score, 0, 100);
  } else { // value > targetMax
    int error = value - targetMax;
    int maxError = 100 - targetMax; // Worst case when value = 100
    int score = 100 - (error * 100) / maxError;
    return constrain(score, 0, 100);
  }
}

// Set random target intervals for the encoder and LDR based on the current level.
void setLevelTargets(int level) {
  // Determine the interval width based on level:
  // Level 1: 50, Level 2: 40, Level 3: 30, Level 4: 20, Level 5: 10
  if (level == 1) {
    intervalWidth = 50;
  } else if (level == 2) {
    intervalWidth = 40;
  } else if (level == 3) {
    intervalWidth = 30;
  } else if (level == 4) {
    intervalWidth = 20;
  } else if (level == 5) {
    intervalWidth = 10;
  }
  
  // Pick a random target range that fits within 1–100 for each sensor
  encoderTargetMin = random(1, 101 - intervalWidth);
  encoderTargetMax = encoderTargetMin + intervalWidth;
  
  ldrTargetMin = random(1, 101 - intervalWidth);
  ldrTargetMax = ldrTargetMin + intervalWidth;
}

// Print the current target ranges in JSON format for debugging/feedback.
void printLevelTargets() {
  Serial.print("{\"encoderTarget\":\"");
  Serial.print(encoderTargetMin);
  Serial.print(" - ");
  Serial.print(encoderTargetMax);
  Serial.print("\", \"ldrTarget\":\"");
  Serial.print(ldrTargetMin);
  Serial.print(" - ");
  Serial.print(ldrTargetMax);
  Serial.println("\"}");
  // Also print the magnetic sensor target
  Serial.println("{\"magnetTarget\":\" > 10\"}");
}

// Apply a moving average filter to the Hall sensor readings.
int readFilteredHallSensor() {
  int newReading = analogRead(hallSensorPin);
  hallSum -= hallReadings[hallIndex];
  hallReadings[hallIndex] = newReading;
  hallSum += newReading;
  hallIndex = (hallIndex + 1) % FILTER_SIZE;  
  return map(hallSum / FILTER_SIZE, 0, 1023, 0, 100);
}

// Apply an exponential moving average filter to the LDR sensor reading.
int readFilteredLDRSensor() {
  int newReading = analogRead(ldrPin);
  ldrFiltered = ALPHA * newReading + (1 - ALPHA) * ldrFiltered;

  // Map the filtered value from 200..600 to 0..100.
  // Clamp values below 200 to 0 and above 600 to 100.
  int mappedVal;
  if (ldrFiltered < 200) {
    mappedVal = 0;
  } else if (ldrFiltered > 600) {
    mappedVal = 100;
  } else {
    mappedVal = map(ldrFiltered, 200, 600, 0, 100);
  }

  return mappedVal;
}

// Interrupt Service Routine for the rotary encoder with simple debouncing.
void updateEncoder() {
  static unsigned long lastInterruptTime = 0;
  unsigned long interruptTime = millis();
  if (interruptTime - lastInterruptTime > 5) { // Debounce period
    int currentEncoderA = digitalRead(encoderPinA);
    int currentEncoderB = digitalRead(encoderPinB);
    if (currentEncoderA != lastEncoderA) {
      if (currentEncoderB != currentEncoderA) {
        if (encoderValue < 100) encoderValue++;
      } else {
        if (encoderValue > 0) encoderValue--;
      }
    }
    lastEncoderA = currentEncoderA;
  }
  lastInterruptTime = interruptTime;
}