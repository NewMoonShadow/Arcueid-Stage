"""Run with the Core Python environment. No model calls or live save data."""
import sys
from pathlib import Path
from unittest import TestCase, main

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "core"))
from arcueid_core import park_dialogue, park_routes


class ParkRoutes(TestCase):
    def setUp(self):
        self.cues = park_dialogue.load_cues()

    def test_explicit_choices_only(self):
        for cue_id, (action, _, text) in park_routes.OPTIONS.items():
            original = self.cues[cue_id]
            cue = park_routes.with_choices(original)
            proposal = dict(park_action=action, park_dialogue_act="action", park_evidence=text,
                            park_certainty="explicit", park_beat_status="complete")
            self.assertEqual(park_dialogue.decide(original, text, proposal), "")
            self.assertEqual(park_dialogue.decide(cue, text, proposal), action)
            for act in ("negated", "quoted", "hypothetical", "question"):
                self.assertEqual(park_dialogue.decide(cue, text, dict(proposal, park_dialogue_act=act)), "")

    def test_routes(self):
        for number, action, prior, expected in [
            (2, "distance", {}, "park_04"),
            (2, "explain", {}, "park_03"),
            (9, "mediate", {}, "park_14"),
            (9, "mediate", {"D1":"together"}, "park_19"),
            (24, "intervene", {"D3":"autonomy"}, "choice"),
            (24, "intervene", {"D3":"partner","D2":"affection"}, "promise"),
            (24, "intervene", {"D3":"protect","M":"mediate"}, "distance"),
            (24, "intervene", {"D3":"protect"}, "park_25"),
            (31, "truce", {"D1":"explain","D2":"affection"}, "dawn"),
            (31, "truce", {}, "park_32"),
        ]:
            cue = self.cues[f"park_{number:02d}"]
            result = dict(cue_id=cue["id"], action=action, ending="",
                          next_cue_id=cue["conversation"]["next_cue_id"])
            park_routes.resolve(result, {k: {"choice": v} for k, v in prior.items()})
            self.assertEqual(result["ending"] or result["next_cue_id"], expected)
            self.assertNotEqual(bool(result["ending"]), bool(result["next_cue_id"]))


if __name__ == "__main__":
    main()
