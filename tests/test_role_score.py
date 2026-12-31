"""离线核对角色扮演总分、目标判断及复盘记录。"""

import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import role_review


class TestRoleScore(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.feedback = self.folder / "role-feedback.jsonl"

    def run_score(self, run, score, *options):
        plan = dict(page="11/47", role="A", ready=True, goal=97, turns=[
            dict(turn=1, role="A", text="Ready?", style="K86", duration_ms=900),
            dict(turn=2, role="B", text="Yes."),
        ])
        events = [dict(event="plan", mode="live", run_id=run, plan=plan),
                  dict(event="cue", turn=1, ms=100),
                  dict(event="play", turn=1, ms=120),
                  dict(event="done", turn=1, ms=1020),
                  dict(event="end", turn=0, ms=2200)]
        log = self.folder / f"{run}.jsonl"
        log.write_text("\n".join(map(json.dumps, events)), encoding="utf-8")
        argv = ["role_review.py", str(log), "--score", score, "--save", *options]
        output = io.StringIO()
        with patch.object(sys, "argv", argv), redirect_stdout(output), redirect_stderr(output):
            try:
                code = role_review.main()
            except SystemExit as exc:
                code = exc.code
        return code, output.getvalue()

    def saved(self):
        return [json.loads(line) for line in self.feedback.read_text(encoding="utf-8").splitlines()]

    def test_decimal_feedback_and_duplicate(self):
        for run, score, delta in (("first", "97", ""), ("second", "97.67", "+0.67"),
                                  ("third", "98.5", "+0.83"), ("fourth", "97.00", "-1.50")):
            code, output = self.run_score(run, score)
            self.assertEqual(code, 0, output)
            if delta:
                self.assertIn(delta, output)
        self.assertEqual(self.run_score("fourth", "97")[0], 0)
        self.assertEqual([r["score"] for r in self.saved()], [97, 97.67, 98.5, 97])
        self.assertTrue(all(r["decision"] == "met" for r in self.saved()))

    def test_below_threshold_requires_feedback_without_rounding(self):
        self.assertEqual(self.run_score("low", "96.99")[0], 2)
        self.assertFalse(self.feedback.exists())
        code, output = self.run_score("low", "96.99", "--analysis", "total-only",
                                      "--detail", "仅有整篇分，无分项。")
        self.assertEqual(code, 1, output)
        self.assertEqual(self.saved()[0]["score"], 96.99)
        self.assertEqual(self.saved()[0]["decision"], "pause")

    def test_invalid_scores_are_not_saved(self):
        for score in ("100.01", "-0.01", "96.999", "1e2", "NaN", "inf", "97分"):
            with self.subTest(score=score):
                self.assertEqual(self.run_score("invalid", score)[0], 2)
        self.assertFalse(self.feedback.exists())


if __name__ == "__main__":
    unittest.main()
