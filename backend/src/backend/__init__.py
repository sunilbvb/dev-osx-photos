from __future__ import annotations

import argparse
import subprocess
from collections import Counter

import uvicorn

from backend.models import ScanMode, ScanThresholds
from backend.photos_adapter import scan_photos_library
from backend.trips import build_trips


def _format_digest(mode: ScanMode) -> tuple[str, str]:
    items, resolved_mode, resolved_path, warning = scan_photos_library(
        mode=mode,
        library_path=None,
        thresholds=ScanThresholds(),
    )
    total_gb = sum(i.size_bytes for i in items) / (1024**3)
    recoverable_gb = sum(
        i.size_bytes for i in items if i.quality_bucket != "keeper"
    ) / (1024**3)
    live_video_gb = sum(i.live_video_bytes for i in items if i.is_live_photo) / (1024**3)
    non_camera_count = sum(1 for i in items if i.is_non_camera)
    worst_count = sum(1 for i in items if i.quality_tier == "worst")
    bucket_counts = Counter(i.quality_bucket for i in items)
    trips = build_trips(items)

    lines = [
        f"dev-osx-photos Weekly Digest ({resolved_mode}: {resolved_path or 'n/a'})",
    ]
    if warning:
        lines.append(f"Warning: {warning}")
    lines.extend(
        [
            f"Library: {len(items)} items ({total_gb:.2f} GB) | Recoverable: {recoverable_gb:.2f} GB",
            (
                f"Worst quality: {worst_count} | Non-camera junk: {non_camera_count} | "
                f"Live Photo video overhead: {live_video_gb:.2f} GB"
            ),
            (
                "Buckets: "
                + ", ".join(
                    f"{bucket}={count}"
                    for bucket, count in bucket_counts.most_common()
                    if bucket != "keeper"
                )
            ),
        ]
    )
    if trips:
        top_trip = trips[0]
        top_trip_gb = top_trip.recoverable_bytes / (1024**3)
        lines.append(f"Top trip cleanup: {top_trip.title} ({top_trip.total_count} items, {top_trip_gb:.2f} GB recoverable)")

    summary_line = (
        f"{recoverable_gb:.2f} GB recoverable ({worst_count} worst, {non_camera_count} chat/web)"
    )
    return "\n".join(lines), summary_line


def main() -> None:
    """Run a CLI audit/digest or start the FastAPI server."""
    parser = argparse.ArgumentParser(description="dev-osx-photos backend server & CLI audit")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8000)
    parser.add_argument(
        "--audit",
        action="store_true",
        help="Print a read-only storage & quality audit and exit without starting the server.",
    )
    parser.add_argument(
        "--digest",
        action="store_true",
        help="Print a rich weekly cleanup digest summary and exit.",
    )
    parser.add_argument(
        "--notify",
        action="store_true",
        help="When combined with --digest, also post a macOS Notification Center banner.",
    )
    parser.add_argument(
        "--mode",
        choices=["auto", "photos", "demo"],
        default="auto",
        help="Library source mode for --audit or --digest.",
    )
    args = parser.parse_args()

    if args.digest:
        report, banner = _format_digest(args.mode)
        print(report)
        if args.notify:
            subprocess.run(
                [
                    "osascript",
                    "-e",
                    f'display notification "{banner}" with title "dev-osx-photos Digest"',
                ],
                check=False,
            )
        return

    if args.audit:
        mode: ScanMode = args.mode
        items, resolved_mode, resolved_path, warning = scan_photos_library(
            mode=mode,
            library_path=None,
            thresholds=ScanThresholds(),
        )
        total_gb = sum(i.size_bytes for i in items) / (1024**3)
        recoverable_gb = sum(
            i.size_bytes for i in items if i.quality_bucket != "keeper"
        ) / (1024**3)
        print(f"Source: {resolved_mode} ({resolved_path or 'n/a'})")
        if warning:
            print(f"Warning: {warning}")
        print(f"Items: {len(items)} | Total: {total_gb:.2f} GB | Potential cleanup: {recoverable_gb:.2f} GB")
        return

    uvicorn.run("backend.app:app", host=args.host, port=args.port, reload=False)
