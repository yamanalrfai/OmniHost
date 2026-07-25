# Terminal 1: Make sure your daemon is running (uvicorn main:app --host 0.0.0.0 --port 8000).
# Terminal 2: Run the new test script by typing python test_client.py.
import asyncio
import websockets
import json
import sys

async def test_deployment():
    uri = "ws://127.0.0.1:8000/ws/deploy"
    
    # This payload matches exactly what the Flutter app will send
    payload = {
        "action": "deploy",
        "app_name": "omnihost_test_nextcloud",
        "image": "nextcloud:latest",
        "host_port": 8080,
        "container_port": 80
    }

    print(f"🔌 Connecting to Daemon at {uri}...")
    
    try:
        async with websockets.connect(uri) as websocket:
            print("✅ Connected!")
            
            # Send the deployment request
            print(f"📤 Sending deployment command for {payload['app_name']}...")
            await websocket.send(json.dumps(payload))
            
            # Listen for the real-time stream of updates
            print("⏳ Waiting for streaming logs from Docker engine...\n")
            while True:
                response = await websocket.recv()
                data = json.loads(response)
                
                status = data.get("status")
                message = data.get("message")
                
                if status == "progress":
                    print(f"🔄 [PROGRESS]: {message}")
                elif status == "success":
                    print(f"🎉 [SUCCESS]: {message}")
                    print(f"🌐 Access URL: {data.get('details', {}).get('url', 'http://localhost:' + str(payload['host_port']))}")
                    break
                elif status == "error":
                    print(f"❌ [ERROR]: {message}")
                    if "details" in data:
                        print(f"Details: {data['details']}")
                    break
                    
    except ConnectionRefusedError:
        print("❌ ERROR: Connection refused. Is the Uvicorn daemon running on port 8000?")
    except Exception as e:
        print(f"❌ ERROR: {e}")

if __name__ == "__main__":
    print("🚀 OmniHost Daemon Tester")
    print("-" * 30)
    
    # Ensure graceful exit on Ctrl+C
    try:
        asyncio.run(test_deployment())
    except KeyboardInterrupt:
        print("\n🛑 Test cancelled by user.")
        sys.exit(0)