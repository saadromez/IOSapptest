#!/usr/bin/env python3
"""
Checks scheduled_reminders.json and dispatches any due SMS via Dialog e-SMS.
Uses only Python standard library so no extra pip installs are required.
"""

from __future__ import annotations

import calendar
import json
import os
import sys
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path

API_ENDPOINT = "https://e-sms.dialog.lk/api/v1/message-via-url/create/url-campaign"
DATA_FILE = Path("scheduled_reminders.json")


def parse_iso(value: str | None) -> datetime | None:
    if not value:
        return None
    normalized = value.replace("Z", "+00:00")
    dt = datetime.fromisoformat(normalized)
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def format_iso(dt: datetime) -> str:
    return dt.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")


def add_months(dt: datetime, months: int) -> datetime:
    month_index = dt.month - 1 + months
    year = dt.year + month_index // 12
    month = month_index % 12 + 1
    day = min(dt.day, calendar.monthrange(year, month)[1])
    return dt.replace(year=year, month=month, day=day)


def next_occurrence(base: datetime, recurrence: str) -> datetime | None:
    if recurrence == "once":
        return None
    if recurrence == "daily":
        return base + timedelta(days=1)
    if recurrence == "weekly":
        return base + timedelta(weeks=1)
    if recurrence == "monthly":
        return add_months(base, 1)
    if recurrence == "yearly":
        return add_months(base, 12)
    return None


def send_sms(api_key: str, recipient: str, sender_mask: str, message: str) -> tuple[bool, str]:
    params = urllib.parse.urlencode(
        {
            "esmsqk": api_key,
            "list": recipient,
            "source_address": sender_mask,
            "message": message,
        }
    )
    url = f"{API_ENDPOINT}?{params}"
    req = urllib.request.Request(url, method="GET", headers={"User-Agent": "LunatechSMS-Cloud/1.1"})
    try:
        with urllib.request.urlopen(req, timeout=25) as resp:
            status = resp.status
            body = resp.read().decode("utf-8", errors="replace").strip()
            lowered = body.lower()
            if 200 <= status <= 299 and not any(k in lowered for k in ("error", "fail", "invalid")):
                return True, body or f"HTTP {status}"
            return False, body or f"HTTP {status}"
    except Exception as exc:
        return False, str(exc)


def main() -> int:
    if not DATA_FILE.exists():
        print("scheduled_reminders.json not found; nothing to do.")
        return 0

    api_key = os.environ.get("ESMS_API_KEY", "").strip()
    data = json.loads(DATA_FILE.read_text(encoding="utf-8"))
    reminders = data.get("reminders", [])
    if not reminders:
        print("No reminders queued.")
        return 0

    now = datetime.now(timezone.utc)
    changed = False
    due_found = 0

    for item in reminders:
        if not item.get("isEnabled", True):
            continue

        scheduled = parse_iso(item.get("scheduledDateISO"))
        if scheduled is None or scheduled > now:
            continue

        due_found += 1
        title = item.get("title", "Scheduled SMS")
        recipients = [r.strip() for r in item.get("recipients", []) if r.strip()]
        mask = (item.get("senderMask") or "VcareINVEST").strip()
        message = item.get("message", "")
        recurrence = (item.get("recurrence") or "once").lower()

        if not api_key:
            print(f"::warning::Reminder '{title}' is due, but ESMS_API_KEY secret is not configured.")
            continue

        if not recipients:
            print(f"Skipping '{title}': no recipients.")
            item["isEnabled"] = False
            changed = True
            continue

        sent_ok = 0
        for phone in recipients:
            ok, detail = send_sms(api_key, phone, mask, message)
            print(f"[{'OK' if ok else 'FAIL'}] {title} -> {phone}: {detail}")
            if ok:
                sent_ok += 1

        if sent_ok > 0:
            item["lastSentDateISO"] = format_iso(now)
            item["sendCount"] = int(item.get("sendCount", 0)) + sent_ok
            next_dt = next_occurrence(max(scheduled, now), recurrence)
            if next_dt is None:
                item["isEnabled"] = False
            else:
                item["scheduledDateISO"] = format_iso(next_dt)
                item["isEnabled"] = True
            changed = True

    if changed:
        data["updatedAt"] = format_iso(now)
        DATA_FILE.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        print(f"Updated {DATA_FILE} after processing {due_found} due reminder(s).")
    else:
        print(f"Checked {len(reminders)} reminder(s); {due_found} due, no updates written.")

    return 0


if __name__ == "__main__":
    sys.exit(main())
