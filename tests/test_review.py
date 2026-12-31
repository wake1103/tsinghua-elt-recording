"""离线复盘测试。只在临时目录读写模拟记录。"""

import io
import json
import sys
import tempfile
import unittest
from argparse import Namespace
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from review_score import review, recommend, read_row
from summarize_attempts import resolve_goal, pending_rows, summarize


class TestReview(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name) / "sample"
        self.folder.mkdir()
        (self.folder / "text.json").write_text('["Did it work?", "Yes."]', encoding="utf-8")
        self.log = self.folder / "attempts.txt"
        self.feedback = self.folder / "feedback.jsonl"

    def append(self, line):
        with self.log.open("a", encoding="utf-8") as stream:
            stream.write(line + "\n")

    def run_review(self, style="K86", score=96, goal=97, word=1, candidate=None, reference=None):
        low = score < goal and candidate is None
        args = Namespace(folder=self.folder, row=1, score=score, goal=goal, style=style,
                         page="10/47", title="Listen and repeat.", change="未注明",
                         metrics=["95", "98", "100", "95", "excellent"] if low else None,
                         orange=[str(word)] if low else None, save=candidate is None,
                         check_next=candidate, reference=reference)
        with redirect_stdout(io.StringIO()):
            return review(args)

    def saved(self):
        return [json.loads(line) for line in self.feedback.read_text(encoding="utf-8").splitlines()]

    def test_color_and_fluency(self):
        now = dict(score=95, goal=97, metrics=[96, 94, 100, 96, "good"],
                   style="K86", orange=[2])
        words = ["Hi", "Lucia"]
        self.assertEqual(recommend(now, [], words, [])[0], "word")
        now["metrics"][1] = 89
        self.assertEqual(recommend(now, [], words, [])[0], "fluency")
        now["metrics"][2] = 90
        self.assertEqual(recommend(now, [], words, [])[0], "integrity")
        now["metrics"] = [97, 98, 100, 97, "excellent"]
        self.assertEqual(recommend(now, [], words, [])[0], "word")
        now["orange"] = []
        self.assertEqual(recommend(now, [], words, [])[0], "hold")

    def test_threshold(self):
        for value in ("大于等于97分", "分数大于等于 97 分", "大于或等于97分", "≥97", "97分以上"):
            self.assertEqual(resolve_goal(value), 97)
        for value in ("大于97分", "超过97分", ">97"):
            self.assertEqual(resolve_goal(value), 98)
        for value in ("大于100分", "大于97分以上", "97或98"):
            with self.assertRaises(ValueError):
                resolve_goal(value)

    def test_course_word_positions(self):
        self.folder.joinpath("text.json").write_text(
            json.dumps(["Would you like to go on holiday in Mexico, the U.S., or Japan?",
                        "Is O-Bon in July or August?"]), encoding="utf-8")
        params = dict(folder=self.folder, goal=97, style="K86", score=92,
                      change="首读", page="15/44", title="Listen")
        one = read_row(Namespace(row=1, **params))[1]
        two = read_row(Namespace(row=2, **params))[1]
        self.assertEqual((len(one),one[10]),(13,"U.S."))
        self.assertEqual((len(two),two[1]),(6,"O-Bon"))

    def test_handoff_without_log(self):
        self.run_review("unknown")
        self.run_review("unknown")
        self.assertEqual(len(self.saved()), 1)
        self.assertEqual(self.saved()[0]["attempt"], 0)
        self.assertFalse(self.log.exists())

    def test_unresolved_recording_blocks_old_review(self):
        self.append("sample 1 K86 96")
        self.run_review()
        (self.folder / "pending-1.json").write_text("{}", encoding="utf-8")
        pending = pending_rows(self.folder.parent, "sample")
        self.assertEqual(pending, {1})
        report = summarize("sample", '["Did it work?"]', "sample 1 K86 97", 97, pending)
        self.assertIn("有未决录音", report)
        self.assertNotIn("1 行达到", report)
        with self.assertRaises(ValueError):
            self.run_review(candidate="K86_w01v1")
        with self.assertRaises(ValueError):
            self.run_review(word=3)
        self.assertEqual(len(self.saved()), 1)

    def test_corrected_colors_and_goal_do_not_count_as_retries(self):
        self.append("sample 1 K86 96")
        self.run_review()
        self.run_review(word=2)
        self.run_review(goal=95)
        self.assertEqual(self.saved()[-1]["action"], "reached")
        self.assertEqual(self.run_review(word=3), 0)
        self.run_review(candidate="K86_w03v1")
        with self.assertRaises(ValueError):
            self.run_review(candidate="K86_w01v1")
        self.append("sample 1 K86_w03v1 96")
        self.assertEqual(self.run_review("K86_w03v1", word=3), 0)
        self.run_review("K86_w03v1", word=2)
        self.append("sample 1 K86_w02v1 95")
        self.assertEqual(self.run_review("K86_w02v1", score=95), 1)
        self.assertEqual(self.saved()[-1]["action"], "hold")
        with self.assertRaises(ValueError):
            self.run_review("K86_w02v1", score=95, candidate="K86_w01v1")

    def test_same_score_and_style_new_attempt_requires_new_review(self):
        self.append("sample 1 K86 96")
        self.run_review()
        self.append("sample 2 K86 98")
        self.run_review(candidate="K86_w01v1")
        self.append("sample 1 K86 96")
        with self.assertRaises(ValueError):
            self.run_review(candidate="K86_w01v1")
        self.run_review()
        self.assertEqual([x["attempt"] for x in self.saved()], [1, 2])
        self.run_review(candidate="K86_w01v1")
        self.log.write_text("sample 1 K86 96\n", encoding="utf-8")
        with self.assertRaises(ValueError):
            self.run_review(candidate="K86_w01v1")

    def test_mismatched_or_incomplete_log(self):
        for record in ("sample 1 K86 95", "sample 1 H86 96", "sample 1 K86", "sample 1",
                       "09:34:52 row1 01_K86.wav => EXC"):
            self.append(record)
            with self.assertRaises(ValueError):
                self.run_review()
        self.assertFalse(self.feedback.exists())

    def test_legacy_and_missing_review(self):
        self.append("09:34:52 row1 01_K86.wav => 96")
        self.run_review()
        self.append("sample 1 01_K88 96 KEPT")
        self.run_review("K88")
        self.append("sample 1 K90 97")
        self.append("sample 1 K92 96")
        self.assertEqual(self.run_review("K92"), 0)
        self.assertEqual(self.saved()[-1]["attempt"], 4)

    def test_one_new_comparison_after_pause(self):
        for style, score in [("K86",96),("K86_w01v1",95),("K86_w01v2",94)]:
            self.append(f"sample 1 {style} {score}")
            self.run_review(style, score)
        self.assertEqual(self.saved()[-1]["action"], "hold")
        with self.assertRaises(ValueError):
            self.run_review(style, score, reference=["2","另一位置"])
        note = ["1","示范首词元音短，上一版拖长。"]
        self.assertEqual(self.run_review(style, score, reference=note), 0)
        self.run_review(style, score, candidate="K86_w01v3")
        self.append("sample 1 K86_w01v3 93")
        self.assertEqual(self.run_review("K86_w01v3",93), 1)
        with self.assertRaises(ValueError):
            self.run_review("K86_w01v3",93,reference=note)


if __name__ == "__main__":
    unittest.main()
