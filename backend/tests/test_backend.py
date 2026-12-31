from __future__ import annotations

import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from backend.ai_analyzer import classify_ocr_document, is_mlx_vlm_available, render_contact_sheet
from backend.app import create_app
from backend.cache import LibraryCache
from backend.models import (
    AiAnalyzeRequest,
    AiClusterPickRequest,
    ClusterBuildRequest,
    DeletePhotosRequest,
    GoalPlanRequest,
    NaturalSearchRequest,
    PhotoItem,
    ScanRequest,
    ScanThresholds,
    ScoreBreakdown,
    SmartRecipeCreateRequest,
    StageAlbumRequest,
    TriageUpdateRequest,
    VideoRescueRequest,
    VisualAskRequest,
    VisualIndexJobRequest,
    VisualIndexRequest,
)
from backend.photos_adapter import open_in_photos_app
from backend.scoring import classify_and_score, compute_quality_tier


def _route_endpoint(app, path: str, method: str = "GET"):
    for route in app.routes:
        if getattr(route, "path", None) == path and method in getattr(route, "methods", set()):
            return route.endpoint
    raise KeyError(f"Route {method} {path} not found")


class ScoringTests(unittest.TestCase):
    def test_favorite_and_person_are_protected(self) -> None:
        item = PhotoItem(
            uuid="U1",
            filename="IMG_1.HEIC",
            media_type="photo",
            date_iso="2025-01-01T10:00:00Z",
            size_bytes=5_000_000,
            is_favorite=True,
            persons=["Aarav"],
            scores=ScoreBreakdown(overall=0.1, failure=-0.8),
        )
        scored = classify_and_score(item, ScanThresholds())
        self.assertEqual(scored.quality_bucket, "keeper")
        self.assertEqual(scored.roi_score, 0.0)
        self.assertTrue(any("Favorite" in r for r in scored.protected_reasons))
        self.assertTrue(any("Person" in r for r in scored.protected_reasons))

    def test_blurry_photo_has_positive_roi_and_bucket(self) -> None:
        item = PhotoItem(
            uuid="U2",
            filename="IMG_2.HEIC",
            media_type="photo",
            date_iso="2025-01-01T10:00:00Z",
            size_bytes=4 * 1024 * 1024,
            scores=ScoreBreakdown(overall=0.12, failure=-0.7),
        )
        scored = classify_and_score(item, ScanThresholds())
        self.assertEqual(scored.quality_bucket, "blurry")
        self.assertGreater(scored.roi_score, 0.0)
        self.assertGreaterEqual(len(scored.cleanup_reasons), 2)

    def test_receipt_screenshot_is_protected(self) -> None:
        item = PhotoItem(
            uuid="U3",
            filename="IMG_3.PNG",
            media_type="photo",
            date_iso="2025-01-01T10:00:00Z",
            size_bytes=2 * 1024 * 1024,
            is_screenshot=True,
            labels=["Document", "Receipt"],
            scores=ScoreBreakdown(overall=0.15),
        )
        scored = classify_and_score(item, ScanThresholds())
        self.assertEqual(scored.quality_bucket, "keeper")
        self.assertTrue(any("receipt" in r.lower() for r in scored.protected_reasons))

    def test_quality_tiers_cover_best_average_bad_worst_unscored(self) -> None:
        self.assertEqual(compute_quality_tier(ScoreBreakdown(overall=0.85)), "best")
        self.assertEqual(compute_quality_tier(ScoreBreakdown(overall=0.52)), "average")
        self.assertEqual(compute_quality_tier(ScoreBreakdown(overall=0.28)), "bad")
        self.assertEqual(compute_quality_tier(ScoreBreakdown(overall=0.14, failure=-0.7)), "worst")
        self.assertEqual(compute_quality_tier(ScoreBreakdown()), "unscored")

    def test_non_camera_downloaded_junk_classification(self) -> None:
        item = PhotoItem(
            uuid="U-WA",
            filename="WA_IMG_2025.JPG",
            media_type="photo",
            date_iso="2025-02-10T10:00:00Z",
            size_bytes=950_000,
            is_screenshot=False,
            camera_make=None,
            camera_model=None,
            scores=ScoreBreakdown(overall=0.45),
        )
        scored = classify_and_score(item, ScanThresholds())
        self.assertTrue(scored.is_non_camera)
        self.assertEqual(scored.quality_bucket, "downloaded_junk")
        self.assertGreater(scored.roi_score, 0.0)


