#!/usr/bin/env python3
"""Uploads assets/ui/build/hud_icons.png with the Roblox Open Cloud Assets API.

  ROBLOX_API_KEY=...  ROBLOX_USER_ID=...   (or ROBLOX_GROUP_ID=...)
  python3 tools/ui/upload_image.py [path/to/image.png]

The API key needs Assets: read + write. Keys and ids come from environment
variables only and are never committed. Images cannot be updated in place:
every upload is a new asset id, so only re-upload when the icons changed.
Prints the asset id; paste it into IconAtlas.AtlasId as "rbxassetid://<id>"
(or run build_icon_atlas.py after setting it once, which keeps the value).
Docs: https://create.roblox.com/docs/cloud/guides/usage-assets
"""
import json
import os
import sys
import time
import urllib.request
import uuid

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
DEFAULT = os.path.join(ROOT, "assets", "ui", "build", "hud_icons.png")
API = "https://apis.roblox.com/assets/v1/assets"


def main():
    key = os.environ.get("ROBLOX_API_KEY")
    user = os.environ.get("ROBLOX_USER_ID")
    group = os.environ.get("ROBLOX_GROUP_ID")
    if not key or not (user or group):
        sys.exit("Set ROBLOX_API_KEY and ROBLOX_USER_ID (or ROBLOX_GROUP_ID).")
    path = sys.argv[1] if len(sys.argv) > 1 else DEFAULT
    creator = {"groupId": group} if group else {"userId": user}
    request_json = {
        "assetType": "Decal",
        "displayName": "Driftline HUD icons",
        "description": "Driftline HUD icon atlas (original art).",
        "creationContext": {"creator": creator},
    }
    boundary = uuid.uuid4().hex
    with open(path, "rb") as f:
        data = f.read()
    body = (
        f'--{boundary}\r\nContent-Disposition: form-data; name="request"\r\nContent-Type: application/json\r\n\r\n'
        f"{json.dumps(request_json)}\r\n"
        f'--{boundary}\r\nContent-Disposition: form-data; name="fileContent"; filename="hud_icons.png"\r\n'
        f"Content-Type: image/png\r\n\r\n"
    ).encode() + data + f"\r\n--{boundary}--\r\n".encode()
    req = urllib.request.Request(
        API,
        data=body,
        headers={"x-api-key": key, "Content-Type": f"multipart/form-data; boundary={boundary}"},
    )
    with urllib.request.urlopen(req) as response:
        operation = json.load(response)
    path_op = operation["path"]
    for _ in range(30):
        time.sleep(2)
        poll = urllib.request.Request(f"https://apis.roblox.com/assets/v1/{path_op}", headers={"x-api-key": key})
        with urllib.request.urlopen(poll) as response:
            state = json.load(response)
        if state.get("done"):
            asset_id = state["response"]["assetId"]
            print(f"Uploaded. Asset id: {asset_id}")
            print(f'Set IconAtlas.AtlasId = "rbxassetid://{asset_id}"')
            print("Note: an uploaded Decal id may need the underlying Image id (Studio shows it when you insert the decal).")
            return
    sys.exit("Upload did not finish in 60 s; check the operation: " + path_op)


if __name__ == "__main__":
    main()
