#!/usr/bin/env python3
"""Writes a synthetic journal archive for App Store screenshots and simulator walkthroughs.

    python3 AppStore/make_demo_journal.py demo-journal.json

Import the file in the app with Data > Restore from Archive. Every note is invented.
"""
import base64
import hashlib
import json
import sys
import uuid
from datetime import datetime, timedelta, timezone

REFERENCE = datetime(2001, 1, 1, tzinfo=timezone.utc)
# Local time, so that a morning run is shown in the morning wherever the screenshots are taken.
LATEST = datetime(2026, 12, 23, 15, 0).astimezone()
NAMESPACE = uuid.UUID("5b0c1f4e-7a55-4c7e-9a43-0d6f2f1f9b10")

TAGS = ["Family", "Health", "Home", "Ideas", "Reading", "Travel"]

# (days before LATEST, hour, title, tag, text)
NOTES = [
    (0, 14, "Lisbon packing list", "Travel",
     "Light rain jacket, walking shoes, the small camera and a plug adapter. Leave room in the bag for tiles "
     "from the market. Print the train tickets to Sintra in case my phone dies."),
    (1, 20, None, "Family",
     "Mom mentioned twice that her reading lamp flickers. A warm, dimmable lamp for her armchair would be a "
     "good birthday present."),
    (2, 9, "Shelter visit", "Family",
     "I visited the shelter and really liked one of the older dogs, a calm brown mix called Biscuit. The staff "
     "said she is fine alone for a few hours and sleeps through the night."),
    (3, 18, "Kitchen tap", "Home",
     "The slow drip was a worn cartridge, not the washer. Turned off the water under the sink, swapped the "
     "cartridge and it stopped. The part is a 35 mm ceramic cartridge, in case it happens again."),
    (4, 7, "Morning run", "Health",
     "5 km along the river in 29 minutes. My knee felt fine once I shortened my stride. Running before "
     "breakfast works better for me than running after work."),
    (6, 21, "The Overstory", "Reading",
     "Finished it. The chapters about the trees talking to each other through their roots stayed with me the "
     "most. I want to read something shorter next, maybe essays."),
    (7, 12, "Trip to Lisbon", "Travel",
     "Booked the flat in Graça from January 14 to 19. It is up a steep hill but has a view over the river. "
     "Anna recommends the morning train to Sintra, before the crowds arrive."),
    (9, 19, "Adopting a dog", "Family",
     "I have been thinking about adopting a dog. A smaller or older dog would suit the apartment better than "
     "a puppy. I would need someone to help with walks on Wednesdays, when I work late."),
    (10, 8, "Sleep", "Health",
     "Slept badly after coffee at five. No coffee after two from now on. Reading on paper instead of my "
     "phone helped me fall asleep faster."),
    (12, 17, "Balcony garden", "Home",
     "The tomatoes liked the sunny corner, and the basil did better in the shade. Next year I will plant the "
     "tomatoes in April and use bigger pots. The mint needs a pot of its own because it takes over."),
    (13, 22, None, "Ideas",
     "Idea for a small app: photograph the pantry shelf and get a list of what is about to expire."),
    (15, 13, "Lunch with Anna", None,
     "Anna is moving to Porto in spring. She knows the best custard tarts in Lisbon, a bakery near the "
     "botanical garden. Ask her for the name before the trip."),
    (17, 20, "Lentil soup", "Home",
     "Best version so far: red lentils, two carrots, cumin, a spoon of tomato paste and lemon at the end. "
     "Freezes well. Double the lemon next time."),
    (19, 9, "Bike service", "Home",
     "Replaced the chain and the brake pads. The mechanic said the back wheel is good for another year. "
     "Next service in June."),
    (21, 16, "Dad's stories", "Family",
     "Dad told me how he crossed the mountains by train in 1979 with one suitcase and a borrowed coat. I want "
     "to record more of these stories while he enjoys telling them."),
    (23, 7, "Stretching", "Health",
     "Ten minutes of stretching after every run, mostly calves and hips. My knee only hurts on the days I "
     "skip it."),
    (25, 21, "Reading list", "Reading",
     "Short essays: Annie Dillard, Kathleen Jamie. For the trip: a novel set in Lisbon. For Dad: anything "
     "about old railways."),
    (28, 18, "Quiet corner", "Ideas",
     "Turn the corner by the window into a place to read. A small shelf, the green chair and a warm lamp. No "
     "screens there."),
    (31, 10, "Landlord", "Home",
     "The landlord confirmed that pets are allowed if I tell him first. He will fix the hallway light in "
     "January."),
    (34, 19, "Birthday for Leo", "Family",
     "Leo turns seven on February 8. He is into volcanoes and maps. A globe with a light inside, or a kit to "
     "build a volcano."),
    (38, 8, "First cold run", "Health",
     "3 km in the frost. Gloves are a must below five degrees. Slow, but I felt great for the rest of the day."),
    (41, 20, "Work talk", "Ideas",
     "Open the talk with the mistake, not the solution. People remember the story of the broken release far "
     "better than the diagram."),
    (45, 17, "Bread", "Home",
     "The dough needs longer in the cold kitchen, about four hours instead of three. A hot pot with a lid "
     "gives a much better crust."),
    (49, 9, "Museum afternoon", None,
     "The old maps room was almost empty on a Tuesday. I liked the hand-drawn coastlines and the notes in the "
     "margins."),
]

CHANNELS = [
    ("Lisbon trip", ["Lisbon packing list", "Trip to Lisbon", "Lunch with Anna", "Reading list"]),
]


def seconds(moment):
    return (moment - REFERENCE).total_seconds()


def identifier(name):
    return str(uuid.uuid5(NAMESPACE, name)).upper()


def main(path):
    tag_ids = {name: identifier("tag " + name) for name in TAGS}
    entries = []
    for index, (days, hour, title, tag, text) in enumerate(NOTES):
        written = LATEST.replace(hour=hour, minute=(index * 7) % 60) - timedelta(days=days)
        entry = {
            "id": identifier(f"note {index}"), "text": text, "createdAt": seconds(written),
            "updatedAt": seconds(written), "captureTimeZone": "Europe/London", "revision": 1,
        }
        if title:
            entry["title"] = title
        if tag:
            entry["tagID"] = tag_ids[tag]
        entries.append(entry)

    note_ids = {entry["title"]: entry["id"] for entry in entries if "title" in entry}
    start = seconds(LATEST - timedelta(days=60))
    payload = json.dumps({
        "entries": entries,
        "tags": [{"id": tag_ids[name], "name": name, "createdAt": start} for name in TAGS],
        "channels": [
            {"id": identifier("channel " + name), "name": name, "createdAt": start,
             "noteIDs": [note_ids[title] for title in titles]}
            for name, titles in CHANNELS
        ],
        "history": [],
    }, ensure_ascii=False, sort_keys=True).encode()

    with open(path, "w") as file:
        json.dump({
            "format": "OpenLocalSimpleBrain", "version": 1, "exportedAt": seconds(LATEST),
            "sha256": hashlib.sha256(payload).hexdigest(), "payload": base64.b64encode(payload).decode(),
        }, file)
    print(f"Wrote {len(entries)} notes to {path}")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "demo-journal.json")
