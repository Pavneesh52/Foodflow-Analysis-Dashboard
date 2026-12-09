"""
Generates the synthetic FoodFlow dataset (users, sessions, events, orders).
Run:  python generate_dataset.py
Output: ../data/*.csv   (fixed random seed, so results are reproducible)

The data is SYNTHETIC. It contains deliberate data-quality problems (duplicates,
orphan IDs, future timestamps, bad order values, etc.) so the data-quality
work in the project has something real to find.
"""
import csv, os, random
from datetime import datetime, timedelta

random.seed(42)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")
os.makedirs(OUT, exist_ok=True)

START = datetime(2025, 1, 1)
END = datetime(2025, 6, 30, 23, 59, 59)
N_USERS = 3000

CITIES = ["Delhi", "Mumbai", "Bengaluru", "Hyderabad", "Pune", "Chennai", "Kolkata", "Lucknow"]
CITY_W = [20, 20, 18, 12, 10, 8, 7, 5]
CHANNELS = ["organic", "paid_social", "referral", "search_ads", "influencer"]
CHANNEL_W = [30, 25, 15, 20, 10]
CHANNEL_MULT = {"organic": 1.0, "paid_social": 0.8, "referral": 1.25, "search_ads": 0.95, "influencer": 0.85}
DEVICES = ["android", "ios", "web"]
DEVICE_W = [58, 30, 12]
DEVICE_MULT = {"android": 1.0, "ios": 1.1, "web": 0.85}
METHODS = ["upi", "card", "wallet", "cod"]
METHOD_W = [45, 25, 12, 18]
BASE_SUCCESS = {"upi": 0.90, "card": 0.88, "wallet": 0.93, "cod": 0.995}
FAIL_REASONS = {
    "upi": (["bank_decline", "timeout", "otp_failed"], [40, 35, 25]),
    "card": (["bank_decline", "otp_failed", "insufficient_funds"], [40, 35, 25]),
    "wallet": (["insufficient_funds", "timeout"], [60, 40]),
    "cod": (["timeout"], [100]),
}

def fmt(dt): return dt.strftime("%Y-%m-%d %H:%M:%S")

def pick_time(day):
    hour = random.choices(range(24), weights=[1,1,1,1,1,1,2,3,4,4,5,8,10,9,6,4,4,6,9,12,11,8,4,2])[0]
    return day.replace(hour=hour, minute=random.randint(0, 59), second=random.randint(0, 59))

# ---------------- users ----------------
users = []
for i in range(1, N_USERS + 1):
    day = START + timedelta(days=int(random.betavariate(1.3, 1.0) * 181))
    city = random.choices(CITIES, CITY_W)[0]
    channel = random.choices(CHANNELS, CHANNEL_W)[0]
    device = random.choices(DEVICES, DEVICE_W)[0]
    users.append({"user_id": f"U{i:04d}", "signup_date": day.strftime("%Y-%m-%d"),
                  "city": city, "acquisition_channel": channel, "device": device})

# ---------------- sessions ----------------
raw_sessions = []
for u in users:
    signup = datetime.strptime(u["signup_date"], "%Y-%m-%d")
    engaged = random.random() < 0.55
    n_extra = min(int(random.expovariate(1 / 6)), 40) if engaged else random.choice([0, 0, 0, 1])
    raw_sessions.append((pick_time(signup), u, True))
    for _ in range(n_extra):
        t = pick_time(signup + timedelta(days=min(random.expovariate(1 / 25), 170) + 0.1))
        if t <= END:
            raw_sessions.append((t, u, False))
raw_sessions.sort(key=lambda x: x[0])

sessions, events, orders = [], [], []
eid = oid = 0

def add_event(sid, uid, etype, t, restaurant="", method="", reason=""):
    global eid
    eid += 1
    events.append({"event_id": f"E{eid:06d}", "session_id": sid, "user_id": uid, "event_type": etype,
                   "event_timestamp": fmt(t), "restaurant_id": restaurant,
                   "payment_method": method, "failure_reason": reason})

