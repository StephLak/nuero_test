// nodejs_logger_server/server.js
const express = require('express');
const cors = require('cors');
const { v4: uuidv4 } = require('uuid');

const app = express();
const PORT = process.env.PORT || 3000;

app.use(cors()); // Allow requests from Flutter app (especially web/dev)
app.use(express.json()); // Middleware to parse JSON bodies

let loggedData = [];

// Endpoint to log commands from Flutter app
app.post('/log', (req, res) => {
    const { userId, command, clientTimestamp } = req.body;

    if (!userId || !command || !clientTimestamp) {
        return res.status(400).json({ error: 'Missing userId, command, or clientTimestamp' });
    }

    const logEntry = {
        logId: uuidv4(),
        userId,
        command,
        clientTimestamp, // Timestamp from Flutter app
        serverTimestamp: new Date().toISOString(), // Timestamp when server received it
    };

    loggedData.push(logEntry);
    console.log('Logged:', logEntry);
    res.status(201).json({ message: 'Command logged successfully', entry: logEntry });
});

// Endpoint to retrieve all session data
app.get('/sessions', (req, res) => {
    res.status(200).json(loggedData);
});

app.listen(PORT, '0.0.0.0', () => { // Listen on all available network interfaces
    console.log(`Node.js Logger Server running on http://0.0.0.0:${PORT}`);
    console.log(`Accessible via http://localhost:${PORT}`);
    // If running on a local network, it might also be accessible via your machine's IP.
});