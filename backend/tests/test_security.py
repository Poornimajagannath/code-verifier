import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from security import scan_code  # noqa: E402


def test_safe_print_passes():
    result = scan_code('print("hello")', "python")
    assert result.pass_status == "pass"
    assert result.score >= 60
    assert result.issues == []


def test_eval_fails():
    result = scan_code('eval("1+1")', "python")
    assert result.pass_status == "fail"
    assert result.score < 30
    assert any("eval" in i.lower() for i in result.issues)


def test_open_double_quote_detected():
    result = scan_code('open("secrets.txt").read()', "python")
    assert result.pass_status in ("warn", "fail")
    assert result.score < 60
    assert result.issues


def test_two_criticals_fail_hard():
    result = scan_code('eval("1")\nexec("2")', "python")
    assert result.pass_status == "fail"
    assert result.score < 30
    assert len(result.issues) >= 2


def test_thresholds_boundaries():
    # score helpers are encoded via scan outcomes; ensure mapping stays aggressive
    warnish = scan_code("import os\nprint(os.environ)", "python")
    assert warnish.pass_status in ("warn", "fail")
    assert warnish.score < 60
