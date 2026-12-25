# Circuit of Secrets

An interactive puzzle game played with physical sensors instead of a keyboard. The player changes the light, turns a knob and moves a magnet to find hidden target values, while a servo-driven arrow shows how close they are. It can be played alone or against another sensor box over the internet.

Built with Arduino, Processing and Node.js as a school project in sensor programming.

## Screenshots

| Main menu | Single player | Multiplayer |
|:---:|:---:|:---:|
| ![Main menu with a stone altar and the choices Single Player and Multiplayer](docs/screenshots/menu.jpg) | ![Level cube and gauges for the magnet, knob and light sensors](docs/screenshots/singleplayer.png) | ![Both players' levels and sensor gauges side by side](docs/screenshots/multiplayer.jpg) |

The cube shows the current level, and each gauge fills up as its sensor gets closer to the hidden target. The screenshots were taken from the Processing sketch with simulated sensor data.

## How it works

```mermaid
flowchart LR
    S["Sensors<br/>light, knob, magnet"] --> A[Arduino]
    A --> M[Servo arrow]
    A -- "JSON over USB serial" --> P[Processing game]
    P <-- WebSocket --> N["Node.js relay<br/>(exposed with ngrok)"]
    N <-- WebSocket --> O["Other group's node"]
```

1. The **Arduino** reads and filters the sensors, scores each one from 0 to 100, and moves the servo according to the average score. It also runs the level logic.
2. The **Processing** sketch reads the Arduino's JSON messages and draws the menu, gauges and level indicator.
3. In multiplayer, sensor data is exchanged through a small **Node.js** WebSocket server. The first player to finish wins.

There are five levels. The target range for the light sensor and knob is randomized and shrinks each level, from 50 units wide down to 10. The magnet has a fixed threshold.

## Hardware

| Component | Role | Pin | Signal handling |
|---|---|---|---|
| Light-dependent resistor (LDR) | Sensor, analog | A0 | Exponential moving average (α = 0.2) |
| Hall magnetic sensor | Sensor, analog | A1 | Moving average over 10 samples |
| Rotary encoder | Sensor, digital | 3 (CLK), 4 (DT) | Interrupt-driven, 5 ms debounce |
| Servo motor | Actuator | 6 | Overall score mapped to 0–180° |

The electronics sit in handmade cardboard boxes: one main box and three smaller ones for the controls and the arrow.

| Main box | Inside the main box |
|:---:|:---:|
| ![Front of the main box with the title Circuit of Secrets and hand-drawn symbols](docs/hardware/front.jpg) | ![Arduino Uno and breadboard with wiring inside the main box](docs/hardware/inside.jpg) |
| The light sensor sits in the middle of the yellow flower. | Arduino Uno and breadboard. |

| Magnet | Knob | Arrow |
|:---:|:---:|:---:|
| ![Small red and blue box with a round magnet on top](docs/hardware/magnet.jpg) | ![Box decorated like a safe with a black knob](docs/hardware/knob.jpg) | ![Box with a yellow cardboard arrow driven by a servo](docs/hardware/servo.jpg) |
| Moving the magnet changes the Hall sensor's reading. | The rotary encoder, styled as a safe. | The servo turns the arrow to show how close the player is. |

## Repository structure

```
arduino/project_node/       Arduino sketch: sensors, filters, servo, level logic
processing/project_node/    Processing sketch: graphics, serial and WebSocket client
  data/                     Images and animation used by the sketch
server/                     Node.js WebSocket relay for multiplayer
docs/                       Images for this README
```

## Running it

The full game needs the physical hardware, so the repository is mainly meant to show the code. To run it with an equivalent setup:

1. **Arduino:** wire the components as in the table above and upload `arduino/project_node/project_node.ino`. Pin 3 must support interrupts, as it does on an Arduino Uno.
2. **Server (multiplayer only):** requires Node.js.
   ```sh
   cd server
   npm install
   npm start
   ```
   The server listens on port 8080. We used ngrok to make it reachable over the internet.
3. **Processing:** install the libraries [GifAnimation](https://github.com/extrapixel/gif-animation) and [Websockets](https://github.com/alexandrainst/processing_websockets), and place the font file `PerfectMystery.ttf` in `processing/project_node/data/`. The font is not included because its license only covers personal use; any other `.ttf` works if you change the file name in `createFont`. Then open `processing/project_node/project_node.pde` and adjust these values:
   - `portName`: the Arduino's serial port (`COM3` in the code)
   - the `WebsocketClient` URL: the address of the relay server (`ws://localhost:8080` in the code)
   - `myIdentity`: must be different for each player

## Credits

- The menu image and transition animation were generated with Sora.
- The menu font is Perfect Mystery by Imagex (not included).
- The multiplayer opponent was a separate node with its own sensors, built by another project group.
