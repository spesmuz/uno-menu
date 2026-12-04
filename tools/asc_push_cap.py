"""App Store Connect API: uz.uno.airways App ID ga Push Notifications imkoniyatini yoqadi (bir marta; yoqilgan bo'lsa tegmaydi).
Kerak: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (env)."""
import os, sys, time, jwt, requests

kid, iss, p8 = os.environ.get("ASC_KEY_ID"), os.environ.get("ASC_ISSUER_ID"), os.environ.get("ASC_KEY_P8")
bundle = os.environ.get("BUNDLE_ID", "uz.uno.airways")
if not (kid and iss and p8):
    print("ASC key yo'q — o'tkazib yuborildi"); sys.exit(0)
tok = jwt.encode({"iss": iss, "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"},
                 p8, algorithm="ES256", headers={"kid": kid, "typ": "JWT"})
H = {"Authorization": "Bearer " + tok, "Content-Type": "application/json"}
API = "https://api.appstoreconnect.apple.com/v1"
r = requests.get(f"{API}/bundleIds", params={"filter[identifier]": bundle, "limit": 5}, headers=H, timeout=30)
r.raise_for_status()
ids = [b for b in r.json()["data"] if b["attributes"]["identifier"] == bundle]
if not ids:
    print("bundle id topilmadi:", bundle); sys.exit(0)
bid = ids[0]["id"]
caps = requests.get(f"{API}/bundleIds/{bid}/bundleIdCapabilities", headers=H, timeout=30).json().get("data", [])
if any(c["attributes"]["capabilityType"] == "PUSH_NOTIFICATIONS" for c in caps):
    print("Push Notifications allaqachon yoqilgan"); sys.exit(0)
body = {"data": {"type": "bundleIdCapabilities", "attributes": {"capabilityType": "PUSH_NOTIFICATIONS"},
                 "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}}}}}
r = requests.post(f"{API}/bundleIdCapabilities", json=body, headers=H, timeout=30)
print("Push Notifications yoqildi" if r.ok else f"yoqib bo'lmadi: {r.status_code} {r.text[:300]}")