class ApiAndCacheTests(unittest.TestCase):
    def test_demo_scan_triage_thumbnail_and_stage_flow(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "test.db"
            app = create_app(cache_path=db_path)

            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            list_fn = _route_endpoint(app, "/api/photos", "GET")
            albums_fn = _route_endpoint(app, "/api/albums", "GET")
            thumb_fn = _route_endpoint(app, "/api/photos/{uuid}/thumbnail", "GET")
            full_fn = _route_endpoint(app, "/api/photos/{uuid}/full", "GET")
            open_fn = _route_endpoint(app, "/api/photos/{uuid}/open", "POST")
            triage_fn = _route_endpoint(app, "/api/triage", "POST")
            stage_fn = _route_endpoint(app, "/api/stage", "POST")
            delete_fn = _route_endpoint(app, "/api/delete", "POST")
            summary_fn = _route_endpoint(app, "/api/summary", "GET")

            scan_res = scan_fn(ScanRequest(mode="demo"))
            self.assertEqual(scan_res.summary.source_mode, "demo")
            self.assertGreater(scan_res.summary.total_items, 10)
            self.assertGreater(scan_res.summary.recoverable_bytes, 0)

            candidates = list_fn(
                bucket="candidates",
                quality_tier="all",
                media_type="all",
                album="all",
                person="all",
                year="all",
                live_only=False,
                non_camera_only=False,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="roi",
                offset=0,
                limit=50,
            )
            self.assertGreater(candidates.total, 0)
            first = candidates.items[0]

            # Existing album stats + tier & media_type filtering
            albums_res = albums_fn()
            goa = next(a for a in albums_res.albums if a.name == "Goa Trip")
            self.assertEqual(goa.total_count, 4)
            self.assertEqual(goa.best_count, 1)
            self.assertEqual(goa.average_count, 1)
            self.assertEqual(goa.bad_count, 1)
            self.assertEqual(goa.worst_count, 1)

            goa_worst = list_fn(
                bucket="all",
                quality_tier="worst",
                media_type="photo",
                album="Goa Trip",
                person="all",
                year="all",
                live_only=False,
                non_camera_only=False,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="worst_score",
                offset=0,
                limit=50,
            )
            self.assertEqual(goa_worst.total, 1)
            self.assertEqual(goa_worst.items[0].quality_tier, "worst")

            videos_only = list_fn(
                bucket="all",
                quality_tier="all",
                media_type="video",
                album="all",
                person="all",
                year="all",
                live_only=False,
                non_camera_only=False,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="size",
                offset=0,
                limit=50,
            )
            self.assertGreater(videos_only.total, 0)
            self.assertTrue(all(i.media_type == "video" for i in videos_only.items))

            thumb_resp = thumb_fn(first.uuid)
            self.assertEqual(thumb_resp.media_type, "image/jpeg")
            self.assertTrue(thumb_resp.body.startswith(b"\xff\xd8"))

            full_resp = full_fn(first.uuid, download=False)
            self.assertEqual(full_resp.media_type, "image/jpeg")
            self.assertTrue(full_resp.body.startswith(b"\xff\xd8"))

            open_res = open_fn(first.uuid)
            self.assertTrue(open_res["simulated"])
            self.assertEqual(open_res["uuid"], first.uuid)

            triage_res = triage_fn(TriageUpdateRequest(uuids=[first.uuid], status="trash"))
            self.assertEqual(triage_res.updated_count, 1)
            self.assertEqual(triage_res.summary.staged_trash_count, 1)

            # Re-scanning preserves user triage decision
            scan_again = scan_fn(ScanRequest(mode="demo"))
            self.assertEqual(scan_again.summary.staged_trash_count, 1)

            stage_res = stage_fn(StageAlbumRequest(album_name="Test Review"))
            self.assertTrue(stage_res.simulated)
            self.assertEqual(stage_res.staged_count, 1)
            self.assertEqual(summary_fn().staged_trash_count, 1)

            delete_res = delete_fn(DeletePhotosRequest())
            self.assertTrue(delete_res.simulated)
            self.assertEqual(delete_res.deleted_count, 1)
            self.assertEqual(delete_res.summary.staged_trash_count, 0)

            # Cache protects favorite items by default on first scan
            cache = LibraryCache(db_path)
            protected_items, _ = cache.list_photos(triage_status="protect")
            self.assertGreater(len(protected_items), 0)

    def test_mounts_built_web_ui_when_index_exists(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db_path = tmp_path / "test.db"
            web_dir = tmp_path / "web"
            web_dir.mkdir()
            (web_dir / "index.html").write_text("<html><body>dev-osx-photos</body></html>", encoding="utf-8")

            app = create_app(cache_path=db_path, web_dir=web_dir)
            health_fn = _route_endpoint(app, "/api/health", "GET")
            self.assertTrue(health_fn()["web_ui"])
            self.assertTrue(any(getattr(route, "name", None) == "web-ui" for route in app.routes))

    def test_clusters_ai_video_rescue_analytics_and_goal_plan(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db_path = tmp_path / "test.db"
            app = create_app(cache_path=db_path)

            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            build_clusters_fn = _route_endpoint(app, "/api/clusters/build", "POST")
            trash_cluster_fn = _route_endpoint(app, "/api/clusters/{cluster_id}/trash-extras", "POST")
            ai_pick_fn = _route_endpoint(app, "/api/clusters/{cluster_id}/ai-pick", "POST")
            ai_status_fn = _route_endpoint(app, "/api/ai/status", "GET")
            ai_analyze_fn = _route_endpoint(app, "/api/ai/analyze", "POST")
            storyboard_fn = _route_endpoint(app, "/api/photos/{uuid}/storyboard", "GET")
            rescue_fn = _route_endpoint(app, "/api/photos/{uuid}/rescue", "POST")
            analytics_fn = _route_endpoint(app, "/api/analytics", "GET")
            goal_plan_fn = _route_endpoint(app, "/api/goal-plan", "POST")
            list_fn = _route_endpoint(app, "/api/photos", "GET")

            scan_fn(ScanRequest(mode="demo"))

            # Clusters (demo Goa Trip / Beach photos taken close together or large window)
            cluster_res = build_clusters_fn(
                ClusterBuildRequest(time_window_sec=180, distance_threshold=0.95, limit=100)
            )
            self.assertGreater(len(cluster_res.clusters), 0)
            first_cluster = cluster_res.clusters[0]
            ai_pick = ai_pick_fn(first_cluster.cluster_id, AiClusterPickRequest(provider="apple_vision"))
            self.assertIsNotNone(ai_pick.ai_pick_uuid)
            trash_cluster_fn(first_cluster.cluster_id)

            # AI Status & Local OCR / Heuristic Analysis + Contact Sheet
            status = ai_status_fn(ollama_url="http://127.0.0.1:59999")
            self.assertFalse(status.ollama_running)
            analyze_res = ai_analyze_fn(AiAnalyzeRequest(provider="apple_vision", limit=6))
            self.assertEqual(analyze_res.analyzed_count, 6)
            cat, has_pii = classify_ocr_document(
                "Passport No A1234",
                analyze_res.items[0],
            )
            self.assertEqual(cat, "id_document")
            self.assertTrue(has_pii)

            # Video storyboard + simulated archive/compression rescue
            videos = list_fn(
                bucket="all",
                quality_tier="all",
                media_type="video",
                album="all",
                person="all",
                year="all",
                live_only=False,
                non_camera_only=False,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="size",
                offset=0,
                limit=5,
            )
            vid = videos.items[0]
            sb = storyboard_fn(vid.uuid)
            self.assertTrue(sb.body.startswith(b"\xff\xd8"))
            rescue_dir = tmp_path / "archive"
            rescue_res = rescue_fn(
                vid.uuid,
                VideoRescueRequest(dest_dir=str(rescue_dir), compress_1080p=True),
            )
            self.assertTrue(rescue_res.simulated)
            self.assertGreater(rescue_res.saved_bytes, 0)
            self.assertTrue(Path(rescue_res.output_path).is_file())

            # Analytics & Goal Plan
            years = analytics_fn().years
            self.assertGreater(len(years), 0)
            plan = goal_plan_fn(GoalPlanRequest(target_gb=1.5))
            self.assertGreater(plan.item_count, 0)
            self.assertGreater(plan.planned_bytes, 0)

            # Contact sheet helper renders valid JPEG
            grid = render_contact_sheet([sb.body, sb.body])
            self.assertTrue(grid.startswith(b"\xff\xd8"))

    def test_live_photos_trips_nl_search_audit_log_and_mlx_probe(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "test.db"
            app = create_app(cache_path=db_path)

            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            list_fn = _route_endpoint(app, "/api/photos", "GET")
            trips_fn = _route_endpoint(app, "/api/trips", "GET")
            nl_search_fn = _route_endpoint(app, "/api/search/nl", "POST")
            audit_fn = _route_endpoint(app, "/api/audit-log", "GET")
            triage_fn = _route_endpoint(app, "/api/triage", "POST")
            delete_fn = _route_endpoint(app, "/api/delete", "POST")
            ai_status_fn = _route_endpoint(app, "/api/ai/status", "GET")

            scan = scan_fn(ScanRequest(mode="demo"))
            self.assertGreater(scan.summary.live_photo_count, 0)
            self.assertGreater(scan.summary.live_video_bytes, 0)
            self.assertGreater(scan.summary.non_camera_count, 0)

            live_items = list_fn(
                bucket="all",
                quality_tier="all",
                media_type="all",
                album="all",
                person="all",
                year="all",
                live_only=True,
                non_camera_only=False,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="roi",
                offset=0,
                limit=50,
            )
            self.assertEqual(live_items.total, scan.summary.live_photo_count)
            self.assertTrue(all(i.is_live_photo for i in live_items.items))

            junk_items = list_fn(
                bucket="downloaded_junk",
                quality_tier="all",
                media_type="all",
                album="all",
                person="all",
                year="all",
                live_only=False,
                non_camera_only=True,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="roi",
                offset=0,
                limit=50,
            )
            self.assertGreater(junk_items.total, 0)
            self.assertTrue(all(i.is_non_camera for i in junk_items.items))

            trips = trips_fn().trips
            self.assertGreater(len(trips), 0)
            self.assertTrue(any("Goa" in t.title for t in trips))

            nl_goa = nl_search_fn(NaturalSearchRequest(query="blurry photos from Goa"))
            self.assertGreater(nl_goa.total, 0)
            self.assertIn("blurry", nl_goa.interpreted_filters)
            self.assertTrue(any("Goa" in (i.place_name or "") for i in nl_goa.items))

            nl_wa = nl_search_fn(NaturalSearchRequest(query="whatsapp downloaded junk"))
            self.assertGreater(nl_wa.total, 0)
            self.assertTrue(all(i.is_non_camera or i.quality_bucket == "downloaded_junk" for i in nl_wa.items))

            target = junk_items.items[0]
            triage_fn(TriageUpdateRequest(uuids=[target.uuid], status="trash"))
            delete_fn(DeletePhotosRequest(uuids=[target.uuid]))
            audit = audit_fn()
            self.assertEqual(len(audit.entries), 1)
            self.assertTrue(audit.entries[0].simulated)
            self.assertIn(target.filename, audit.entries[0].filenames)

            status = ai_status_fn(ollama_url="http://127.0.0.1:59999")
            self.assertEqual(status.mlx_vlm_available, is_mlx_vlm_available())

    def test_visual_ask_people_albums_dates_and_situations(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "test.db"
            app = create_app(cache_path=db_path)

            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            list_fn = _route_endpoint(app, "/api/photos", "GET")
            facets_fn = _route_endpoint(app, "/api/facets", "GET")
            nl_search_fn = _route_endpoint(app, "/api/search/nl", "POST")
            ask_fn = _route_endpoint(app, "/api/ai/ask-photos", "POST")
            index_fn = _route_endpoint(app, "/api/ai/index-library", "POST")

            scan_fn(ScanRequest(mode="demo"))

            # Facets expose albums, recognized people, situations, places, and years
            facets = facets_fn()
            self.assertIn("Goa Trip", facets.albums)
            person_names = {p.name for p in facets.persons}
            self.assertIn("Aarav", person_names)
            self.assertIn("Maya", person_names)
            self.assertGreater(len(facets.situations), 0)

            # Person filter in GET /api/photos
            maya_photos = list_fn(
                bucket="all",
                quality_tier="all",
                media_type="all",
                album="all",
                person="Maya",
                year="all",
                live_only=False,
                non_camera_only=False,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="roi",
                offset=0,
                limit=50,
            )
            self.assertGreater(maya_photos.total, 0)
            self.assertTrue(all("Maya" in i.persons for i in maya_photos.items))

            # Natural language: one eye closed (visual defect)
            one_eye = nl_search_fn(NaturalSearchRequest(query="photos with one eye closed"))
            self.assertEqual(one_eye.total, 1)
            self.assertEqual(one_eye.items[0].filename, "IMG_4015_BLINK.HEIC")
            self.assertIn("visual:one_eye_closed", one_eye.interpreted_filters)

            # Natural language: person + situation + blink
            maya_dinner = nl_search_fn(NaturalSearchRequest(query="Maya eyes closed at dinner"))
            self.assertEqual(maya_dinner.total, 1)
            self.assertEqual(maya_dinner.items[0].filename, "IMG_4205_BLINK.HEIC")
            self.assertIn("person:Maya", maya_dinner.interpreted_filters)

            # Natural language: album + tier
            goa_worst = nl_search_fn(NaturalSearchRequest(query="worst photos in Goa Trip album"))
            self.assertEqual(goa_worst.total, 1)
            self.assertIn("album:Goa Trip", goa_worst.interpreted_filters)

            # Natural language: specific month / date
            jan_items = nl_search_fn(NaturalSearchRequest(query="photos in Jan 2025"))
            self.assertGreater(jan_items.total, 0)
            self.assertTrue(all(i.date_iso.startswith("2025-01") for i in jan_items.items))

            # Natural language: situation synonym ("food" -> Dinner) + tilted horizon
            food_items = nl_search_fn(NaturalSearchRequest(query="food photos"))
            self.assertGreater(food_items.total, 0)
            tilted = nl_search_fn(NaturalSearchRequest(query="tilted horizon photos"))
            self.assertEqual(tilted.total, 1)
            self.assertEqual(tilted.items[0].filename, "IMG_4189_TILTED.HEIC")

            # Live visual ask endpoint (Apple Vision / cached telemetry)
            ask_one_eye = ask_fn(
                VisualAskRequest(question="one eye closed", provider="apple_vision", limit=30)
            )
            self.assertGreater(ask_one_eye.inspected_count, 0)
            self.assertEqual(len(ask_one_eye.matches), 1)
            self.assertEqual(ask_one_eye.matches[0].item.filename, "IMG_4015_BLINK.HEIC")

            ask_maya = ask_fn(
                VisualAskRequest(
                    question="eyes closed",
                    provider="apple_vision",
                    person="Maya",
                    limit=20,
                )
            )
            self.assertEqual(len(ask_maya.matches), 1)
            self.assertEqual(ask_maya.matches[0].item.filename, "IMG_4205_BLINK.HEIC")

            # Systematic open-ended expression & lighting queries
            smiling = nl_search_fn(NaturalSearchRequest(query="smile photos"))
            self.assertGreaterEqual(smiling.total, 2)
            self.assertIn("expression:smiling", smiling.interpreted_filters)
            self.assertTrue(any("smiling" in i.visual_tags for i in smiling.items))

            crying = nl_search_fn(NaturalSearchRequest(query="crying photos"))
            self.assertEqual(crying.total, 1)
            self.assertEqual(crying.items[0].filename, "IMG_4016_CRY.HEIC")
            self.assertIn("expression:crying_or_sad", crying.interpreted_filters)

            dark = nl_search_fn(NaturalSearchRequest(query="dark photos"))
            self.assertGreaterEqual(dark.total, 2)
            self.assertIn("lighting:dark_or_low_light", dark.interpreted_filters)
            self.assertTrue(any(i.filename == "IMG_4119_DARK.HEIC" for i in dark.items))

            ask_crying = ask_fn(VisualAskRequest(question="crying or sad photos", provider="apple_vision", limit=30))
            self.assertEqual(len(ask_crying.matches), 1)
            self.assertEqual(ask_crying.matches[0].item.filename, "IMG_4016_CRY.HEIC")

            indexed = index_fn(VisualIndexRequest(provider="apple_vision", only_unindexed=True, limit=10))
            self.assertGreater(indexed.indexed_count, 0)
            self.assertTrue(all(it.ai_caption for it in indexed.items))

    def test_open_in_photos_uses_fast_url_scheme_and_fallback(self) -> None:
        calls: list[list[str]] = []

        def fake_run(cmd, **kwargs):
            calls.append(list(cmd))
            return subprocess.CompletedProcess(cmd, 0, stdout="", stderr="")

        with patch("backend.photos_adapter.subprocess.run", side_effect=fake_run):
            simulated, msg = open_in_photos_app(
                uuid="32EEBC0E-12F6-4BAD-AAC9-9A55FC157886/L0/001",
                source_mode="photos",
            )
        self.assertFalse(simulated)
        self.assertIn("Photos.app", msg)
        self.assertEqual(calls[0][0], "osascript")
        self.assertIn('spotlight media item id "32EEBC0E-12F6-4BAD-AAC9-9A55FC157886/L0/001"', calls[0][2])

        with tempfile.TemporaryDirectory() as tmp:
            sample_file = Path(tmp) / "IMG_1.HEIC"
            sample_file.write_bytes(b"test")
            fallback_calls: list[list[str]] = []

            def fail_photos_ok_finder(cmd, **kwargs):
                fallback_calls.append(list(cmd))
                rc = 0 if cmd[:2] == ["open", "-R"] else 1
                return subprocess.CompletedProcess(cmd, rc, stdout="", stderr="unavailable" if rc else "")

            with patch("backend.photos_adapter.subprocess.run", side_effect=fail_photos_ok_finder):
                sim2, msg2 = open_in_photos_app(
                    uuid="32EEBC0E-12F6-4BAD-AAC9-9A55FC157886",
                    source_mode="photos",
                    original_path=str(sample_file),
                )
            self.assertFalse(sim2)
            self.assertIn("Finder", msg2)
            self.assertEqual(fallback_calls[-1], ["open", "-R", str(sample_file)])

    def test_background_indexer_recipes_twins_and_csv_export(self) -> None:
        import time

        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "test.db"
            app = create_app(cache_path=db_path)

            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            start_fn = _route_endpoint(app, "/api/ai/index-job/start", "POST")
            status_fn = _route_endpoint(app, "/api/ai/index-job/status", "GET")
            stats_fn = _route_endpoint(app, "/api/visual-stats", "GET")
            recipes_list_fn = _route_endpoint(app, "/api/recipes", "GET")
            recipes_create_fn = _route_endpoint(app, "/api/recipes", "POST")
            recipes_del_fn = _route_endpoint(app, "/api/recipes/{recipe_id}", "DELETE")
            twins_fn = _route_endpoint(app, "/api/photos/{uuid}/twins", "GET")
            export_fn = _route_endpoint(app, "/api/audit-log/export", "GET")
            list_fn = _route_endpoint(app, "/api/photos", "GET")

            scan_fn(ScanRequest(mode="demo"))

            # Seeded smart cleanup recipes + create/delete lifecycle
            initial_recipes = recipes_list_fn().recipes
            self.assertGreaterEqual(len(initial_recipes), 6)
            created = recipes_create_fn(
                SmartRecipeCreateRequest(name="My Blink Check", query="one eye closed", description="test")
            )
            self.assertEqual(created.name, "My Blink Check")
            del_res = recipes_del_fn(created.id)
            self.assertTrue(del_res["deleted"])

            # Background visual indexer job runs cleanly and updates stats
            st = start_fn(VisualIndexJobRequest(provider="apple_vision", only_unindexed=True, limit=8))
            for _ in range(40):
                if not st.running:
                    break
                time.sleep(0.05)
                st = status_fn()
            self.assertFalse(st.running)
            self.assertGreater(st.indexed, 0)
            vstats = stats_fn()
            self.assertGreater(vstats.indexed_photos, 0)
            self.assertGreater(vstats.indexed_percent, 0.0)

            # Side-by-side twin finder finds nearby burst shots in Goa Trip
            all_photos = list_fn(
                bucket="all",
                quality_tier="all",
                media_type="photo",
                album="Goa Trip",
                person="all",
                year="all",
                live_only=False,
                non_camera_only=False,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="newest",
                offset=0,
                limit=20,
            ).items
            burst_shot = next(p for p in all_photos if p.filename == "IMG_4130.HEIC")
            twin_res = twins_fn(burst_shot.uuid, window_seconds=300)
            self.assertGreaterEqual(len(twin_res.twins), 1)
            self.assertEqual(twin_res.recommended_keep_uuid, next(p.uuid for p in all_photos if p.filename == "IMG_4131.HEIC"))

            # Audit log CSV export returns valid CSV header
            csv_resp = export_fn()
            self.assertIn("text/csv", csv_resp.media_type)
            self.assertIn("id,deleted_at,deleted_count", csv_resp.body.decode("utf-8"))

    def test_best_photos_for_person_ranking(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            app = create_app(cache_path=Path(tmp) / "best.db")
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            best_fn = _route_endpoint(app, "/api/people/best", "GET")

            scan_fn(ScanRequest(mode="demo"))
            # Partial, case-insensitive match for "Maya"
            res = best_fn(person="maya", limit=20, include_videos=False)
            self.assertGreater(res.total_candidates, 0)
            self.assertGreaterEqual(len(res.picks), 1)
            scores = [pick.beauty_score for pick in res.picks]
            self.assertEqual(scores, sorted(scores, reverse=True))
            # Best pick should not be crying/blinking
            top = res.picks[0]
            self.assertTrue(all(t not in top.item.visual_tags for t in ("crying_or_distressed", "one_eye_closed")))
            self.assertGreaterEqual(top.beauty_score, 50)
            self.assertGreater(len(top.highlights), 0)

            # Empty person returns best picks across all recognized people
            all_res = best_fn(person="", limit=10, include_videos=False)
            self.assertGreaterEqual(all_res.total_candidates, res.total_candidates)

    def test_memories_undo_rules_categories_and_storage_breakdown(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            app = create_app(cache_path=tmp_path / "suite.db")
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            triage_fn = _route_endpoint(app, "/api/triage", "POST")
            undo_fn = _route_endpoint(app, "/api/triage/undo", "POST")
            rules_fn = _route_endpoint(app, "/api/cleanup/rules/dry-run", "GET")
            ss_fn = _route_endpoint(app, "/api/screenshots/categories", "GET")
            breakdown_fn = _route_endpoint(app, "/api/analytics/storage-breakdown", "GET")
            dup_vid_fn = _route_endpoint(app, "/api/videos/duplicates", "GET")
            crop_fn = _route_endpoint(app, "/api/photos/{uuid}/status-crop", "GET")
            collage_fn = _route_endpoint(app, "/api/memories/collage", "POST")
            pack_fn = _route_endpoint(app, "/api/memories/event-pack", "POST")
            then_now_fn = _route_endpoint(app, "/api/people/then-now", "GET")
            export_still_fn = _route_endpoint(app, "/api/photos/{uuid}/export-still", "POST")
            list_fn = _route_endpoint(app, "/api/photos", "GET")

            scan_fn(ScanRequest(mode="demo"))
            all_items = list_fn(
                bucket="all",
                quality_tier="all",
                media_type="all",
                album="all",
                person="all",
                year="all",
                live_only=False,
                non_camera_only=False,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="roi",
                offset=0,
                limit=50,
            ).items
            first = all_items[0]

            # Undo restores previous triage state
            prev_status = first.triage_status
            triage_fn(TriageUpdateRequest(uuids=[first.uuid], status="trash"))
            undone = undo_fn()
            self.assertEqual(undone.undone_count, 1)
            self.assertEqual(
                next(i for i in list_fn(
                    bucket="all",
                    quality_tier="all",
                    media_type="all",
                    album="all",
                    person="all",
                    year="all",
                    live_only=False,
                    non_camera_only=False,
                    start_date=None,
                    end_date=None,
                    place=None,
                    triage_status="all",
                    search=None,
                    sort="roi",
                    offset=0,
                    limit=50,
                ).items if i.uuid == first.uuid).triage_status,
                prev_status,
            )

            # Cleanup rules dry run, screenshot categories, storage breakdown, duplicate videos
            rules = rules_fn()
            self.assertGreaterEqual(len(rules.rules), 3)
            ss_cats = ss_fn()
            self.assertGreaterEqual(len(ss_cats), 1)
            bd = breakdown_fn()
            self.assertGreater(bd.total_bytes, 0)
            self.assertGreaterEqual(len(bd.by_media_type), 1)
            dup_vids = dup_vid_fn()
            self.assertIsNotNone(dup_vids.clusters)

            # Status crop (9:16), collage, event pack, then-vs-now
            photo = next(i for i in all_items if i.media_type == "photo")
            crop_resp = crop_fn(photo.uuid, ratio="9:16", download=False)
            self.assertEqual(crop_resp.media_type, "image/jpeg")
            self.assertGreater(len(crop_resp.body), 500)

            from backend.models import CollageRequest, EventPackRequest, LiveStillExportRequest
            col_resp = collage_fn(CollageRequest(person="", title="Demo Best", ratio="1:1", limit=4))
            self.assertEqual(col_resp.media_type, "image/jpeg")
            self.assertGreater(len(col_resp.body), 1000)

            pack_res = pack_fn(
                EventPackRequest(person="maya", theme="Birthday", dest_dir=str(tmp_path / "packs"), limit=3)
            )
            self.assertGreaterEqual(pack_res.exported_count, 1)
            self.assertTrue((Path(pack_res.output_dir) / "00_collage.jpg").is_file())

            tn = then_now_fn(person="maya")
            self.assertIn("pair", tn)

            # Live photo still export
            live = next(i for i in all_items if i.is_live_photo)
            still_res = export_still_fn(live.uuid, LiveStillExportRequest(dest_dir=str(tmp_path / "stills")))
            self.assertTrue(Path(still_res.output_path).is_file())

    def test_upload_check_duplicates_and_commit_flow(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            app = create_app(cache_path=tmp_path / "upload.db")
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            check_fn = _route_endpoint(app, "/api/upload/check", "POST")
            commit_fn = _route_endpoint(app, "/api/upload/commit", "POST")
            list_fn = _route_endpoint(app, "/api/photos", "GET")

            scan_fn(ScanRequest(mode="demo"))
            existing_photo = next(
                i for i in list_fn(
                    bucket="all",
                    quality_tier="all",
                    media_type="photo",
                    album="all",
                    person="all",
                    year="all",
                    live_only=False,
                    non_camera_only=False,
                    start_date=None,
                    end_date=None,
                    place=None,
                    triage_status="all",
                    search=None,
                    sort="roi",
                    offset=0,
                    limit=50,
                ).items
            )

            upload_dir = tmp_path / "to_upload"
            upload_dir.mkdir()
            dup_file = upload_dir / existing_photo.filename
            dup_file.write_bytes(b"sample-bytes")
            new_file = upload_dir / "BRAND_NEW_UPLOAD.JPG"
            new_file.write_bytes(b"brand-new-image")
            txt_file = upload_dir / "ignore.txt"
            txt_file.write_text("not media")

            from backend.models import UploadCheckRequest, UploadCommitRequest, UploadFileAction

            checked = check_fn(UploadCheckRequest(folder_path=str(upload_dir)))
            self.assertEqual(checked.new_count, 1)
            self.assertEqual(checked.duplicate_count, 1)
            self.assertEqual(checked.unsupported_count, 1)
            dup_cand = next(c for c in checked.candidates if c.filename == existing_photo.filename)
            self.assertEqual(dup_cand.status, "duplicate")
            self.assertIsNotNone(dup_cand.duplicate)

            committed = commit_fn(
                UploadCommitRequest(
                    target_album="Uploaded Test",
                    actions=[
                        UploadFileAction(file_path=str(new_file), action="keep_both"),
                        UploadFileAction(
                            file_path=str(dup_file),
                            action="replace",
                            replace_uuid=dup_cand.duplicate.uuid if dup_cand.duplicate else None,
                        ),
                    ],
                )
            )
            self.assertTrue(committed.simulated)
            self.assertEqual(committed.imported_count, 2)
            self.assertEqual(committed.replaced_count, 1)
            self.assertIn("Uploaded Test", committed.message)

            # Re-checking immediately (without a full Photos rescan) flags BRAND_NEW_UPLOAD.JPG as duplicate!
            rechecked = check_fn(UploadCheckRequest(folder_path=str(upload_dir)))
            self.assertEqual(rechecked.new_count, 0)
            self.assertEqual(rechecked.duplicate_count, 2)
            brand_dup = next(c for c in rechecked.candidates if c.filename == "BRAND_NEW_UPLOAD.JPG")
            self.assertEqual(brand_dup.status, "duplicate")
            self.assertIn("Already uploaded via dev-osx-photos", brand_dup.duplicate.match_reason)

    def test_phase8_discover_backup_vault_forecast_and_zip(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            app = create_app(cache_path=tmp_path / "phase8.db")
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            otd_fn = _route_endpoint(app, "/api/memories/on-this-day", "GET")
            places_fn = _route_endpoint(app, "/api/places/summary", "GET")
            forecast_fn = _route_endpoint(app, "/api/analytics/forecast", "GET")
            vault_fn = _route_endpoint(app, "/api/vault/docs", "GET")
            vault_bak_fn = _route_endpoint(app, "/api/vault/backup", "POST")
            bak_plan_fn = _route_endpoint(app, "/api/backup/plan", "POST")
            bak_run_fn = _route_endpoint(app, "/api/backup/run", "POST")
            zip_fn = _route_endpoint(app, "/api/export/zip", "POST")

            from backend.models import BackupPlanRequest, ExportZipRequest

            scan_fn(ScanRequest(mode="demo"))
            otd = otd_fn(month_day="01-12")
            self.assertEqual(otd.month_day, "01-12")

            places = places_fn(limit=20)
            self.assertGreaterEqual(len(places.places), 1)

            fc = forecast_fn()
            self.assertGreater(fc.current_bytes, 0)
            self.assertTrue(bool(fc.next_tier_label))
            self.assertGreaterEqual(len(fc.monthly_trend), 1)

            vault = vault_fn(limit=20)
            self.assertGreaterEqual(vault.total_count, 0)
            vb = vault_bak_fn(BackupPlanRequest(dest_dir=str(tmp_path / "vault_bak")))
            self.assertTrue(vb.simulated)

            plan1 = bak_plan_fn(BackupPlanRequest(dest_dir=str(tmp_path / "ssd_bak")))
            self.assertGreater(plan1.unbacked_count, 0)
            run1 = bak_run_fn(BackupPlanRequest(dest_dir=str(tmp_path / "ssd_bak"), limit=5))
            self.assertEqual(run1.backed_up_count, 5)
            plan2 = bak_plan_fn(BackupPlanRequest(dest_dir=str(tmp_path / "ssd_bak")))
            self.assertEqual(plan2.already_backed_count, 5)
            self.assertEqual(plan2.unbacked_count, plan1.unbacked_count - 5)

            zresp = zip_fn(ExportZipRequest(person="maya", limit=4))
            self.assertEqual(zresp.media_type, "application/zip")
            self.assertGreater(len(zresp.body), 200)

    def test_phase9_flagship_features(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            app = create_app(cache_path=tmp_path / "phase9.db")
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            together_fn = _route_endpoint(app, "/api/people/together", "GET")
            sugg_fn = _route_endpoint(app, "/api/albums/suggestions", "GET")
            story_fn = _route_endpoint(app, "/api/memories/story", "POST")
            cache_stats_fn = _route_endpoint(app, "/api/cache/stats", "GET")
            cache_clear_fn = _route_endpoint(app, "/api/cache/clear", "POST")
            readiness_fn = _route_endpoint(app, "/api/delete/readiness", "POST")
            winner_fn = _route_endpoint(app, "/api/photos/super-winner", "POST")
            list_fn = _route_endpoint(app, "/api/photos", "GET")

            from backend.models import (
                CacheClearRequest,
                DeleteReadinessRequest,
                MemoryStoryRequest,
                SuperWinnerRequest,
            )

            scan_fn(ScanRequest(mode="demo"))
            tog = together_fn(persons="maya", limit=10)
            self.assertGreater(tog.total_shared, 0)

            sugg = sugg_fn()
            self.assertGreaterEqual(sugg.total_un_albumed, 0)

            story = story_fn(MemoryStoryRequest(person="maya", title="Maya Recap", limit=5))
            self.assertEqual(story.title, "Maya Recap")
            self.assertGreaterEqual(len(story.chapters), 1)

            # Seed a fake proxy cache file and verify clear reclaims it
            vid_dir = tmp_path / "videos"
            vid_dir.mkdir(parents=True, exist_ok=True)
            (vid_dir / "fake_720p.mp4").write_bytes(b"0" * 1024)
            st = cache_stats_fn()
            self.assertGreaterEqual(st.total_bytes, 1024)
            cl = cache_clear_fn(CacheClearRequest(buckets=["videos"]))
            self.assertEqual(cl.cleared_files, 1)
            self.assertEqual(cl.reclaimed_bytes, 1024)

            items = list_fn(
                bucket="all",
                quality_tier="all",
                media_type="photo",
                album="all",
                person="all",
                year="all",
                live_only=False,
                non_camera_only=False,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="roi",
                offset=0,
                limit=5,
            ).items
            ready = readiness_fn(DeleteReadinessRequest(uuids=[i.uuid for i in items]))
            self.assertGreaterEqual(ready.safe_score, 0)
            self.assertLessEqual(ready.safe_score, 100)

            win = winner_fn(SuperWinnerRequest(uuids=[i.uuid for i in items[:3]]))
            self.assertIsNotNone(win.winner_uuid)
            self.assertIn("Pick ", win.explanation)

    def test_phase10_exif_trim_and_libraries(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            app = create_app(cache_path=tmp_path / "phase10.db")
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            libs_fn = _route_endpoint(app, "/api/libraries", "GET")
            exif_check_fn = _route_endpoint(app, "/api/upload/exif-check", "POST")
            exif_fix_fn = _route_endpoint(app, "/api/upload/exif-fix", "POST")
            trim_fn = _route_endpoint(app, "/api/photos/{uuid}/trim", "POST")
            list_fn = _route_endpoint(app, "/api/photos", "GET")

            from PIL import Image
            from backend.models import ExifCheckRequest, ExifFixRequest, VideoTrimRequest

            scan_fn(ScanRequest(mode="demo"))
            libs = libs_fn()
            self.assertIsInstance(libs.libraries, list)

            img_path = tmp_path / "no_exif.jpg"
            Image.new("RGB", (64, 64), (100, 140, 200)).save(img_path, format="JPEG")
            chk = exif_check_fn(ExifCheckRequest(file_paths=[str(img_path)]))
            self.assertEqual(len(chk.files), 1)
            self.assertFalse(chk.files[0].has_exif_date)

            fixed = exif_fix_fn(ExifFixRequest(file_path=str(img_path), date_iso="2025-05-10"))
            self.assertTrue(Path(fixed.output_path).is_file())
            chk2 = exif_check_fn(ExifCheckRequest(file_paths=[fixed.output_path]))
            self.assertTrue(chk2.files[0].has_exif_date)
            self.assertIn("2025:05:10", chk2.files[0].date_original or "")

            video = list_fn(
                bucket="all",
                quality_tier="all",
                media_type="video",
                album="all",
                person="all",
                year="all",
                live_only=False,
                non_camera_only=False,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="roi",
                offset=0,
                limit=5,
            ).items[0]
            trimmed = trim_fn(video.uuid, VideoTrimRequest(start_sec=0.0, duration_sec=8.0))
            self.assertTrue(trimmed.simulated)
            self.assertTrue(Path(trimmed.output_path).is_file())

    def test_people_gallery_hide_and_face_avatar(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            app = create_app(cache_path=Path(tmp) / "people.db")
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            gallery_fn = _route_endpoint(app, "/api/people/gallery", "GET")
            vis_fn = _route_endpoint(app, "/api/people/visibility", "POST")
            alias_fn = _route_endpoint(app, "/api/people/alias", "POST")
            face_fn = _route_endpoint(app, "/api/people/face/{uuid}", "GET")

            from backend.models import PersonAliasRequest, PersonIosSyncRequest, PersonVisibilityRequest

            sync_fn = _route_endpoint(app, "/api/people/ios-sync", "POST")
            scan_fn(ScanRequest(mode="demo"))
            gal = gallery_fn(include_unknown=False)
            self.assertGreater(gal.visible_count, 0)
            target = gal.people[0]
            self.assertIsNotNone(target.sample_uuid)

            avatar = face_fn(target.sample_uuid)
            self.assertEqual(avatar.media_type, "image/jpeg")
            self.assertGreater(len(avatar.body), 500)

            alias_fn(PersonAliasRequest(name=target.name, alias="Best Friend"))
            vis_fn(PersonVisibilityRequest(name=target.name, visibility="hidden_permanent"))
            sync_fn(PersonIosSyncRequest(name=target.name, ios_synced=True))
            gal2 = gallery_fn(include_unknown=False)
            self.assertEqual(gal2.hidden_count, 1)
            self.assertEqual(gal2.ios_synced_count, 1)
            updated = next(p for p in gal2.people if p.name == target.name)
            self.assertEqual(updated.visibility, "hidden_permanent")
            self.assertTrue(updated.ios_synced)
            self.assertEqual(updated.display_name, "Best Friend")

            vis_fn(PersonVisibilityRequest(name=target.name, visibility="visible"))
            gal3 = gallery_fn(include_unknown=False)
            self.assertEqual(gal3.hidden_count, 0)
            self.assertEqual(gal3.ios_synced_count, 0)

    def test_download_media_endpoint(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            app = create_app(cache_path=Path(tmp) / "dl.db")
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            list_fn = _route_endpoint(app, "/api/photos", "GET")
            dl_fn = _route_endpoint(app, "/api/photos/{uuid}/download", "GET")

            scan_fn(ScanRequest(mode="demo"))
            photo = list_fn(
                bucket="all",
                quality_tier="all",
                media_type="photo",
                album="all",
                person="all",
                year="all",
                live_only=False,
                non_camera_only=False,
                start_date=None,
                end_date=None,
                place=None,
                triage_status="all",
                search=None,
                sort="roi",
                offset=0,
                limit=5,
            ).items[0]

            resp = dl_fn(photo.uuid, as_jpeg=False)
            self.assertEqual(resp.media_type, "image/jpeg")
            self.assertIn("attachment; filename=", resp.headers.get("content-disposition", ""))
            self.assertGreater(len(resp.body), 500)

    def test_upload_pick_dialog_files_folder_and_cancel(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            app = create_app(cache_path=Path(tmp) / "pick.db")
            pick_fn = _route_endpoint(app, "/api/upload/pick", "POST")
            from backend.models import UploadPickRequest

            # Multiple files selected
            with patch(
                "backend.photos_adapter.subprocess.run",
                return_value=subprocess.CompletedProcess(
                    ["osascript"], 0, stdout="/tmp/a.jpg\n/tmp/b.mov\n", stderr=""
                ),
            ):
                res_files = pick_fn(UploadPickRequest(mode="files"))
            self.assertFalse(res_files.cancelled)
            self.assertEqual(res_files.file_paths, ["/tmp/a.jpg", "/tmp/b.mov"])
            self.assertIsNone(res_files.folder_path)

            # Folder selected
            with patch(
                "backend.photos_adapter.subprocess.run",
                return_value=subprocess.CompletedProcess(
                    ["osascript"], 0, stdout="/tmp/TripFolder/\n", stderr=""
                ),
            ):
                res_dir = pick_fn(UploadPickRequest(mode="folder"))
            self.assertFalse(res_dir.cancelled)
            self.assertEqual(res_dir.folder_path, "/tmp/TripFolder/")

            # User cancelled (-128)
            with patch(
                "backend.photos_adapter.subprocess.run",
                return_value=subprocess.CompletedProcess(
                    ["osascript"], 1, stdout="", stderr="execution error: User canceled. (-128)"
                ),
            ):
                res_cancel = pick_fn(UploadPickRequest(mode="files"))
            self.assertTrue(res_cancel.cancelled)
            self.assertEqual(res_cancel.file_paths, [])

    def test_upload_preview_and_media_endpoints(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            app = create_app(cache_path=tmp_path / "prev.db")
            preview_fn = _route_endpoint(app, "/api/upload/preview", "GET")
            media_fn = _route_endpoint(app, "/api/upload/media", "GET")

            from PIL import Image
            img_path = tmp_path / "sample.jpg"
            Image.new("RGB", (320, 240), (40, 120, 200)).save(img_path, format="JPEG")

            prev_resp = preview_fn(path=str(img_path), max_edge=240)
            self.assertEqual(prev_resp.media_type, "image/jpeg")
            self.assertGreater(len(prev_resp.body), 300)

            media_resp = media_fn(path=str(img_path))
            self.assertEqual(media_resp.media_type, "image/jpeg")

            from fastapi import HTTPException
            bad_path = tmp_path / "secret.txt"
            bad_path.write_text("not media")
            with self.assertRaises(HTTPException) as ctx:
                preview_fn(path=str(bad_path), max_edge=240)
            self.assertEqual(ctx.exception.status_code, 400)

    def test_sqlite_wal_indexes_and_duplicate_videos_sort(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "wal.db"
            cache = LibraryCache(db_path)
            with cache._connect() as conn:
                mode = conn.execute("PRAGMA journal_mode").fetchone()[0]
                self.assertEqual(mode.lower(), "wal")
                indexes = {
                    row[1]
                    for row in conn.execute("PRAGMA index_list(photos)").fetchall()
                }
                self.assertIn("idx_photos_size", indexes)
                self.assertIn("idx_photos_live", indexes)
                self.assertIn("idx_photos_non_camera", indexes)

            app = create_app(cache_path=db_path)
            dup_fn = _route_endpoint(app, "/api/videos/duplicates", "GET")
            with patch.object(
                LibraryCache,
                "list_photos",
                return_value=([], 0),
            ) as mock_list:
                res = dup_fn()
                self.assertEqual(res.clusters, [])
                mock_list.assert_called_once_with(
                    bucket="all",
                    media_type="video",
                    sort="size",
                    limit=500,
                )

    def test_favorites_location_video_counts_and_oldest_sort(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "photos_ui.db"
            cache = LibraryCache(db_path)
            items = [
                PhotoItem(
                    uuid="U1",
                    filename="fav_place.jpg",
                    media_type="photo",
                    date_iso="2023-05-01T10:00:00+00:00",
                    size_bytes=1_000_000,
                    is_favorite=True,
                    latitude=15.49,
                    longitude=73.82,
                    place_name="Goa",
                ),
                PhotoItem(
                    uuid="U2",
                    filename="vid_plain.mov",
                    media_type="video",
                    date_iso="2025-02-01T12:00:00+00:00",
                    size_bytes=5_000_000,
                ),
            ]
            cache.replace_scan(items, source_mode="demo", library_path=None)

            summary = cache.get_summary()
            self.assertEqual(summary.favorite_count, 1)
            self.assertEqual(summary.video_count, 1)
            self.assertEqual(summary.location_count, 1)

            favs, fav_total = cache.list_photos(bucket="all", favorites_only=True)
            self.assertEqual(fav_total, 1)
            self.assertEqual(favs[0].uuid, "U1")

            located, loc_total = cache.list_photos(bucket="all", has_location_only=True)
            self.assertEqual(loc_total, 1)
            self.assertEqual(located[0].uuid, "U1")

            oldest, _ = cache.list_photos(bucket="all", sort="oldest")
            self.assertEqual([i.uuid for i in oldest], ["U1", "U2"])

    def test_phase12_utilities_smart_albums_map_impact_adjust_and_frame(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db_path = tmp_path / "phase12.db"
            app = create_app(cache_path=db_path)
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            scan_fn(ScanRequest(mode="demo"))

            summary_fn = _route_endpoint(app, "/api/summary", "GET")
            summary = summary_fn()
            self.assertGreaterEqual(summary.missing_location_count, 0)
            self.assertGreaterEqual(summary.un_albumed_count, 0)
            self.assertGreaterEqual(summary.no_people_count, 0)

            photos_fn = _route_endpoint(app, "/api/photos", "GET")
            cache_direct = LibraryCache(db_path)
            _, un_alb_total = cache_direct.list_photos(bucket="all", un_albumed_only=True)
            self.assertEqual(un_alb_total, summary.un_albumed_count)

            # Smart Albums CRUD
            create_sa = _route_endpoint(app, "/api/smart-albums", "POST")
            list_sa = _route_endpoint(app, "/api/smart-albums", "GET")
            del_sa = _route_endpoint(app, "/api/smart-albums/{album_id}", "DELETE")
            from backend.models import SmartAlbumCreateRequest, SpaceImpactRequest, AppSettingsUpdateRequest
            created = create_sa(SmartAlbumCreateRequest(name="Big Videos", filters={"media_type": "video"}))
            self.assertEqual(len(list_sa().albums), 1)
            self.assertEqual(list_sa().albums[0].name, "Big Videos")
            self.assertTrue(del_sa(created.id)["deleted"])
            self.assertEqual(len(list_sa().albums), 0)

            # Space impact simulator
            all_items, _ = cache_direct.list_photos(bucket="all", limit=10)
            impact_fn = _route_endpoint(app, "/api/delete/impact", "POST")
            impact = impact_fn(SpaceImpactRequest(uuids=[i.uuid for i in all_items[:2]]))
            self.assertEqual(impact.item_count, 2)
            self.assertGreater(impact.bytes_freed, 0)
            self.assertIn("frees", impact.summary_text)

            # World Map clusters
            map_fn = _route_endpoint(app, "/api/places/map", "GET")
            map_res = map_fn(limit=50)
            self.assertIsInstance(map_res.pins, list)

            # Persistent UI prefs
            update_settings = _route_endpoint(app, "/api/settings", "POST")
            updated_s = update_settings(AppSettingsUpdateRequest(view_mode="compact", default_sort="oldest", show_info_panel=False))
            self.assertEqual(updated_s.view_mode, "compact")
            self.assertEqual(updated_s.default_sort, "oldest")
            self.assertFalse(updated_s.show_info_panel)

            # Non-destructive photo adjust + video frame preview
            photo_item = next(i for i in all_items if i.media_type == "photo")
            vid_items, _ = cache_direct.list_photos(bucket="all", media_type="video", limit=5)
            video_item = vid_items[0] if vid_items else None
            _ = photos_fn
            from backend.photos_adapter import adjust_photo_copy
            from backend.video_rescue import save_video_frame_jpeg
            out_adj, adj_w, adj_h, adj_msg = adjust_photo_copy(
                photo_item, source_mode="demo", action="rotate_right", dest_dir=tmp_path / "adj"
            )
            self.assertTrue(Path(out_adj).is_file())
            self.assertGreater(adj_w, 0)
            self.assertGreater(adj_h, 0)
            self.assertIn("Rotated", adj_msg)

            if video_item is not None:
                frame_fn = _route_endpoint(app, "/api/photos/{uuid}/frame", "GET")
                frame_resp = frame_fn(video_item.uuid, timestamp_sec=2.0)
                self.assertEqual(frame_resp.media_type, "image/jpeg")
                self.assertGreater(len(frame_resp.body), 200)
                out_frame, _, _ = save_video_frame_jpeg(
                    video_item, source_mode="demo", timestamp_sec=2.0, dest_dir=tmp_path / "frames"
                )
                self.assertTrue(Path(out_frame).is_file())

    def test_phase13_notes_easy_wins_trash_review_birthdays_and_clean_share(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "phase13.db"
            app = create_app(cache_path=db_path)
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            scan_fn(ScanRequest(mode="demo"))

            cache_direct = LibraryCache(db_path)
            items, _ = cache_direct.list_photos(bucket="all", limit=5)
            target = items[0]

            # Save personal note & verify it is searchable and survives re-scan
            from backend.models import PersonBirthdayRequest, PhotoNoteRequest
            note_fn = _route_endpoint(app, "/api/photos/{uuid}/note", "POST")
            saved = note_fn(target.uuid, PhotoNoteRequest(note="Goa villa wifi secret"))
            self.assertEqual(saved.note, "Goa villa wifi secret")

            found, total = cache_direct.list_photos(bucket="all", search="wifi secret")
            self.assertEqual(total, 1)
            self.assertEqual(found[0].uuid, target.uuid)
            self.assertEqual(found[0].user_note, "Goa villa wifi secret")

            scan_fn(ScanRequest(mode="demo"))
            reloaded = cache_direct.get_photo(target.uuid)
            self.assertIsNotNone(reloaded)
            self.assertEqual(reloaded.user_note, "Goa villa wifi secret")

            # Easy Wins & Library Health Score
            wins_fn = _route_endpoint(app, "/api/easy-wins", "GET")
            wins = wins_fn()
            self.assertGreaterEqual(wins.health_score, 15)
            self.assertLessEqual(wins.health_score, 100)
            self.assertGreater(len(wins.wins), 0)

            # Trash Review
            cache_direct.update_triage([target.uuid], "trash")
            review_fn = _route_endpoint(app, "/api/trash/review", "GET")
            review = review_fn()
            self.assertEqual(len(review.items), 1)
            self.assertEqual(review.items[0].uuid, target.uuid)
            self.assertEqual(review.total_bytes, target.size_bytes)

            # Birthdays CRUD
            bday_save = _route_endpoint(app, "/api/people/birthday", "POST")
            bday_list = _route_endpoint(app, "/api/people/birthdays", "GET")
            bday_del = _route_endpoint(app, "/api/people/birthday/{name}", "DELETE")
            saved_b = bday_save(PersonBirthdayRequest(name="Maya", month=12, day=28))
            self.assertEqual(saved_b.name, "Maya")
            self.assertGreaterEqual(saved_b.days_until, 0)
            self.assertEqual(len(bday_list().birthdays), 1)
            self.assertTrue(bday_del("Maya")["deleted"])

            # Privacy-clean share JPEG
            photo_item = next(i for i in items if i.media_type == "photo")
            share_fn = _route_endpoint(app, "/api/photos/{uuid}/share-clean", "GET")
            resp = share_fn(photo_item.uuid, max_edge=800)
            self.assertEqual(resp.media_type, "image/jpeg")
            self.assertGreater(len(resp.body), 200)

    def test_album_suggestions_preview_dismiss_and_create(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "sugg.db"
            app = create_app(cache_path=db_path)
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            scan_fn(ScanRequest(mode="demo"))

            sugg_fn = _route_endpoint(app, "/api/albums/suggestions", "GET")
            create_fn = _route_endpoint(app, "/api/albums/suggestions/create", "POST")
            dismiss_fn = _route_endpoint(app, "/api/albums/suggestions/dismiss", "POST")
            reset_fn = _route_endpoint(app, "/api/albums/suggestions/reset-dismissed", "POST")

            res = sugg_fn(include_dismissed=False)
            self.assertGreater(len(res.suggestions), 0)
            first = res.suggestions[0]
            self.assertTrue(first.category in {"trip", "event", "people", "situation", "favorites", "docs"})
            self.assertTrue(len(first.sample_uuids) > 0)

            from backend.models import CreateSuggestedAlbumRequest, DismissSuggestionRequest
            dismiss_fn(DismissSuggestionRequest(suggestion_id=first.suggestion_id))
            res_after = sugg_fn(include_dismissed=False)
            self.assertEqual(res_after.dismissed_count, 1)
            self.assertFalse(any(s.suggestion_id == first.suggestion_id for s in res_after.suggestions))

            reset_fn()
            res_restored = sugg_fn(include_dismissed=False)
            self.assertEqual(res_restored.dismissed_count, 0)

            created = create_fn(
                CreateSuggestedAlbumRequest(
                    suggestion_id=first.suggestion_id,
                    album_name="Custom Approved Album",
                    uuids=first.uuids[:2],
                )
            )
            self.assertTrue(created.simulated)
            self.assertEqual(created.album_name, "Custom Approved Album")
            self.assertEqual(created.added_count, len(first.uuids[:2]))

    def test_phase15_nextgen_photo_os(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            db_path = tmp_path / "phase15.db"
            app = create_app(cache_path=db_path)
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            scan_fn(ScanRequest(mode="demo"))
            cache_direct = LibraryCache(db_path)
            items, _ = cache_direct.list_photos(bucket="all", limit=10)

            from backend.phase15 import (
                AskOnePhotoRequest,
                BackupDriftRequest,
                CloudBackupRequest,
                CustomRuleCreateRequest,
                FamilyPackRequest,
                QuarantineActionRequest,
                ReelExportRequest,
                ask_about_one_photo,
                compute_year_wrapped,
                detect_backup_drift,
                discover_cloud_backup_targets,
                export_family_pack,
                export_memories_reel,
                extract_receipt_expenses,
                find_exact_duplicates,
                plan_cloud_backup,
                redact_sensitive_photo_copy,
                render_wrapped_card_png,
                run_cloud_backup,
                search_by_mood,
            )

            # Wrapped + PNG card
            wrapped = compute_year_wrapped(cache_direct, "2025")
            png = render_wrapped_card_png(wrapped)
            self.assertGreater(len(png), 500)

            # Quarantine add/list/release
            q_add = _route_endpoint(app, "/api/quarantine/add", "POST")
            q_rel = _route_endpoint(app, "/api/quarantine/release", "POST")
            q_res = q_add(QuarantineActionRequest(uuids=[items[0].uuid], days=14, reason="Unsure"))
            self.assertEqual(len(q_res.items), 1)
            q_after = q_rel(QuarantineActionRequest(uuids=[items[0].uuid]))
            self.assertEqual(len(q_after.items), 0)

            # Custom cleanup rules
            cr_create = _route_endpoint(app, "/api/cleanup/custom-rules", "POST")
            cr_run = _route_endpoint(app, "/api/cleanup/custom-rules/{rule_id}/run", "POST")
            cr_del = _route_endpoint(app, "/api/cleanup/custom-rules/{rule_id}", "DELETE")
            rule = cr_create(CustomRuleCreateRequest(name="Big Media", conditions={"min_mb": 1, "exclude_favorites": False}))
            run_res = cr_run(rule.id)
            self.assertGreaterEqual(run_res.matched_count, 0)
            self.assertTrue(cr_del(rule.id)["deleted"])

            # Receipt expenses
            cache_direct.update_ai_metadata(
                items[0].uuid,
                ocr_text="Blue Bottle Coffee\nTotal: $14.50\nThank you!",
                doc_category="receipt",
                ai_verdict="keep",
                ai_reason="Receipt",
                ai_model="vision",
            )
            exp = extract_receipt_expenses(cache_direct)
            self.assertEqual(exp.receipt_count, 1)
            self.assertAlmostEqual(exp.total_amount, 14.5, places=2)

            # Redact copy
            photo = next(i for i in items if i.media_type == "photo")
            red = redact_sensitive_photo_copy(photo, source_mode="demo", dest_dir=tmp_path / "red")
            self.assertTrue(Path(red.output_path).is_file())

            # Exact duplicates & Ask One Photo & Mood search
            dups = find_exact_duplicates(cache_direct)
            self.assertIsInstance(dups.groups, list)
            ans = ask_about_one_photo(photo, "What is the quality and size?")
            self.assertTrue(len(ans.answer) > 5)
            mood = search_by_mood(cache_direct, "warm_sunset")
            self.assertEqual(mood.mood, "warm_sunset")

            # Family pack zero-duplicate incremental share
            pack1 = export_family_pack(cache_direct, FamilyPackRequest(recipient="Mom", limit=3), dest_override=tmp_path / "fam")
            self.assertGreater(pack1.exported_count, 0)
            pack2 = export_family_pack(cache_direct, FamilyPackRequest(recipient="Mom", limit=3), dest_override=tmp_path / "fam")
            self.assertEqual(pack2.exported_count, 0)
            self.assertGreater(pack2.skipped_already_shared, 0)

            # Cloud backup targets, plan, run & drift
            targets = discover_cloud_backup_targets()
            self.assertGreaterEqual(len(targets.targets), 1)
            cb_dir = tmp_path / "cloud"
            plan = plan_cloud_backup(cache_direct, CloudBackupRequest(target_dir=str(cb_dir), limit=2))
            self.assertGreater(plan.pending_count, 0)
            run_cb = run_cloud_backup(cache_direct, CloudBackupRequest(target_dir=str(cb_dir), limit=2))
            self.assertEqual(run_cb.copied_count, 2)
            self.assertTrue(Path(run_cb.manifest_path).is_file())
            drift = detect_backup_drift(cache_direct, str(cb_dir))
            self.assertTrue(drift.exists)

            # Memories reel preview fallback
            reel = export_memories_reel(cache_direct, ReelExportRequest(title="DemoReel", limit=4), dest_override=tmp_path / "reel")
            self.assertTrue(Path(reel.output_path).is_file())

            # Auto-organize plan endpoint
            ao_fn = _route_endpoint(app, "/api/organize/auto-plan", "POST")
            ao = ao_fn()
            self.assertGreaterEqual(ao.proposed_albums, 1)

    def test_video_shrink_estimate_and_async_replace_demo(self) -> None:
        import time

        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "shrink.db"
            app = create_app(cache_path=db_path)
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            scan_fn(ScanRequest(mode="demo"))
            cache_direct = LibraryCache(db_path)
            vids, _ = cache_direct.list_photos(bucket="all", media_type="video", limit=5)
            self.assertGreater(len(vids), 0)
            vid = vids[0]

            est_fn = _route_endpoint(app, "/api/photos/{uuid}/shrink-estimate", "GET")
            start_fn = _route_endpoint(app, "/api/photos/{uuid}/shrink-replace", "POST")
            status_fn = _route_endpoint(app, "/api/photos/{uuid}/shrink-status", "GET")

            est = est_fn(vid.uuid, preset="balanced")
            self.assertEqual(est.engine, "demo")
            self.assertLess(est.estimated_max_bytes, est.original_bytes)

            from backend.video_shrink import ShrinkReplaceRequest
            job = start_fn(vid.uuid, ShrinkReplaceRequest(preset="balanced", replace_original=True))
            self.assertIn(job.state, {"queued", "downloading", "compressing", "replacing", "done"})

            final = job
            for _ in range(30):
                time.sleep(0.1)
                final = status_fn(vid.uuid)
                if final.state in {"done", "error"}:
                    break
            self.assertEqual(final.state, "done")
            self.assertTrue(final.simulated)
            self.assertGreater(final.saved_bytes, 0)
            self.assertGreater(final.savings_percent, 50.0)

    def test_phase17_storage_rescue_suite_and_verify(self) -> None:
        import time
        from backend.storage_rescue import (
            BatchShrinkStartRequest,
            SingleReplaceRequest,
            TierRescueRequest,
            TrimReplaceRequest,
        )
        from backend.video_shrink import ShrinkConfirmRequest, ShrinkReplaceRequest

        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "phase17.db"
            app = create_app(cache_path=db_path)
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            scan_fn(ScanRequest(mode="demo"))
            cache_direct = LibraryCache(db_path)

            # Inject a PNG screenshot, a screen recording, and ensure a Live Photo exists
            extra = [
                PhotoItem(
                    uuid="DEMO-PNG-1",
                    filename="Screen_Shot_Heavy.png",
                    media_type="photo",
                    date_iso="2024-06-01T10:00:00+00:00",
                    size_bytes=12_000_000,
                ),
                PhotoItem(
                    uuid="DEMO-SCR-1",
                    filename="ScreenRecording_Old.mov",
                    media_type="video",
                    date_iso="2024-01-10T10:00:00+00:00",
                    size_bytes=420_000_000,
                ),
                PhotoItem(
                    uuid="DEMO-LIVE-1",
                    filename="IMG_LIVE_HEAVY.HEIC",
                    media_type="photo",
                    date_iso="2025-02-01T10:00:00+00:00",
                    size_bytes=4_500_000,
                    is_live_photo=True,
                    live_video_bytes=6_500_000,
                ),
            ]
            cache_direct.replace_scan(
                cache_direct.list_photos(bucket="all", limit=200)[0] + extra,
                source_mode="demo",
                library_path=None,
            )

            # 1. Verify-before-replace & Before/After compare frames
            start_fn = _route_endpoint(app, "/api/photos/{uuid}/shrink-replace", "POST")
            status_fn = _route_endpoint(app, "/api/photos/{uuid}/shrink-status", "GET")
            cmp_fn = _route_endpoint(app, "/api/photos/{uuid}/shrink-compare", "GET")
            frame_fn = _route_endpoint(app, "/api/photos/{uuid}/shrink-compare-frame", "GET")
            confirm_fn = _route_endpoint(app, "/api/photos/{uuid}/shrink-confirm-replace", "POST")

            start_fn(
                "DEMO-SCR-1",
                ShrinkReplaceRequest(preset="balanced", replace_original=True, verify_before_replace=True),
            )
            st = status_fn("DEMO-SCR-1")
            for _ in range(30):
                if st.state == "awaiting_verify":
                    break
                time.sleep(0.05)
                st = status_fn("DEMO-SCR-1")
            self.assertEqual(st.state, "awaiting_verify")
            cmp_info = cmp_fn("DEMO-SCR-1")
            self.assertTrue(cmp_info.ready)
            before_jpg = frame_fn("DEMO-SCR-1", side="before", timestamp_sec=1.0)
            after_jpg = frame_fn("DEMO-SCR-1", side="after", timestamp_sec=1.0)
            self.assertEqual(before_jpg.media_type, "image/jpeg")
            self.assertEqual(after_jpg.media_type, "image/jpeg")
            self.assertGreater(len(before_jpg.body), 500)
            confirmed = confirm_fn("DEMO-SCR-1", ShrinkConfirmRequest(replace_original=True))
            self.assertEqual(confirmed.state, "done")

            # 2. Top videos queue & Batch Shrink
            top_fn = _route_endpoint(app, "/api/shrink/top-videos", "GET")
            top = top_fn(min_mb=0.0, limit=5)
            self.assertGreater(top.count, 0)

            b_start = _route_endpoint(app, "/api/shrink/batch/start", "POST")
            b_status = _route_endpoint(app, "/api/shrink/batch/status", "GET")
            b_start(BatchShrinkStartRequest(uuids=[top.items[0].uuid], preset="max_savings", replace_original=True))
            bst = b_status()
            for _ in range(40):
                if not bst.running:
                    break
                time.sleep(0.1)
                bst = b_status()
            self.assertFalse(bst.running)
            self.assertEqual(bst.succeeded, 1)
            self.assertGreater(bst.total_saved_bytes, 0)

            # 3. Screen recordings queue
            scr_fn = _route_endpoint(app, "/api/videos/screen-recordings", "GET")
            scr = scr_fn(min_age_days=90, limit=10)
            self.assertGreaterEqual(scr.count, 1)

            # 4. Live Photo -> Still candidate & replace (demo)
            live_list_fn = _route_endpoint(app, "/api/live-photos/shrink-candidates", "GET")
            live_rep_fn = _route_endpoint(app, "/api/photos/{uuid}/live-to-still-replace", "POST")
            lc = live_list_fn(limit=10)
            self.assertGreaterEqual(lc.count, 1)
            lr = live_rep_fn("DEMO-LIVE-1", SingleReplaceRequest(replace_original=True))
            self.assertTrue(lr.simulated)
            self.assertGreater(lr.saved_bytes, 0)

            # 5. Heavy PNG/RAW -> HEIC candidate & replace (demo)
            raw_list_fn = _route_endpoint(app, "/api/photos/heavy-uncompressed", "GET")
            raw_rep_fn = _route_endpoint(app, "/api/photos/{uuid}/convert-heic-replace", "POST")
            rc = raw_list_fn(min_mb=1.0, limit=10)
            self.assertGreaterEqual(rc.count, 1)
            rr = raw_rep_fn("DEMO-PNG-1", SingleReplaceRequest(replace_original=True, quality=85))
            self.assertTrue(rr.simulated)
            self.assertGreater(rr.savings_percent, 50.0)

            # 6. Auto-trim dead intro/outro detect & replace (demo)
            det_fn = _route_endpoint(app, "/api/photos/{uuid}/detect-dead-segments", "POST")
            trim_rep_fn = _route_endpoint(app, "/api/photos/{uuid}/trim-replace", "POST")
            det = det_fn("DEMO-SCR-1")
            self.assertTrue(det.has_dead_segments)
            tr = trim_rep_fn(
                "DEMO-SCR-1",
                TrimReplaceRequest(start_sec=det.suggested_start_sec, end_sec=det.suggested_end_sec, replace_original=True),
            )
            self.assertTrue(tr.simulated)
            self.assertGreater(tr.saved_bytes, 0)

            # 7. Smart iCloud Tier Rescue Plan
            plan_fn = _route_endpoint(app, "/api/rescue/tier-plan", "POST")
            plan = plan_fn(TierRescueRequest(target_gb=1.0, include_duplicates=True))
            self.assertGreaterEqual(len(plan.steps), 4)
            self.assertGreater(plan.projected_savings_bytes, 0)
            self.assertIn("zero-regret", plan.summary_text)

    def test_video_shrink_preserves_original_timestamp_flags(self) -> None:
        from datetime import datetime, timezone
        from backend.video_shrink import (
            _apply_file_timestamps,
            _compress_with_avconvert,
            _compress_with_ffmpeg,
        )

        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "orig.mov"
            out = Path(tmp) / "out.mov"
            src.write_bytes(b"orig")
            out.write_bytes(b"out")

            target_dt = datetime(2024, 6, 15, 14, 30, 0, tzinfo=timezone.utc)
            _apply_file_timestamps(out, target_dt)
            self.assertAlmostEqual(out.stat().st_mtime, target_dt.timestamp(), delta=2.0)

            captured_av: list[list[str]] = []

            def fake_run(cmd, **_kw):
                captured_av.append(cmd)
                return subprocess.CompletedProcess(cmd, 0, "", "")

            with (
                patch("backend.video_shrink.shutil.which", return_value="/usr/bin/avconvert"),
                patch("backend.video_shrink.subprocess.run", side_effect=fake_run),
            ):
                _compress_with_avconvert(src, out, "balanced")
            self.assertIn("--disableMetadataFilter", captured_av[0])

            captured_ff: list[list[str]] = []

            def fake_run_ff(cmd, **_kw):
                captured_ff.append(cmd)
                return subprocess.CompletedProcess(cmd, 0, "", "")

            with (
                patch("backend.video_shrink.shutil.which", return_value="/usr/local/bin/ffmpeg"),
                patch("backend.video_shrink.subprocess.run", side_effect=fake_run_ff),
            ):
                _compress_with_ffmpeg(src, out, "balanced", creation_dt=target_dt)
            self.assertIn("creation_time=2024-06-15T14:30:00.000000Z", captured_ff[0])
            self.assertIn("+faststart+use_metadata_tags", captured_ff[0])

    def test_phase18_metadata_trust_history_whatsapp_and_timezone(self) -> None:
        from backend.metadata_trust import (
            BatchDateFixItem,
            BatchDateFixRequest,
            SetAssetDateRequest,
            ShiftTimezoneRequest,
            record_shrink_history,
        )

        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "phase18.db"
            app = create_app(cache_path=db_path)
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            scan_fn(ScanRequest(mode="demo"))
            cache_direct = LibraryCache(db_path)

            items, _ = cache_direct.list_photos(bucket="all", limit=200)
            items.extend([
                PhotoItem(
                    uuid="DEMO-WA-1",
                    filename="VID-20230308-WA0004.mp4",
                    media_type="video",
                    date_iso="2026-12-28T10:00:00+00:00",
                    size_bytes=50_000_000,
                ),
                PhotoItem(
                    uuid="DEMO-TZ-1",
                    filename="IMG_20250510_183000.jpg",
                    media_type="photo",
                    date_iso="2025-05-10T13:00:00+00:00",
                    size_bytes=3_000_000,
                ),
            ])
            cache_direct.replace_scan(items, source_mode="demo", library_path=None)

            # 1. Shrink history log
            record_shrink_history(
                cache_direct,
                original_uuid="DEMO-WA-1",
                new_uuid="DEMO-WA-1-NEW",
                filename="VID-20230308-WA0004.mp4",
                operation="video_shrink",
                original_bytes=50_000_000,
                new_bytes=10_000_000,
                date_preserved=True,
                gps_preserved=True,
                albums_restored=["Trip"],
                simulated=True,
            )
            hist_fn = _route_endpoint(app, "/api/shrink/history", "GET")
            hist = hist_fn(limit=20)
            self.assertEqual(hist.count, 1)
            self.assertEqual(hist.total_saved_bytes, 40_000_000)
            self.assertTrue(hist.entries[0].date_preserved)

            # 2. WhatsApp filename date rescue
            wa_fn = _route_endpoint(app, "/api/metadata/whatsapp-date-candidates", "GET")
            wa = wa_fn(limit=50)
            wa_uuids = {x.uuid for x in wa.items}
            self.assertIn("DEMO-WA-1", wa_uuids)
            wa_entry = next(x for x in wa.items if x.uuid == "DEMO-WA-1")

            fix_fn = _route_endpoint(app, "/api/metadata/fix-dates-batch", "POST")
            fixed = fix_fn(BatchDateFixRequest(items=[BatchDateFixItem(uuid="DEMO-WA-1", suggested_date_iso=wa_entry.suggested_date_iso)]))
            self.assertEqual(fixed.updated_count, 1)
            updated_wa = cache_direct.get_photo("DEMO-WA-1")
            self.assertTrue(updated_wa is not None and updated_wa.date_iso.startswith("2023-03-08"))

            # 3. Single set-date endpoint
            set_date_fn = _route_endpoint(app, "/api/photos/{uuid}/set-date", "POST")
            sr = set_date_fn("DEMO-WA-1", SetAssetDateRequest(date_iso="2023-03-08T14:22:00+00:00"))
            self.assertTrue(sr.simulated)
            self.assertIn("2023-03-08", sr.applied_date_iso)

            # 4. Timezone drift detect & shift
            tz_fn = _route_endpoint(app, "/api/metadata/timezone-drift", "GET")
            tz = tz_fn(limit=50)
            self.assertIsInstance(tz.items, list)
            shift_fn = _route_endpoint(app, "/api/metadata/shift-timezone", "POST")
            shifted = shift_fn(ShiftTimezoneRequest(uuids=["DEMO-TZ-1"], offset_hours=5.5))
            self.assertEqual(shifted.updated_count, 1)

    def test_one_eye_closed_relative_metrics_and_indexer_skips_neutral(self) -> None:
        from backend.nl_search import natural_language_search

        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "one_eye.db"
            cache = LibraryCache(db_path)
            items = [
                PhotoItem(
                    uuid="EYE-1",
                    filename="wide_wink.jpg",
                    media_type="photo",
                    date_iso="2025-01-10T10:00:00+00:00",
                    size_bytes=2_000_000,
                    has_local_preview=True,
                    face_metrics={
                        "eye_asymmetry": 0.14,
                        "min_eye_ratio": 0.22,
                        "min_eye_rel_ratio": 0.61,
                    },
                ),
                PhotoItem(
                    uuid="EYE-NEUTRAL",
                    filename="already_scanned_neutral.jpg",
                    media_type="photo",
                    date_iso="2025-01-11T10:00:00+00:00",
                    size_bytes=2_000_000,
                    has_local_preview=True,
                    visual_tags=[],
                    face_metrics={"mean_luma": 150.0},
                ),
                PhotoItem(
                    uuid="EYE-UNSCANNED",
                    filename="never_scanned.jpg",
                    media_type="photo",
                    date_iso="2025-01-12T10:00:00+00:00",
                    size_bytes=2_000_000,
                    has_local_preview=True,
                    visual_tags=[],
                    face_metrics={},
                ),
            ]
            cache.replace_scan(items, source_mode="demo", library_path=None)

            # Neutral photo with face_metrics is counted as indexed and skipped by list_index_candidates
            cands = cache.list_index_candidates(only_unindexed=True, limit=10)
            self.assertEqual([c.uuid for c in cands], ["EYE-UNSCANNED"])
            stats = cache.get_visual_stats()
            self.assertEqual(stats.indexed_photos, 2)

            # Relative eye asymmetry matches wide_wink.jpg even with min_eye_ratio=0.22
            res = natural_language_search(cache, "one eye closed", limit=20)
            self.assertEqual([i.uuid for i in res.items], ["EYE-1"])

    def test_outfit_color_detection_person_search_and_lmstudio_provider(self) -> None:
        import io
        from PIL import Image
        from backend.ai_analyzer import (
            _classify_rgb_outfit_color,
            detect_torso_outfit_colors,
            probe_lmstudio,
        )
        from backend.nl_search import natural_language_search

        self.assertEqual(_classify_rgb_outfit_color(240, 120, 15), "orange")
        self.assertEqual(_classify_rgb_outfit_color(20, 80, 220), "blue")
        self.assertEqual(_classify_rgb_outfit_color(15, 15, 15), "black")
        self.assertEqual(_classify_rgb_outfit_color(248, 248, 248), "white")

        # Synthetic image: neutral background, bright orange shirt in lower half
        img = Image.new("RGB", (200, 300), (240, 240, 240))
        for y in range(110, 280):
            for x in range(40, 160):
                img.putpixel((x, y), (245, 115, 10))
        buf = io.BytesIO()
        img.save(buf, format="JPEG")
        # Face box in Vision bottom-left coords: top-ish centered (x=0.35, y=0.65, w=0.30, h=0.20)
        tags = detect_torso_outfit_colors(buf.getvalue(), [(0.35, 0.65, 0.30, 0.20)])
        self.assertIn("outfit_orange", tags)

        with tempfile.TemporaryDirectory() as tmp:
            cache = LibraryCache(Path(tmp) / "outfit.db")
            items = [
                PhotoItem(
                    uuid="O1",
                    filename="anjali_orange.jpg",
                    media_type="photo",
                    date_iso="2025-04-10T10:00:00+00:00",
                    size_bytes=2_000_000,
                    persons=["Anjali"],
                    visual_tags=["outfit_orange"],
                ),
                PhotoItem(
                    uuid="O2",
                    filename="kartik_blue.jpg",
                    media_type="photo",
                    date_iso="2025-04-10T10:00:00+00:00",
                    size_bytes=2_000_000,
                    persons=["Kartik"],
                    visual_tags=["outfit_blue"],
                ),
            ]
            cache.replace_scan(items, source_mode="demo", library_path=None)

            r_orange = natural_language_search(cache, "orange t shirt", limit=10)
            self.assertEqual([i.uuid for i in r_orange.items], ["O1"])

            r_combo = natural_language_search(cache, "anjali orange shirt", limit=10)
            self.assertEqual([i.uuid for i in r_combo.items], ["O1"])

            r_mismatch = natural_language_search(cache, "kartik orange shirt", limit=10)
            self.assertEqual(r_mismatch.items, [])

        class _FakeResp:
            def __enter__(self):
                return self

            def __exit__(self, *_a):
                return False

            def read(self):
                return b'{"data":[{"id":"google/gemma-4-e4b"},{"id":"text-embedding-nomic-embed-text-v1.5"}]}'

        with patch("backend.ai_analyzer.urllib.request.urlopen", return_value=_FakeResp()):
            ok, models = probe_lmstudio("http://127.0.0.1:1234")
        self.assertTrue(ok)
        self.assertEqual(models, ["google/gemma-4-e4b"])

    def test_in_app_person_naming_tagging_renaming_and_rescan_persistence(self) -> None:
        from fastapi import HTTPException
        from backend.models import (
            RenamePersonRequest,
            TagPersonBatchRequest,
            TagPersonRequest,
            UntagPersonRequest,
        )
        from backend.nl_search import natural_language_search

        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "naming.db"
            app = create_app(cache_path=db_path)
            cache = LibraryCache(db_path)
            items = [
                PhotoItem(
                    uuid="N1",
                    filename="p1.jpg",
                    media_type="photo",
                    date_iso="2025-05-01T10:00:00+00:00",
                    size_bytes=1_000_000,
                    persons=["_UNKNOWN_"],
                    visual_tags=["outfit_orange"],
                ),
                PhotoItem(
                    uuid="N2",
                    filename="p2.jpg",
                    media_type="photo",
                    date_iso="2025-05-02T10:00:00+00:00",
                    size_bytes=1_200_000,
                    persons=["_UNKNOWN_"],
                ),
                PhotoItem(
                    uuid="N3",
                    filename="p3.jpg",
                    media_type="photo",
                    date_iso="2025-05-03T10:00:00+00:00",
                    size_bytes=1_300_000,
                    persons=[],
                ),
            ]
            cache.replace_scan(items, source_mode="demo", library_path=None)

            tag_fn = _route_endpoint(app, "/api/photos/{uuid}/tag-person", "POST")
            untag_fn = _route_endpoint(app, "/api/photos/{uuid}/untag-person", "POST")
            batch_fn = _route_endpoint(app, "/api/photos/tag-person-batch", "POST")
            rename_fn = _route_endpoint(app, "/api/people/rename", "POST")
            facets_fn = _route_endpoint(app, "/api/facets", "GET")

            # Single photo tag replaces _UNKNOWN_ and unlocks <Person> + <Color> search
            res1 = tag_fn("N1", TagPersonRequest(name="Anjali", replace_unknown=True))
            self.assertEqual(res1.persons, ["Anjali"])
            combo = natural_language_search(cache, "anjali orange shirt", limit=10)
            self.assertEqual([i.uuid for i in combo.items], ["N1"])

            # Batch tag across multiple items
            res_batch = batch_fn(TagPersonBatchRequest(uuids=["N2", "N3"], name="Anjali", replace_unknown=True))
            self.assertEqual(res_batch.updated_count, 2)
            self.assertEqual(cache.get_photo("N2").persons, ["Anjali"])
            self.assertEqual(cache.get_photo("N3").persons, ["Anjali"])

            # Untag removes from single photo
            res_untag = untag_fn("N3", UntagPersonRequest(name="Anjali"))
            self.assertEqual(res_untag.persons, [])

            # Cannot bulk-rename _UNKNOWN_
            with self.assertRaises(HTTPException) as ctx:
                rename_fn(RenamePersonRequest(old_name="_UNKNOWN_", new_name="Everyone"))
            self.assertEqual(ctx.exception.status_code, 400)

            # Rename person everywhere & persist across re-scan!
            res_rename = rename_fn(RenamePersonRequest(old_name="Anjali", new_name="Anjali Akka"))
            self.assertEqual(res_rename.updated_count, 2)
            facets = facets_fn()
            self.assertEqual([p.name for p in facets.persons], ["Anjali Akka"])

            # Re-scan original read-only Photos items: user naming MUST survive!
            cache.replace_scan(items, source_mode="demo", library_path=None)
            self.assertEqual(cache.get_photo("N1").persons, ["Anjali Akka"])
            self.assertEqual(cache.get_photo("N2").persons, ["Anjali Akka"])
            self.assertEqual(cache.get_photo("N3").persons, [])

    def test_album_serial_chronological_order_and_suggestions_order(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache = LibraryCache(Path(tmp) / "serial.db")
            items = [
                PhotoItem(
                    uuid="S3",
                    filename="IMG_0003.JPG",
                    media_type="photo",
                    date_iso="2025-06-01T10:00:00+00:00",
                    size_bytes=9_000_000,
                    albums=["Trip"],
                    is_favorite=True,
                ),
                PhotoItem(
                    uuid="S1",
                    filename="IMG_0001.JPG",
                    media_type="photo",
                    date_iso="2025-06-01T10:00:00+00:00",
                    size_bytes=1_000_000,
                    albums=["Trip"],
                ),
                PhotoItem(
                    uuid="S2",
                    filename="IMG_0002.JPG",
                    media_type="photo",
                    date_iso="2025-06-01T10:00:00+00:00",
                    size_bytes=5_000_000,
                    albums=["Trip"],
                ),
                PhotoItem(
                    uuid="O2",
                    filename="DAY_0002.JPG",
                    media_type="photo",
                    date_iso="2025-06-02T12:00:00+00:00",
                    size_bytes=2_000_000,
                    is_favorite=True,
                    place_name="Goa",
                ),
                PhotoItem(
                    uuid="O1",
                    filename="DAY_0001.JPG",
                    media_type="photo",
                    date_iso="2025-06-02T09:00:00+00:00",
                    size_bytes=1_000_000,
                    place_name="Goa",
                ),
            ]
            cache.replace_scan(items, source_mode="demo", library_path=None)

            oldest, _ = cache.list_photos(album="Trip", sort="oldest", limit=10)
            self.assertEqual([i.filename for i in oldest], ["IMG_0001.JPG", "IMG_0002.JPG", "IMG_0003.JPG"])

            newest, _ = cache.list_photos(album="Trip", sort="newest", limit=10)
            self.assertEqual([i.filename for i in newest], ["IMG_0003.JPG", "IMG_0002.JPG", "IMG_0001.JPG"])

            sugs = cache.suggest_albums_for_orphans().suggestions
            goa = next(s for s in sugs if "Goa" in s.title)
            self.assertEqual(goa.uuids, ["O1", "O2"])

    def test_nl_search_notes_dates_and_broad_fallback(self) -> None:
        from backend.nl_search import natural_language_search

        with tempfile.TemporaryDirectory() as tmp:
            cache = LibraryCache(Path(tmp) / "nl_broad.db")
            items = [
                PhotoItem(
                    uuid="B1",
                    filename="PIC_101.JPG",
                    media_type="photo",
                    date_iso="2025-08-15T10:00:00+00:00",
                    size_bytes=2_000_000,
                    place_name="Mysuru",
                ),
            ]
            cache.replace_scan(items, source_mode="demo", library_path=None)
            cache.set_photo_note("B1", "Independence day parade")

            # Matches user_note
            r_note = natural_language_search(cache, "parade", limit=10)
            self.assertEqual([i.uuid for i in r_note.items], ["B1"])

            # Broad multi-word fallback still surfaces matching results instead of empty
            r_broad = natural_language_search(cache, "mysuru nonexistentword", limit=10)
            self.assertEqual([i.uuid for i in r_broad.items], ["B1"])
            self.assertIn("broad_match:any_term", r_broad.interpreted_filters)

    def test_background_jobs_endpoint(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            app = create_app(cache_path=Path(tmp) / "jobs.db")
            jobs_fn = _route_endpoint(app, "/api/jobs", "GET")
            snap = jobs_fn()
            self.assertEqual(snap["running_count"], 0)
            self.assertIn("visual_indexer", snap)
            self.assertIn("batch_shrink", snap)
            self.assertIsInstance(snap["video_shrinks"], list)

    def test_face_clusters_discover_avatar_name_and_skip(self) -> None:
        from backend.models import TagPersonRequest

        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "clusters.db"
            app = create_app(cache_path=db_path)
            cache = LibraryCache(db_path)
            scan_fn = _route_endpoint(app, "/api/scan", "POST")
            scan_fn(ScanRequest(mode="demo"))

            # Seed an unnamed face cluster spanning 2 demo photos
            all_items = cache.list_all_photos()[:2]
            cache.upsert_face_clusters(
                [
                    {
                        "cluster_id": "ZPERSON-ANON-1",
                        "original_name": "",
                        "sample_uuid": all_items[0].uuid,
                        "face_cx": 0.5,
                        "face_cy": 0.35,
                        "face_size": 0.28,
                        "photo_count": 2,
                        "photo_uuids": [all_items[0].uuid, all_items[1].uuid],
                        "sample_uuids": [all_items[0].uuid, all_items[1].uuid],
                    }
                ]
            )

            list_fn = _route_endpoint(app, "/api/people/clusters", "GET")
            avatar_fn = _route_endpoint(app, "/api/people/cluster-avatar/{cluster_id}", "GET")
            name_fn = _route_endpoint(app, "/api/people/clusters/{cluster_id}/name", "POST")
            skip_fn = _route_endpoint(app, "/api/people/clusters/{cluster_id}/skip", "POST")

            listing = list_fn(include_named=False, include_skipped=False, limit=50)
            self.assertGreaterEqual(listing["unnamed_count"], 1)
            self.assertTrue(any(c["cluster_id"] == "ZPERSON-ANON-1" for c in listing["clusters"]))

            avatar = avatar_fn("ZPERSON-ANON-1")
            self.assertEqual(avatar.media_type, "image/jpeg")
            self.assertGreater(len(avatar.body), 400)

            res = name_fn("ZPERSON-ANON-1", TagPersonRequest(name="Anjali"))
            self.assertEqual(res["updated_count"], 2)
            self.assertIn("Anjali", cache.get_photo(all_items[0].uuid).persons)
            self.assertIn("Anjali", cache.get_photo(all_items[1].uuid).persons)

            skip_fn("ZPERSON-ANON-1", skipped=True)
            after = list_fn(include_named=False, include_skipped=False, limit=50)
            self.assertFalse(any(c["cluster_id"] == "ZPERSON-ANON-1" for c in after["clusters"]))

    def test_multiple_person_aliases_nicknames_resolve_everywhere(self) -> None:
        from backend.nl_search import natural_language_search

        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "aliases.db"
            cache = LibraryCache(db_path)
            cache.replace_scan(
                [
                    PhotoItem(
                        uuid="A1",
                        filename="sunil_orange.jpg",
                        media_type="photo",
                        date_iso="2025-07-01T10:00:00+00:00",
                        size_bytes=2_000_000,
                        persons=["_UNKNOWN_"],
                        visual_tags=["outfit_orange"],
                    ),
                ],
                source_mode="demo",
                library_path=None,
            )

            # Naming with "Sunil / Husband / Pati" sets primary='Sunil' and aliases=['Husband', 'Pati']
            cache.tag_person(["A1"], "Sunil / Husband / Pati", replace_unknown=True)
            self.assertEqual(cache.get_photo("A1").persons, ["Sunil"])
            profiles = cache.list_people_profiles()
            sunil = next(p for p in profiles if p.name == "Sunil")
            self.assertEqual(sunil.display_name, "Sunil")
            self.assertEqual(sunil.aliases, ["Husband", "Pati"])

            # All three names find the photo across list_photos, find_best_photos, and NL search!
            for query in ("Sunil", "Husband", "Pati"):
                rows, _ = cache.list_photos(person=query, limit=10)
                self.assertEqual([r.uuid for r in rows], ["A1"], msg=f"list_photos failed for {query}")
                _, picks = cache.find_best_photos(person=query, limit=10)
                self.assertEqual([p.item.uuid for p in picks], ["A1"], msg=f"best failed for {query}")
                nl = natural_language_search(cache, f"{query} orange shirt", limit=10)
                self.assertEqual([i.uuid for i in nl.items], ["A1"], msg=f"nl_search failed for {query}")

    def test_missing_local_derivative_uses_photokit_fallback_and_caches(self) -> None:
        from PIL import Image
        import io
        from backend import photos_adapter

        item = PhotoItem(
            uuid="TEST-ICLOUD-1234",
            filename="DSC_5534.JPG",
            media_type="photo",
            date_iso="2014-01-01T00:00:00+00:00",
            size_bytes=13_700_000,
            has_local_preview=False,
            preview_path=None,
            original_path=None,
        )
        buf = io.BytesIO()
        Image.new("RGB", (64, 64), (10, 120, 200)).save(buf, format="JPEG")
        fake_jpeg = buf.getvalue()

        with tempfile.TemporaryDirectory() as tmp:
            tdir = Path(tmp) / "thumbs"
            fdir = Path(tmp) / "full"
            with (
                patch.object(photos_adapter, "THUMB_CACHE_DIR", tdir),
                patch.object(photos_adapter, "FULL_CACHE_DIR", fdir),
                patch.object(photos_adapter, "_fetch_photokit_image_jpeg", return_value=fake_jpeg) as mock_fetch,
            ):
                out1 = photos_adapter.get_thumbnail_jpeg(item, "photos")
                self.assertEqual(out1, fake_jpeg)
                self.assertEqual(mock_fetch.call_count, 1)
                # Second call served straight from disk cache
                out2 = photos_adapter.get_thumbnail_jpeg(item, "photos")
                self.assertEqual(out2, fake_jpeg)
                self.assertEqual(mock_fetch.call_count, 1)

                full = photos_adapter.get_full_image_jpeg(item, "photos", download=False)
                self.assertEqual(full, fake_jpeg)

    def test_recent_logs_and_library_diagnostics_endpoints(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            db_path = Path(tmp) / "diag.db"
            app = create_app(cache_path=db_path)
            cache = LibraryCache(db_path)
            cache.replace_scan(
                [
                    PhotoItem(
                        uuid="D1",
                        filename="DSC_0001.JPG",
                        media_type="photo",
                        date_iso="2025-01-01T00:00:00+00:00",
                        size_bytes=4_000_000,
                        albums=["Marriage"],
                        preview_path=None,
                        original_path=None,
                    ),
                ],
                source_mode="demo",
                library_path=None,
            )

            diag_fn = _route_endpoint(app, "/api/library/diagnostics", "GET")
            logs_fn = _route_endpoint(app, "/api/logs/recent", "GET")

            diag = diag_fn()
            self.assertEqual(diag["total_items"], 1)
            self.assertEqual(diag["missing_preview_count"], 1)
            self.assertEqual(diag["missing_preview_samples"][0]["filename"], "DSC_0001.JPG")
            self.assertIn("shrink_summary", diag)
            self.assertIn("face_clusters", diag)
            self.assertIn("visual_indexing", diag)

            logs = logs_fn(lines=20, query="shrink")
            self.assertIn("lines", logs)
            self.assertIsInstance(logs["lines"], list)


if __name__ == "__main__":
    unittest.main()