for n, (start, u, is_first) in enumerate(raw_sessions, 1):
    sid = f"S{n:06d}"
    uid = u["user_id"]
    device = u["device"] if random.random() < 0.9 else random.choice(DEVICES)
    sessions.append({"session_id": sid, "user_id": uid, "session_start": fmt(start), "device": device})
    t = start
    add_event(sid, uid, "app_open", t)
    if random.random() > 0.88:
        continue
    rest = f"R{random.randint(1, 120):03d}"
    for _ in range(random.choice([1, 1, 2, 3])):
        t += timedelta(seconds=random.randint(10, 90))
        add_event(sid, uid, "restaurant_view", t, restaurant=rest)
    p_cart = 0.42 * (0.8 if is_first else 1.15) * CHANNEL_MULT[u["acquisition_channel"]] * DEVICE_MULT[device]
    if random.random() > p_cart:
        continue
    for _ in range(1 + (random.random() < 0.3)):
        t += timedelta(seconds=random.randint(20, 120))
        add_event(sid, uid, "add_to_cart", t, restaurant=rest)
    if random.random() > 0.60:
        continue
    t += timedelta(seconds=random.randint(20, 100))
    add_event(sid, uid, "checkout_started", t, restaurant=rest)
    if random.random() > 0.92:
        continue
    method = random.choices(METHODS, METHOD_W)[0]
    paid = False
    for attempt in range(2):
        t += timedelta(seconds=random.randint(15, 80))
        month = t.month
        p_ok = BASE_SUCCESS[method]
        if method == "card" and month == 3:        # deliberate card-gateway problem in March
            p_ok = 0.62
        if attempt == 1:
            p_ok = 0.85
        if random.random() < p_ok:
            add_event(sid, uid, "payment_completed", t, restaurant=rest, method=method)
            oid += 1
            if method == "card" and month == 3:
                pass
            status = "cancelled" if random.random() < (0.15 if method == "cod" else 0.08) else "delivered"
            value = round(max(120.0, random.gauss(380, 140)), 2)
            orders.append({"order_id": f"O{oid:06d}", "user_id": uid, "session_id": sid,
                           "order_date": fmt(t), "order_value": value,
                           "delivery_fee": random.choice([0, 30, 40, 49]),
                           "payment_method": method, "order_status": status})
            paid = True
            break
        reasons, w = FAIL_REASONS[method]
        reason = "gateway_timeout" if (method == "card" and month == 3 and random.random() < 0.7) else random.choices(reasons, w)[0]
        add_event(sid, uid, "payment_failed", t, restaurant=rest, method=method, reason=reason)
        if attempt == 0:
            if random.random() > 0.55:
                break
            if random.random() < 0.4:
                method = random.choices(METHODS, METHOD_W)[0]

# ---------------- deliberate data-quality problems ----------------
# 1. duplicate events (~1%), same content, new event_id
dups = random.sample(events, int(len(events) * 0.01))
for d in dups:
    eid += 1
    c = dict(d); c["event_id"] = f"E{eid:06d}"
    events.append(c)
# 2. orphan user ids on 20 events and 8 orders
for e in random.sample(events, 20):
    e["user_id"] = f"U9{random.randint(0, 999):03d}"
for o in random.sample(orders, 8):
    o["user_id"] = f"U9{random.randint(0, 999):03d}"
# 3. future timestamps on 18 events
for e in random.sample(events, 18):
    e["event_timestamp"] = "2030-01-15 10:00:00"
# 4. sessions that start before the user signed up (15)
signup = {u["user_id"]: u["signup_date"] for u in users}
for s in random.sample(sessions, 15):
    s["session_start"] = fmt(datetime(2024, 12, random.randint(1, 28), 12, 0, 0))
# 5. bad order values (zero / negative / missing)
for o in random.sample(orders, 9):
    o["order_value"] = random.choice([0, -150.0])
for o in random.sample(orders, 5):
    o["order_value"] = ""
# 6. inconsistent status casing and unexpected status
for o in random.sample([x for x in orders if x["order_status"] == "delivered"], 5):
    o["order_status"] = "DELIVERED"
for o in random.sample(orders, 3):
    o["order_status"] = "pending"
# 7. payment_completed events with no order row (14 orders removed)
removable = [o for o in orders if o["order_status"] == "delivered"]
gone = {o["order_id"] for o in random.sample(removable, 14)}
orders = [o for o in orders if o["order_id"] not in gone]
# 8. missing city (3%) and channel (2%)
for u in random.sample(users, int(N_USERS * 0.03)): u["city"] = ""
for u in random.sample(users, int(N_USERS * 0.02)): u["acquisition_channel"] = ""

events.sort(key=lambda e: e["event_id"])

def write(name, rows):
    with open(os.path.join(OUT, name), "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader(); w.writerows(rows)
    print(f"{name}: {len(rows)} rows")

write("users.csv", users)
write("sessions.csv", sessions)
write("events.csv", events)
write("orders.csv", orders)
