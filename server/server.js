const WebSocket = require('ws');

const wss = new WebSocket.Server({ port: 8080 });

console.log("WebSocket server running on ws://localhost:8080");

wss.on('connection', (ws, req) => {
    let clientIP = req.connection.remoteAddress || req.socket.remoteAddress;
    console.log('A client connected from ' + clientIP);

    ws.on('message', (message) => {
        // Convert Buffer to string (if needed) for proper logging and sending
        let messageStr = message.toString();
        console.log('Received from client:', messageStr);

        // Broadcast message to all clients except sender
        wss.clients.forEach((client) => {
            if (client !== ws && client.readyState === WebSocket.OPEN) {
                client.send(messageStr);
                console.log('Forwarded message to a client.');
            }
        });
    });

    ws.on('close', () => {
        console.log('Client disconnected');
    });
});
