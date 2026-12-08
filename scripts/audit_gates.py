"""Check that approved follow-on gates remain linked to documented owners."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
matrix = (root / "REQUIREMENTS_MATRIX.md").read_text()
roadmap = (root / "DEVELOPMENT_ROADMAP.md").read_text()
test_plan = (root / "TEST_PLAN.md").read_text()
status = (root / "PROJECT_STATUS.md").read_text()
rows = re.findall(r"^\| (H00-\d\d) \| ([^|]+)\| ([^|]+)\| ([^|]+)\| ([^|]+)\|$", matrix, re.M)
expected = [f"H00-{number:02}" for number in range(1, 13)]
if [row[0] for row in rows] != expected:
    raise SystemExit("Missing, repeated, or unordered DEV-00R gate IDs.")
for gate, requirements, owners, evidence, disposition in rows:
    if gate not in roadmap or gate not in test_plan:
        raise SystemExit(f"{gate}: missing roadmap or test-plan reference.")
    for owner in map(str.strip, owners.split(",")):
        if f"| {owner} |" not in roadmap:
            raise SystemExit(f"{gate}: unknown roadmap stage {owner}.")
    for requirement in map(str.strip, requirements.split(",")):
        if f"| {requirement} |" not in matrix:
            raise SystemExit(f"{gate}: unknown product requirement {requirement}.")
    if not evidence.strip() or not disposition.strip():
        raise SystemExit(f"{gate}: missing evidence criteria or status.")
if "REQUIREMENTS_MATRIX.md#dev-00r-follow-on-gates" not in status:
    raise SystemExit("Missing project-status link to the DEV-00R gates.")
print(f"PASS: {len(rows)} DEV-00R gate references")
