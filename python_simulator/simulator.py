import asyncio
import websockets # type: ignore
import json
import time
import random

DEVICE_STATE = {
    "connected": False,
    "last_command": None,
    "is_running": False,
    "remaining_time": 60,
    "pause_event": asyncio.Event()
}

DEVICE_STATE["pause_event"].set()  # Not paused initially

async def handle_client(websocket):
    global DEVICE_STATE
    client_addr = websocket.remote_address
    print(f"[SIMULATOR] Client {client_addr} connected.")

    # ... (send_stop_later function remains the same as the fully logged version) ...
    async def send_stop_later():
        nonlocal client_addr
        while DEVICE_STATE["remaining_time"] > 0:
            await DEVICE_STATE["pause_event"].wait()
            await asyncio.sleep(1)
            if DEVICE_STATE["pause_event"].is_set():
                DEVICE_STATE["remaining_time"] -= 1
            if not DEVICE_STATE["is_running"]:
                print(f"[SIMULATOR] Auto-stop for {client_addr} cancelled as program is no longer running.")
                return

        if DEVICE_STATE["is_running"]:
            stop_response = {"status": "stop"}
            print(f"[SIMULATOR] Auto-sending STOP to {client_addr}: {json.dumps(stop_response)}")
            try:
                await websocket.send(json.dumps(stop_response))
                DEVICE_STATE["is_running"] = False
                DEVICE_STATE["last_command"] = "stop"
                DEVICE_STATE["remaining_time"] = 60
                DEVICE_STATE["pause_event"].set()
            except websockets.exceptions.ConnectionClosed:
                print(f"[SIMULATOR] Client {client_addr} disconnected before auto-stop could be sent.")
            except Exception as e:
                print(f"[SIMULATOR] Error sending auto-stop to {client_addr}: {e}")

    try:
        async for message_str in websocket:
            # ***** CORRECTED LOGGING ORDER *****
            # 1. Log the raw received message IMMEDIATELY.
            print(f"[SIMULATOR] RX from {client_addr}: {message_str}")

            # 2. Attempt to parse the message.
            try:
                data = json.loads(message_str)
            except json.JSONDecodeError:
                error_response = {"error": "Invalid JSON"}
                # Log the error response being sent.
                print(f"[SIMULATOR] TX to {client_addr}: {json.dumps(error_response)} (due to invalid JSON from RX: {message_str})")
                await websocket.send(json.dumps(error_response))
                continue # Move to the next message.

            cmd = data.get("command")

            # 3. Make decisions (e.g., simulate command loss).
            # This random drop happens *after* logging RX but *before* full processing.
            if random.random() < 0.2:
                # Log the drop decision.
                print(f"[SIMULATOR] [DROP] Command '{cmd}' from {client_addr} (raw: {message_str}) dropped, no response sent.")
                continue # Skip further processing for this dropped command.

            # 4. If not dropped, log that we are processing it.
            print(f"[SIMULATOR] Processing command '{cmd}' from {client_addr} (raw: {message_str})")

            response_payload = None

            if cmd == "pair":
                DEVICE_STATE["connected"] = True
                response_payload = {"status": "connected"}
                DEVICE_STATE["is_running"] = False
                DEVICE_STATE["remaining_time"] = 60
                DEVICE_STATE["pause_event"].set()

            elif not DEVICE_STATE["connected"]:
                response_payload = {"status": "not_connected"}

            elif cmd == "start":
                if not DEVICE_STATE["is_running"]:
                    DEVICE_STATE["is_running"] = True
                    DEVICE_STATE["remaining_time"] = 60
                    DEVICE_STATE["pause_event"].set()
                    print(f"[SIMULATOR] Starting 60s auto-stop timer for {client_addr}.")
                    asyncio.create_task(send_stop_later())
                DEVICE_STATE["last_command"] = "start"
                response_payload = {"status": "start"}

            elif cmd == "pause":
                if DEVICE_STATE["is_running"]:
                    DEVICE_STATE["pause_event"].clear()
                    DEVICE_STATE["last_command"] = "pause"
                    response_payload = {"status": "pause"}
                    print(f"[SIMULATOR] Program paused for {client_addr}. Auto-stop timer also paused.")
                else:
                    response_payload = {"status": "not_running"}

            elif cmd == "continue":
                if DEVICE_STATE["is_running"] and not DEVICE_STATE["pause_event"].is_set():
                    DEVICE_STATE["pause_event"].set()
                    DEVICE_STATE["last_command"] = "continue"
                    response_payload = {"status": "continue"}
                    print(f"[SIMULATOR] Program continued for {client_addr}. Auto-stop timer resumed.")
                elif not DEVICE_STATE["is_running"]:
                     response_payload = {"status": "not_running"}
                else:
                    response_payload = {"status": "not_paused"}

            elif cmd == "stop":
                DEVICE_STATE["is_running"] = False
                DEVICE_STATE["pause_event"].set()
                DEVICE_STATE["remaining_time"] = 60
                DEVICE_STATE["last_command"] = "stop"
                response_payload = {"status": "stop"}
                print(f"[SIMULATOR] Program stopped by command for {client_addr}. Auto-stop timer reset/cancelled.")

            else:
                response_payload = {"error": "Unknown command"}

            # 5. If a response is to be sent, log it before sending.
            if response_payload:
                print(f"[SIMULATOR] TX to {client_addr}: {json.dumps(response_payload)}")
                await websocket.send(json.dumps(response_payload))

    except websockets.exceptions.ConnectionClosedOK:
        print(f"[SIMULATOR] Client {client_addr} disconnected gracefully.")
    except websockets.exceptions.ConnectionClosedError as e:
        print(f"[SIMULATOR] Client {client_addr} disconnected with error: {e}")
    except Exception as e:
        print(f"[SIMULATOR] Error in handle_client for {client_addr}: {type(e).__name__} - {e}")
    finally:
        print(f"[SIMULATOR] Connection with {client_addr} closed.")


async def main():
    async with websockets.serve(handle_client, "localhost", 8000):
        print("[SIMULATOR] Simulator running on ws://localhost:8000")
        await asyncio.Future()

if __name__ == "__main__":
    DEVICE_STATE["connected"] = False
    DEVICE_STATE["is_running"] = False
    DEVICE_STATE["pause_event"].set()
    DEVICE_STATE["remaining_time"] = 60
    asyncio.run(main())